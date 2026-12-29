import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/slide_up_sheet.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/outfit.dart';
import '../../data/models/studio.dart';
import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../hints/hint_overlay.dart';
import '../hints/hints.dart';
import '../outfits/outfit_controller.dart';
import '../profile/page_kit.dart';
import '../tryon/start_tryon.dart';
import 'colour_panel.dart';
import 'fit_canvas.dart';
import 'piece_picker.dart';
import 'publish_sheet.dart';
import 'reference_picture.dart';
import 'studio_controller.dart';
import 'studio_layouts.dart';

/// The Studio canvas, full screen: the fit is the page. Under it, what its
/// colours are doing, and where the next piece comes from: saved fits, the
/// user's wardrobe, the catalogue, or a picture pinned beside the canvas to
/// work from. Tap a piece to resize, swap or take it off; drag it anywhere.
///
/// Whatever is on the canvas is kept on the phone, so leaving loses nothing.
class OutfitBuilderScreen extends ConsumerStatefulWidget {
  const OutfitBuilderScreen({super.key});

  /// Wide enough for colour help beside the canvas.
  static const wide = 720.0;

  @override
  ConsumerState<OutfitBuilderScreen> createState() =>
      _OutfitBuilderScreenState();
}

class _OutfitBuilderScreenState extends ConsumerState<OutfitBuilderScreen> {
  late final StudioController _c;
  bool _saving = false;
  bool _trying = false;

  /// The piece being edited (side bar showing), by canvas key.
  String? _selected;

  /// What the picker is open for; null while it's closed.
  PickerRequest? _request;

  @override
  void initState() {
    super.initState();
    _c = ref.read(studioProvider.notifier);
  }

  @override
  void dispose() {
    try {
      _c.keepDraftNow();
    } catch (_) {
      // Signed out from under it: the draft went with the account.
    }
    super.dispose();
  }

  void _open(PickerRequest request) {
    Haptics.tick();
    setState(() {
      _request = request;
      _selected = null;
    });
  }

  /// The first empty box the fit needs, else extras.
  String get _next {
    final missing = FitLayouts.plan(ref.read(studioProvider).worn).missing;
    return missing.isEmpty
        ? 'ACCESSORIES'
        : categoryForLayoutSlot(missing.first.slot);
  }

  void _closePicker() {
    if (_request != null) setState(() => _request = null);
  }

  void _wear(String category, String? swapKey, StudioPiece piece) {
    String? note;
    if (swapKey != null &&
        ref.read(studioProvider).worn[swapKey]?.id != piece.id) {
      _c.swap(swapKey, piece);
    } else {
      _c.setCategory(category);
      note = _c.select(piece);
    }
    Haptics.commit();
    if (note != null) showDripToast(context, note);
  }

  void _wearFit(Outfit fit) {
    final had = ref.read(studioProvider).worn.isNotEmpty;
    if (!_c.wearFit(fit)) return;
    Haptics.commit();
    _closePicker();
    showDripToast(
      context,
      had ? "It's on. Undo brings yours back" : "It's on. Now make it yours",
    );
  }

  void _tapPiece(String key) {
    Haptics.tick();
    setState(() => _selected = _selected == key ? null : key);
  }

  String get _defaultName {
    final mine = ref.read(libraryProvider).value?.mine.length ?? 0;
    return 'Fit #${mine + 1}';
  }

  Future<UserFit?> _store(String name) async {
    try {
      return await _c.save(name: name);
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    } catch (e) {
      debugPrint('[studio] save failed: $e');
      if (mounted) showDripToast(context, "Couldn't save the fit. Try again");
    }
    return null;
  }

