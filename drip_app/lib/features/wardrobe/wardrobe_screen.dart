import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/wardrobe.dart';
import '../../data/models/worn.dart';
import '../../routing/main_shell.dart';
import '../hints/hints.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/photo_look.dart';
import '../profile/my_profile_screen.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import '../studio/studio_controller.dart';
import 'calendar_controller.dart';
import 'calendar_screen.dart';
import 'import/import_banner.dart';
import 'wardrobe_controller.dart';
import 'worn_fits.dart';
import 'you_section.dart';

/// How the grid is ordered. Wear counts come from the days of the photos a
/// piece was found in (and the worn calendar).
enum WardrobeSort {
  recent('Newest first'),
  mostWorn('Most worn'),
  leastWorn('Least worn');

  const WardrobeSort(this.label);
  final String label;

  WardrobeSort get next => values[(index + 1) % values.length];
}

/// Categories in the order the filter row shows them.
const _categoryOrder = [
  'Tops',
  'Outerwear',
  'Bottoms',
  'Dresses',
  'Shoes',
  'Accessories',
  'Unsorted',
];

/// A piece not worn in this long goes on the "not worn lately" shelf.
const notWornFor = Duration(days: 180);

List<WardrobeItem> sortWardrobe(List<WardrobeItem> items, WardrobeSort sort) {
  if (sort == WardrobeSort.recent) return items;
  int byLastWorn(WardrobeItem a, WardrobeItem b) {
    final x = a.lastWornAt, y = b.lastWornAt;
    if (x == null) return y == null ? 0 : 1;
    if (y == null) return -1;
    return x.compareTo(y);
  }

  return [...items]..sort(
    (a, b) => switch (sort) {
      WardrobeSort.mostWorn => b.wearCount.compareTo(a.wearCount),
      _ =>
        a.wearCount != b.wearCount
            ? a.wearCount.compareTo(b.wearCount)
            : byLastWorn(a, b),
    },
  );
}

/// The wardrobe: fits saved, built and found in the user's photos; the pieces
/// themselves; and the user in the fits they've tried. The calendar is a
/// button away.
class WardrobeScreen extends ConsumerStatefulWidget {
  const WardrobeScreen({super.key, this.show});

  /// Opens on `saved`, `clothes` or `you` (`/wardrobe?show=`).
  final String? show;

  @override
  ConsumerState<WardrobeScreen> createState() => _WardrobeScreenState();
}

enum _FitsFrom {
  all('All'),
  saved('Saved'),
  built('Built by you'),
  photos('From your photos');

  const _FitsFrom(this.label);
  final String label;
}

