import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/wardrobe.dart';
import '../../data/models/worn.dart';
import '../../routing/main_shell.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/photo_look.dart';
import '../profile/my_profile_screen.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import 'calendar_controller.dart';
import 'calendar_screen.dart';
import 'wardrobe_controller.dart';
import 'worn_fits.dart';

/// Puts something on a day of the calendar: a picture of the user, a fit they
/// built or saved, one from their photos, or loose pieces. One tap for a
/// fit; pieces are ticked, then added.
class LogFitScreen extends ConsumerStatefulWidget {
  const LogFitScreen({super.key, required this.day});
  final DateTime day;

  @override
  ConsumerState<LogFitScreen> createState() => _LogFitScreenState();
}

class _LogFitScreenState extends ConsumerState<LogFitScreen> {
  String? _tab;
  final _ticked = <String>{};
  bool _busy = false;

  Future<void> _log(WearDraft draft) async {
    if (_busy) return;
    Haptics.commit();
    setState(() => _busy = true);
    final planned = widget.day.isAfter(ref.read(todayProvider));
    try {
      await ref
          .read(wearMonthProvider(monthOf(widget.day)).notifier)
          .log(widget.day, draft, planned: planned);
      if (!mounted) return;
      showDripToast(context, planned ? 'Planned' : 'Logged');
      context.canPop() ? context.pop() : context.go('/wardrobe/calendar');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDripToast(context, e.friendly);
    }
  }

  static WearDraft draftOf(PhotoLook look) => switch (look) {
    TriedLook(:final job) => WearDraft(
      genId: job.id,
      title: job.title,
      image: job.outputUrl,
    ),
    SavedLook(:final fit) => WearDraft(
      fitId: fit.id,
      title: fit.title,
      image: fit.thumb,
    ),
    BuiltLook(:final fit) => WearDraft(userFitId: fit.id, title: fit.name),
  };

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final looks = ref.watch(photoLooksProvider);
    final mine = ref.watch(photoFitsProvider);
    final wardrobe = ref.watch(wardrobeProvider);
    final items = [
      for (final i in wardrobe.value ?? const <WardrobeItem>[])
        if (i.isReady) i,
    ];
    final loading =
        (wardrobe.isLoading && !wardrobe.hasValue) ||
        (ref.watch(libraryProvider).isLoading &&
            !ref.watch(libraryProvider).hasValue);
    final tabs = [
      if (looks.built.isNotEmpty) 'Yours',
      if (looks.saved.isNotEmpty) 'Saved',
      if (looks.tried.isNotEmpty) 'Try-ons',
      if (mine.isNotEmpty) 'From photos',
      if (items.isNotEmpty) 'Pieces',
    ];
    final tab = tabs.contains(_tab) ? _tab! : tabs.firstOrNull;
    final future = widget.day.isAfter(today);

    return ShellPage(
      child: Column(
        children: [
          PageHead(dayName(widget.day, today), back: true),
          if (tab == null)
            Expanded(
              child: SingleChildScrollView(
                child: loading
                    ? const GridWaiting()
                    : Blank(
                        title: 'Nothing to put on yet',
                        body:
                            'Save a fit from the Scroll, build one in the '
                            'Studio, or add your clothes. Then log it here.',
                        action: 'Add my clothes',
                        onAction: () => context.push('/wardrobe/import'),
                        secondary: 'Build a fit',
                        onSecondary: () => context.push('/studio/builder'),
                      ),
              ),
            )
          else
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = profileSide(box.maxWidth);
                  final width = box.maxWidth - side * 2;
                  final list = switch (tab) {
                    'Yours' => looks.built,
                    'Saved' => looks.saved,
                    'Try-ons' => looks.tried,
                    _ => const <PhotoLook>[],
                  };
                  final pieces = tab == 'Pieces';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(side, 0, side, 4),
                        child: Text(
                          future
                              ? 'What are you wearing?'
                              : 'What did you wear?',
                          style: AppText.manrope(15, color: AppColors.muted),
                        ),
                      ),
                      TextTabs(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        labels: tabs,
                        index: tabs.indexOf(tab),
                        onChanged: (i) => setState(() => _tab = tabs[i]),
                      ),
                      Expanded(
                        child: GridView.builder(
                          key: PageStorageKey(tab),
                          padding: EdgeInsets.fromLTRB(side, 10, side, 20),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columnsFor(
                                  width,
                                  tile: pieces ? 116 : 150,
                                  min: pieces ? 3 : 2,
                                ),
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: pieces ? 0.86 : 0.66,
                              ),
                          itemCount: pieces
                              ? items.length
                              : tab == 'From photos'
                              ? mine.length
                              : list.length,
                          itemBuilder: (context, i) {
                            if (pieces) {
                              final item = items[i];
                              final on = _ticked.contains(item.id);
                              return _PieceTick(
                                item: item,
                                on: on,
                                onTap: () {
                                  Haptics.tick();
                                  setState(
                                    () => on
                                        ? _ticked.remove(item.id)
                                        : _ticked.add(item.id),
                                  );
                                },
                              );
                            }
                            if (tab == 'From photos') {
                              final f = mine[i];
                              return Tap(
                                onTap: () => _log(
                                  WearDraft(
                                    itemIds: [for (final p in f.items) p.id],
                                  ),
                                ),
                                semanticLabel:
                                    'The fit you wore on '
                                    '${dayName(f.day, today)}',
                                child: ItemsPicture(f.items),
                              );
                            }
                            return Tap(
                              onTap: () => _log(draftOf(list[i])),
                              semanticLabel: list[i].title,
                              child: LookPicture(list[i], radius: 18),
                            );
                          },
                        ),
                      ),
                      if (pieces && _ticked.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.fromLTRB(side, 4, side, 12),
                          child: PillButton(
                            _ticked.length == 1
                                ? 'Add this piece'
                                : 'Add these ${_ticked.length} pieces',
                            kind: PillKind.accent,
                            expand: true,
                            busy: _busy,
                            onTap: () =>
                                _log(WearDraft(itemIds: _ticked.toList())),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _PieceTick extends StatelessWidget {
  const _PieceTick({required this.item, required this.on, required this.onTap});
  final WardrobeItem item;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return Semantics(
      selected: on,
      child: Tap(
        onTap: onTap,
        semanticLabel: item.name,
        child: AnimatedContainer(
          duration: Motion.dur(context, Motion.quick),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: kCollageGround,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(width: 3, color: on ? accent : kCollageGround),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DripImage(
                item.image,
                fit: BoxFit.contain,
                backdrop: false,
                logicalWidth: 116,
              ),
              if (on)
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: context.palette.onAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
