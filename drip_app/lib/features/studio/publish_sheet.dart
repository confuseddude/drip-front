import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_text.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/studio.dart';
import '../../data/providers.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/picture_out.dart';
import '../profile/page_kit.dart';
import '../profile/profile_edit.dart';
import '../share/share_sheet.dart';
import '../social/social_controller.dart';
import 'fit_canvas.dart';
import 'studio_controller.dart';

/// Puts [fit] on the user's profile: asks what it's for and an optional line
/// to go with it. Returns the published fit, or null if they backed out.
Future<UserFit?> showPublish(
  BuildContext context,
  WidgetRef ref,
  UserFit fit,
) async {
  if (fit.pieces.length < 2) {
    showDripToast(context, 'A fit needs at least two pieces to go up');
    return null;
  }
  // Published fits carry the maker's name, so there has to be one.
  if (ref.read(accountProvider).value?.username == null) {
    await showUsernameSheet(context, ref);
    if (!context.mounted) return null;
    try {
      final account = await ref.read(accountProvider.future);
      if (account.username == null) return null;
    } catch (_) {
      return null;
    }
    if (!context.mounted) return null;
  }
  final done = await showDripSheet<UserFit>(
    context,
    builder: (_) => _PublishSheet(fit: fit),
  );
  if (done != null) {
    ref
      ..invalidate(accountProvider)
      ..invalidate(profileFitsProvider);
    if (context.mounted) showDripToast(context, "It's on your profile");
  }
  return done;
}

class _PublishSheet extends ConsumerStatefulWidget {
  const _PublishSheet({required this.fit});
  final UserFit fit;

  @override
  ConsumerState<_PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends ConsumerState<_PublishSheet> {
  late final _caption = TextEditingController(text: widget.fit.caption ?? '');
  late String? _occasion = widget.fit.category;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final caption = _caption.text.trim();
    if (caption.length > 140) {
      setState(() => _error = 'Keep it to 140 characters');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fit = await ref
          .read(studioRepositoryProvider)
          .publish(
            widget.fit.id,
            occasion: _occasion!,
            caption: caption.isEmpty ? null : caption,
          );
      ref.invalidate(libraryProvider);
      if (mounted) Navigator.of(context).pop(fit);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.friendly;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = ref.watch(metaProvider);
    return SheetBody(
      title: 'Put it on your profile',
      lead:
          'Anyone on Drip can see it, save it and shop it. You can take it '
          'down whenever you like.',
      children: [
        Text(
          "What's it for?",
          style: AppText.manrope(15, weight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        meta.when(
          loading: () => const SizedBox(height: 48),
          error: (_, _) => PillButton(
            "Couldn't load the list. Try again",
            onTap: () => ref.invalidate(metaProvider),
          ),
          data: (m) => Wrap(
            spacing: 8,
            children: [
              for (final o in m.occasions)
                ChoicePill(
                  o.label,
                  selected: o.id == _occasion,
                  onTap: () => setState(() => _occasion = o.id),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DripField(
          controller: _caption,
          hint: 'Say something about it (optional)',
          radius: 14,
          maxLines: 2,
          textStyle: AppText.manrope(15),
          padding: const EdgeInsets.all(14),
          errorText: _error,
        ),
        const SizedBox(height: 16),
        PillButton(
          'Publish',
          kind: PillKind.accent,
          expand: true,
          busy: _busy,
          onTap: _occasion == null ? null : _publish,
        ),
      ],
    );
  }
}

/// Shares a Studio fit: its link when it's on the user's profile, else a
/// picture of it.
Future<void> shareUserFit(
  BuildContext context,
  WidgetRef ref,
  UserFit fit,
) async {
  final live = fit.published ? fit.publishedFitId : null;
  if (live != null) {
    try {
      final outfit = await ref.read(outfitProvider(live).future);
      if (outfit != null && context.mounted) {
        await showShareFit(context, outfit);
        return;
      }
    } catch (_) {
      // Fall back to the picture.
    }
    if (!context.mounted) return;
  }
  await showDripSheet<void>(context, builder: (_) => _PictureSheet(fit: fit));
}

class _PictureSheet extends ConsumerStatefulWidget {
  const _PictureSheet({required this.fit});
  final UserFit fit;

  @override
  ConsumerState<_PictureSheet> createState() => _PictureSheetState();
}

class _PictureSheetState extends ConsumerState<_PictureSheet> {
  final _canvas = GlobalKey();
  bool _busy = false;

  Future<void> _out({required bool share}) async {
    setState(() => _busy = true);
    final out = ref.read(pictureOutProvider);
    final origin = shareOrigin(context);
    final name = 'drip-${DateTime.now().millisecondsSinceEpoch}';
    await pictureOut(context, () async {
      final png = await capture(_canvas);
      if (png == null) throw StateError('nothing drawn');
      await (share
          ? out.share(png, name: name, origin: origin)
          : out.save(png, name: name));
    }, done: share ? null : 'Saved to your photos');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final fit = widget.fit;
    final store = ref.read(localStoreProvider);
    return SheetBody(
      title: 'Send ${fit.name}',
      lead:
          'It goes as a picture. Put the fit on your profile and it goes as '
          'a link people can open and shop.',
      children: [
        Center(
          child: SizedBox(
            width: 190,
            child: RepaintBoundary(
              key: _canvas,
              child: FitCanvas(
                worn: wornForFit(fit, store),
                placed: placementForFit(fit, store),
                stack: fit.stack,
                compact: true,
                radius: 0,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        PillButton(
          'Share the picture',
          kind: PillKind.accent,
          expand: true,
          busy: _busy,
          onTap: () => _out(share: true),
        ),
        const SizedBox(height: 10),
        PillButton(
          'Save it to my photos',
          expand: true,
          onTap: _busy ? null : () => _out(share: false),
        ),
      ],
    );
  }
}