class _WardrobeScreenState extends ConsumerState<WardrobeScreen> {
  late int _tab = switch (widget.show) {
    'clothes' => 1,
    'you' => 2,
    _ => 0,
  };
  late _FitsFrom _from = widget.show == 'saved'
      ? _FitsFrom.saved
      : _FitsFrom.all;
  String? _category;
  bool _rotation = false;
  WardrobeSort _sort = WardrobeSort.recent;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(wardrobeProvider.notifier).refreshIfStale();
    });
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(wardrobeProvider)
      ..invalidate(libraryProvider);
    try {
      await ref.read(wardrobeProvider.future);
    } catch (_) {
      // The page says so.
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = ref.watch(yesterdaysPlanProvider) != null;
    return ShellPage(
      child: RefreshIndicator(
        color: context.palette.accent,
        backgroundColor: AppColors.surface,
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = profileSide(box.maxWidth);
            final width = box.maxWidth - side * 2;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageHead(
                    'Wardrobe',
                    actions: [
                      IconAction(
                        Icons.calendar_month_outlined,
                        label: waiting
                            ? 'Calendar, a plan to confirm'
                            : 'Calendar',
                        dot: waiting,
                        onTap: () => context.push('/wardrobe/calendar'),
                      ),
                      HintAnchor(
                        id: 'wardrobe.import',
                        child: IconAction(
                          Icons.add_rounded,
                          label: 'Add clothes',
                          onTap: _add,
                        ),
                      ),
                    ],
                  ),
                ),
                const SliverToBoxAdapter(child: ImportBanner()),
                SliverToBoxAdapter(
                  child: TextTabs(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    labels: const ['Fits', 'Clothes', 'You'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                ),
                ...switch (_tab) {
                  0 => [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        child: const YesterdayCard(),
                      ),
                    ),
                    ..._fits(side, width),
                  ],
                  1 => _clothes(side, width),
                  _ => [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, 12, side, 0),
                      sliver: SliverToBoxAdapter(
                        child: YouSection(height: box.maxHeight),
                      ),
                    ),
                  ],
                },
                SliverToBoxAdapter(
                  child: SizedBox(
                    // A tab root draws under the floating bar: clear it.
                    height: 24 + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _add() async {
    final to = await showDripSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: 'Add clothes',
        children: [
          ActionRow(
            icon: Icons.photo_library_outlined,
            label: 'From my photos',
            detail: 'Pick pictures of your outfits. Drip cuts out every piece',
            onTap: () => Navigator.of(ctx).pop('/wardrobe/import'),
          ),
          ActionRow(
            icon: Icons.photo_camera_outlined,
            label: 'Snap one piece',
            detail: 'Lay it flat, take a picture',
            onTap: () => Navigator.of(ctx).pop('/wardrobe/capture'),
          ),
        ],
      ),
    );
    if (to != null && mounted) await context.push(to);
  }

  // ---- fits ----

  List<Widget> _fits(double side, double width) {
    final lib = ref.watch(libraryProvider);
    final looks = ref.watch(photoLooksProvider);
    final photos = ref.watch(photoFitsProvider);
    final today = ref.watch(todayProvider);
    final flush = side - kGutter;
    if (!lib.hasValue && photos.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: lib.hasError
              ? Trouble(
                  'Check your connection and give it another go.',
                  onRetry: () => ref.invalidate(libraryProvider),
                )
              : GridWaiting(side: side),
        ),
      ];
    }
    final all = <Object>[...looks.built, ...looks.saved, ...photos];
    if (all.isEmpty) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: flush),
          sliver: SliverToBoxAdapter(
            child: Blank(
              title: 'Every fit you like, in one place',
              body:
                  'Fits you save in the Scroll and build in the Studio '
                  'collect here. Add photos of your own outfits and those '
                  'show up too.',
              action: 'Open the Scroll',
              onAction: () => context.go('/scroll'),
              secondary: 'Add my photos',
              onSecondary: () => context.push('/wardrobe/import'),
            ),
          ),
        ),
      ];
    }
    final shown = switch (_from) {
      _FitsFrom.all => all,
      _FitsFrom.saved => looks.saved,
      _FitsFrom.built => looks.built,
      _FitsFrom.photos => photos,
    };
    return [
      SliverToBoxAdapter(
        child: PillRow(
          padding: EdgeInsets.symmetric(horizontal: side),
          children: [
            for (final f in _FitsFrom.values)
              ChoicePill(
                f.label,
                selected: f == _from,
                onTap: () => setState(() => _from = f),
              ),
          ],
        ),
      ),
      if (shown.isEmpty)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: flush),
          sliver: SliverToBoxAdapter(
            child: switch (_from) {
              _FitsFrom.photos => Blank(
                title: 'Your own outfits, laid out',
                body:
                    'Pick a few photos of you dressed up. Drip cuts out '
                    'what you wore and puts each outfit here.',
                action: 'Pick photos',
                onAction: () => context.push('/wardrobe/import'),
              ),
              _FitsFrom.built => Blank(
                title: 'Nothing built yet',
                body: 'Put your own fit together in the Studio.',
                action: 'Build a fit',
                onAction: () => context.push('/studio/builder'),
              ),
              _ => Blank(
                title: 'Nothing saved yet',
                body: 'Save a fit in the Scroll and it lands here.',
                action: 'Open the Scroll',
                onAction: () => context.go('/scroll'),
              ),
            },
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 8, side, 0),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columnsFor(width, tile: 172),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.66,
            ),
            itemCount: shown.length,
            itemBuilder: (context, i) => switch (shown[i]) {
              final PhotoLook look => Tap(
                onTap: () => _openLook(look),
                scale: 0.98,
                semanticLabel: look.title,
                child: LookPicture(look, radius: 18),
              ),
              final PhotoFit fit => Tap(
                onTap: () => _openPhotoFit(fit, today),
                scale: 0.98,
                semanticLabel: 'The fit you wore, ${dayName(fit.day, today)}',
                child: ItemsPicture(fit.items),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ),
    ];
  }

  void _openLook(PhotoLook look) {
    switch (look) {
      case SavedLook(:final fit):
        context.push('/outfit/${fit.id}');
      case BuiltLook(:final fit):
        ref.read(studioProvider.notifier).load(fit);
        context.push('/studio/builder');
      case TriedLook(:final job):
        context.push('/photoshoot/edit/${job.id}');
    }
  }

  Future<void> _openPhotoFit(PhotoFit fit, DateTime today) async {
    final pick = await showDripSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: 'You wore this',
        lead: dayName(fit.day, today),
        children: [
          Center(
            child: SizedBox(
              width: 170,
              height: 250,
              child: ItemsPicture(fit.items),
            ),
          ),
          const SizedBox(height: 14),
          ActionRow(
            icon: Icons.design_services_outlined,
            label: 'Open it in the Studio',
            detail: 'Swap a piece, see what else goes',
            onTap: () => Navigator.of(ctx).pop('studio'),
          ),
          ActionRow(
            icon: Icons.calendar_today_outlined,
            label: 'Wear it tomorrow',
            detail: 'Puts it on your calendar',
            onTap: () => Navigator.of(ctx).pop('plan'),
          ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    if (pick == 'studio') {
      openInStudio(ref, fit.items);
      await context.push('/studio/builder');
      return;
    }
    final day = DateTime(today.year, today.month, today.day + 1);
    try {
      await ref
          .read(wearMonthProvider(monthOf(day)).notifier)
          .log(
            day,
            WearDraft(itemIds: [for (final i in fit.items) i.id]),
            planned: true,
          );
      if (mounted) showDripToast(context, "It's on for tomorrow");
    } catch (_) {
      if (mounted) showDripToast(context, "Couldn't add it. Try again");
    }
  }

  // ---- clothes ----

  List<Widget> _clothes(double side, double width) {
    final load = ref.watch(wardrobeProvider);
    final items = load.value;
    if (items == null) {
      return [
        SliverToBoxAdapter(
          child: load.hasError
              ? Trouble(
                  'Check your connection and give it another go.',
                  onRetry: () => ref.invalidate(wardrobeProvider),
                )
              : GridWaiting(side: side),
        ),
      ];
    }
    if (items.isEmpty) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side - kGutter),
          sliver: SliverToBoxAdapter(
            child: HintAnchor(
              id: 'wardrobe.add',
              child: Blank(
                title: 'Your clothes, without the pile',
                body:
                    'Pick photos of your outfits and Drip builds your '
                    'wardrobe for you: every piece cut out and sorted.',
                action: 'Build it from my photos',
                onAction: () => context.push('/wardrobe/import'),
                secondary: 'Snap one piece',
                onSecondary: () => context.push('/wardrobe/capture'),
              ),
            ),
          ),
        ),
      ];
    }
    final rotation = ref.watch(rotationProvider).value ?? const <String>[];
    final present = {
      for (final i in items)
        if (i.isReady) i.category,
    };
    final categories = [
      for (final c in _categoryOrder)
        if (present.contains(c)) c,
    ];
    final worn = items.any((i) => i.wearCount > 0);
    final category = present.contains(_category) ? _category : null;
    final onRepeat = _rotation && rotation.isNotEmpty;
    final visible = sortWardrobe([
      for (final i in items)
        if ((category == null || i.category == category) &&
            (!onRepeat || rotation.contains(i.id)))
          i,
    ], _sort);
    final now = DateTime.now();
    final unworn = category != null || onRepeat || _sort != WardrobeSort.recent
        ? const <WardrobeItem>[]
        : [
            for (final i in items)
              if (i.isReady &&
                  i.lastWornAt != null &&
                  now.difference(i.lastWornAt!) > notWornFor)
                i,
          ];
    final columns = columnsFor(width, tile: 150);
    final tile = (width - 12 * (columns - 1)) / columns;
    final text = MediaQuery.textScalerOf(context).scale(42);
    final line = AppText.manrope(17, weight: FontWeight.w800);
    return [
      if (categories.length > 1 || rotation.isNotEmpty)
        SliverToBoxAdapter(
          child: PillRow(
            padding: EdgeInsets.symmetric(horizontal: side),
            children: [
              ChoicePill(
                'All',
                selected: category == null && !onRepeat,
                onTap: () => setState(() {
                  _category = null;
                  _rotation = false;
                }),
              ),
              if (rotation.isNotEmpty)
                ChoicePill(
                  'On repeat',
                  selected: onRepeat,
                  onTap: () => setState(() {
                    _rotation = !onRepeat;
                    _category = null;
                  }),
                ),
              for (final c in categories)
                ChoicePill(
                  c,
                  selected: category == c,
                  onTap: () => setState(() {
                    _category = category == c ? null : c;
                    _rotation = false;
                  }),
                ),
            ],
          ),
        ),
      if (unworn.isNotEmpty) ...[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 8, side, 10),
          sliver: SliverToBoxAdapter(
            child: Text('Not worn in a while', style: line),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 144 + 8 + text,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: side),
              itemCount: unworn.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(
                width: 126,
                child: GarmentCard(
                  item: unworn[i],
                  note: 'Last worn ${formatDay(unworn[i].lastWornAt!)}',
                ),
              ),
            ),
          ),
        ),
      ],
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 6, side, 2),
        sliver: SliverToBoxAdapter(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${visible.length} ${visible.length == 1 ? 'piece' : 'pieces'}',
                    style: line,
                  ),
                ),
                if (worn)
                  Tap(
                    onTap: () => setState(() => _sort = _sort.next),
                    semanticLabel: 'Sorted ${_sort.label}. Tap to change',
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Text(
                            _sort.label,
                            style: AppText.manrope(14, weight: FontWeight.w700),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.swap_vert_rounded,
                            size: 19,
                            color: AppColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
            mainAxisExtent: tile * 1.12 + 8 + text,
          ),
          itemCount: visible.length,
          itemBuilder: (_, i) => GarmentCard(item: visible[i]),
        ),
      ),
    ];
  }
}