  Future<void> _save({bool rename = false}) async {
    final studio = ref.read(studioProvider);
    if (studio.worn.isEmpty) {
      showDripToast(context, 'Put something on the canvas first');
      return;
    }
    setState(() => _selected = null);
    var name = studio.saved?.name;
    if (name == null || rename) {
      name = await showDripSheet<String>(
        context,
        builder: (_) => _NameSheet(initial: name ?? _defaultName),
      );
      if (name == null || !mounted) return;
    }
    setState(() => _saving = true);
    final fit = await _store(name);
    if (!mounted) return;
    setState(() => _saving = false);
    if (fit != null) {
      showDripToast(
        context,
        fit.dripRate == null
            ? 'Saved to your Studio'
            : 'Saved. Drip rate ${fit.dripRate}',
      );
    }
  }

  /// The fit as the server has it, saving first if it doesn't.
  Future<UserFit?> _saved() async {
    final studio = ref.read(studioProvider);
    if (studio.worn.isEmpty) {
      showDripToast(context, 'Put something on the canvas first');
      return null;
    }
    if (studio.saved != null && !studio.dirty) return studio.saved;
    return _store(studio.saved?.name ?? _defaultName);
  }

  Future<void> _tryOn() async {
    setState(() {
      _selected = null;
      _trying = true;
    });
    final fit = await _saved();
    if (fit != null && mounted) {
      await startTryOn(
        context,
        ref,
        TryOnRequest.userFit(fit.id, title: fit.name),
      );
    }
    if (mounted) setState(() => _trying = false);
  }

  Future<void> _publish() async {
    final fit = await _saved();
    if (fit == null || !mounted) return;
    final live = await showPublish(context, ref, fit);
    if (live != null && mounted) _c.published(live);
  }

  Future<void> _unpublish(UserFit fit) async {
    try {
      await ref.read(studioRepositoryProvider).unpublish(fit.id);
      ref
        ..invalidate(libraryProvider)
        ..invalidate(accountProvider);
      if (!mounted) return;
      _c.published(fit.offProfile());
      showDripToast(context, "Off your profile. It's still in your Studio");
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    }
  }

  Future<void> _more() async {
    setState(() => _selected = null);
    final studio = ref.read(studioProvider);
    final on = studio.worn.isNotEmpty;
    final live = studio.saved?.published ?? false;
    final pick = await showDripSheet<String>(
      context,
      builder: (ctx) {
        Widget row(String id, IconData icon, String label, [String? detail]) =>
            ActionRow(
              icon: icon,
              label: label,
              detail: detail,
              onTap: () => Navigator.of(ctx).pop(id),
            );
        return SheetBody(
          title: studio.saved?.name ?? 'This fit',
          children: [
            if (on) ...[
              if (live)
                row(
                  'unpublish',
                  Icons.visibility_off_outlined,
                  'Take it off your profile',
                )
              else
                row(
                  'publish',
                  Icons.publish_outlined,
                  'Put it on your profile',
                  'So people can see and save it',
                ),
              row('share', Icons.ios_share_rounded, 'Send it to someone'),
              row('rename', Icons.edit_outlined, 'Rename'),
            ],
            row(
              'surprise',
              Icons.shuffle_rounded,
              'Surprise me',
              'A random fit to riff on',
            ),
            if (studio.placed.isNotEmpty)
              row(
                'tidy',
                Icons.grid_view_rounded,
                'Tidy up',
                'Every piece back in its place',
              ),
            if (on) row('clear', Icons.restart_alt_rounded, 'Start over'),
          ],
        );
      },
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'publish':
        await _publish();
      case 'unpublish':
        await _unpublish(studio.saved!);
      case 'share':
        final fit = await _saved();
        if (fit != null && mounted) await shareUserFit(context, ref, fit);
      case 'rename':
        await _save(rename: true);
      case 'surprise':
        Haptics.tick();
        _c.randomize();
      case 'tidy':
        _c.snapBack();
      case 'clear':
        _c.reset();
        showDripToast(context, 'Cleared. Undo brings it back');
    }
  }