/// A piece of the user's: its cut-out, its name, how often it's been worn.
class GarmentCard extends StatelessWidget {
  const GarmentCard({super.key, required this.item, this.note});
  final WardrobeItem item;

  /// Said under the name instead of how often it's been worn.
  final String? note;

  /// "Worn 9 times, last on 12 Mar", or how the cut-out is getting on.
  static String line(WardrobeItem item) {
    if (item.isProcessing) return 'Being cut out';
    if (item.isFailed) return 'Needs a better photo';
    if (item.wearCount == 0) return item.category;
    final last = item.lastWornAt;
    final times = item.wearCount == 1
        ? 'Worn once'
        : 'Worn ${item.wearCount} times';
    return last == null ? times : '$times, ${formatDay(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final sub = note ?? line(item);
    return Tap(
      onTap: () => context.push('/wardrobe/item/${item.id}'),
      scale: 0.98,
      semanticLabel: '${item.name}. $sub',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                18 * context.palette.roundness,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: kCollageGround,
                    child: Padding(
                      // A photo still being cut out fills the tile.
                      padding: EdgeInsets.all(item.isReady ? 12 : 0),
                      child: DripImage(
                        item.image,
                        fit: item.isReady ? BoxFit.contain : BoxFit.cover,
                        backdrop: false,
                        logicalWidth: 180,
                      ),
                    ),
                  ),
                  if (item.isProcessing)
                    const ColoredBox(
                      color: Color(0x990E1018),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.manrope(14, weight: FontWeight.w700, lineHeight: 19),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.manrope(
              12.5,
              lineHeight: 17,
              color: item.isFailed ? AppColors.red : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