  void _colours() {
    Haptics.tick();
    setState(() => _selected = null);
    showDripSheet<void>(
      context,
      builder: (ctx) => ColourPanel(
        onPick: (category, swapKey, piece) {
          _wear(category, swapKey, piece);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studio = ref.watch(studioProvider);
    final selected = studio.worn.containsKey(_selected) ? _selected : null;
    final request = _request;
    final reference = ref.watch(referenceProvider);

    final canvas = Center(
      child: HintAnchor(
        id: 'studio.canvas',
        child: FitCanvas(
          worn: studio.worn,
          placed: studio.placed,
          stack: studio.stack,
          selected: selected,
          onSlotTap: _tapPiece,
          onAdd: (category) => _open(PickerRequest(category)),
          onBackgroundTap: selected == null
              ? null
              : () => setState(() => _selected = null),
          onMoveStart: (key) {
            _c.beginMove(key);
            if (_selected != key) setState(() => _selected = key);
          },
          onMove: _c.move,
          onSwap: (key) =>
              _open(PickerRequest(baseCategory(key), swapKey: key)),
          onRemove: (key) {
            Haptics.commit();
            setState(() => _selected = null);
            _c.remove(key);
          },
        ),
      ),
    );

    final stage = Stack(
      children: [
        Positioned.fill(child: canvas),
        if (reference != null)
          Positioned.fill(
            child: PinnedReference(
              path: reference,
              onUnpin: () => ref.read(referenceProvider.notifier).unpin(),
            ),
          ),
      ],
    );

    final sources = _Sources(
      hasReference: reference != null,
      trying: _trying,
      onSaved: () => _open(
        PickerRequest(
          _next,
          source: PieceSource.saved,
          wholeFits: studio.worn.isEmpty,
        ),
      ),
      onWardrobe: () =>
          _open(PickerRequest(_next, source: PieceSource.wardrobe)),
      onCatalogue: () =>
          _open(PickerRequest(_next, source: PieceSource.catalogue)),
      onPicture: () => pickReference(context, ref),
      onTryOn: studio.worn.isEmpty ? null : _tryOn,
    );

    final page = SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= OutfitBuilderScreen.wide;
          final body = Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                  child: stage,
                ),
              ),
              if (!wide)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
                  child: ColourLine(onTap: _colours),
                ),
              sources,
            ],
          );
          return Column(
            children: [
              _TopBar(
                studio: studio,
                saving: _saving,
                onUndo: _c.canUndo
                    ? () {
                        Haptics.tick();
                        setState(() => _selected = null);
                        _c.undo();
                      }
                    : null,
                onMore: _more,
                onSave: _save,
                onRename: () => _save(rename: true),
              ),
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: body),
                          SizedBox(
                            width: 316,
                            child: ColourPanel(inSheet: false, onPick: _wear),
                          ),
                        ],
                      )
                    : body,
              ),
            ],
          );
        },
      ),
    );

    return Scaffold(
      backgroundColor: context.palette.ground,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          SlideUpSheet(
            onClose: _closePicker,
            heightFactor: 0.74,
            bottomInset: MediaQuery.paddingOf(context).bottom,
            sheet: request == null
                ? null
                : PiecePicker(
                    key: ValueKey(request),
                    request: request,
                    onClose: _closePicker,
                    onWear: (category, piece) {
                      _wear(category, request.swapKey, piece);
                      _closePicker();
                    },
                    onWearFit: _wearFit,
                  ),
            child: page,
          ),
          const Positioned.fill(child: HintOverlay(path: '/studio/builder')),
        ],
      ),
    );
  }
}

/// Back, the fit's name and how it stands, undo, everything else, save.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.studio,
    required this.saving,
    required this.onUndo,
    required this.onMore,
    required this.onSave,
    required this.onRename,
  });
  final StudioState studio;
  final bool saving;
  final VoidCallback? onUndo;
  final VoidCallback onMore;
  final VoidCallback onSave;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final saved = studio.saved != null && !studio.dirty;
    final status = studio.worn.isEmpty
        ? 'Blank canvas'
        : saved
        ? studio.saved!.published
              ? 'On your profile'
              : 'Saved'
        : studio.saved != null
        ? 'Edited'
        : 'Not saved yet';
    final total = studio.total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      child: Row(
        children: [
          const BackAction(to: '/studio'),
          Expanded(
            child: Tap(
              onTap: studio.saved == null ? null : onRename,
              semanticLabel: studio.saved == null
                  ? null
                  : 'Rename ${studio.saved!.name}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    studio.saved?.name ?? 'New fit',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(16, weight: FontWeight.w800),
                  ),
                  Text.rich(
                    TextSpan(
                      text: status,
                      children: [
                        if (total > 0) ...[
                          const TextSpan(text: '  '),
                          TextSpan(
                            text: formatPrice(total),
                            style: AppText.mono(12, color: AppColors.muted),
                          ),
                        ],
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(12.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
          IconAction(Icons.undo_rounded, label: 'Undo', onTap: onUndo),
          IconAction(Icons.more_horiz_rounded, label: 'More', onTap: onMore),
          const SizedBox(width: 2),
          PillButton(
            saved ? 'Saved' : 'Save',
            semanticLabel: saved ? 'Saved' : 'Save this fit',
            kind: saved ? PillKind.quiet : PillKind.solid,
            busy: saving,
            onTap: saved || studio.worn.isEmpty ? null : onSave,
          ),
        ],
      ),
    );
  }
}

/// Where the next piece comes from, and the point of it all: try it on.
class _Sources extends StatelessWidget {
  const _Sources({
    required this.hasReference,
    required this.trying,
    required this.onSaved,
    required this.onWardrobe,
    required this.onCatalogue,
    required this.onPicture,
    required this.onTryOn,
  });
  final bool hasReference;
  final bool trying;
  final VoidCallback onSaved;
  final VoidCallback onWardrobe;
  final VoidCallback onCatalogue;
  final VoidCallback onPicture;
  final VoidCallback? onTryOn;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 375;
    Widget source(IconData icon, String label, String full, VoidCallback go) =>
        Expanded(
          child: Tap(
            onTap: go,
            scale: 0.92,
            semanticLabel: full,
            child: SizedBox(
              height: 58,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 23, color: AppColors.cream),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        // Four across: they stay one size, and the whole
                        // name is read out.
                        textScaler: TextScaler.noScaling,
                        style: AppText.manrope(
                          narrow ? 10.5 : 12,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            source(
              Icons.bookmark_outline_rounded,
              'Saved',
              'Add from your saved fits',
              onSaved,
            ),
            source(
              Icons.checkroom_rounded,
              'Wardrobe',
              'Add from your wardrobe',
              onWardrobe,
            ),
            source(
              Icons.search_rounded,
              'Catalogue',
              'Add from the catalogue',
              onCatalogue,
            ),
            source(
              Icons.add_photo_alternate_outlined,
              hasReference ? 'Change' : 'Pin a pic',
              hasReference
                  ? 'Change the picture pinned beside the canvas'
                  : 'Pin a picture beside the canvas to work from',
              onPicture,
            ),
            const SizedBox(width: 6),
            PillButton(
              box.maxWidth < 350 ? 'Try on' : 'Try it on',
              kind: PillKind.accent,
              height: 52,
              busy: trying,
              onTap: onTryOn,
            ),
          ],
        ),
      ),
    );
  }
}

/// Owns its text controller, so it's disposed only once the sheet has
/// finished closing.
class _NameSheet extends StatefulWidget {
  const _NameSheet({required this.initial});
  final String initial;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _c = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done([String? v]) {
    final name = (v ?? _c.text).trim();
    Navigator.of(context).pop(name.isEmpty ? widget.initial : name);
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: 'Name this fit',
      lead: "Only you can see it until you put it on your profile.",
      children: [
        DripField(
          controller: _c,
          hint: 'Sunday cargo fit',
          radius: 14,
          autofocus: true,
          textStyle: AppText.manrope(16),
          padding: const EdgeInsets.all(14),
          onSubmitted: _done,
        ),
        const SizedBox(height: 14),
        PillButton(
          'Save fit',
          kind: PillKind.accent,
          expand: true,
          onTap: _done,
        ),
      ],
    );
  }
}
