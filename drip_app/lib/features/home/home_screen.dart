import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../data/mock/mock_content.dart';
import '../../data/models/outfit.dart';
import '../../routing/main_shell.dart';
import '../brands/brand_logo.dart';
import '../hints/hints.dart';
import '../outfits/outfit_controller.dart';
import '../session/session_controller.dart';
import '../social/social_controller.dart';
import 'bell_menu.dart';
import 'creator_takeover.dart';
import 'feed_controller.dart';
import 'feed_filters.dart';
import 'occasion_stage.dart';
import 'occasions.dart';
import 'piece_shelf.dart';
import 'today_pick.dart';
import 'warm_up.dart';

/// Home: today's pick, the newest fit from the user's people, occasions, a
/// brand to start from, then the pieces themselves shelf by shelf.
/// Tools and news live under the bell.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(warmUpProvider);
    // Only the fits matter here: paging in the Scroll must not rebuild Home.
    final feed = ref.watch(
      feedProvider.select((f) => f.whenData((s) => s.items)),
    );
    return ShellPage(
      child: Column(
        children: [
          const _HomeHeader(),
          Expanded(
            child: feed.when(
              skipLoadingOnRefresh: true,
              // Placeholders shaped like the real layout, not a spinner.
              loading: () => const _HomeSkeleton(),
              error: (e, _) => ErrorState.from(
                e,
                onRetry: () => ref.invalidate(feedProvider),
              ),
              data: (fits) => _HomeBody(fits: fits),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────── header

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const DripWordmark(height: 30),
            Align(
              alignment: Alignment.centerLeft,
              // Like Instagram: + opens the camera (swiping right does too).
              child: HintAnchor(
                id: 'home.camera',
                child: GlassIconButton(
                  semanticLabel: 'Open the camera',
                  onTap: openCamera(context),
                  child: const Icon(
                    Icons.add_rounded,
                    size: 24,
                    color: AppColors.cream,
                  ),
                ),
              ),
            ),
            const Align(alignment: Alignment.centerRight, child: BellButton()),
          ],
        ),
      ),
    );
  }
}

/// The app's camera: garment capture, full screen. Opened from the + on Home
/// or by swiping right on Home.
VoidCallback openCamera(BuildContext context) =>
    () => context.push('/wardrobe/capture');

/// Opens the Scroll on [fit] (or at the top).
void _openScroll(BuildContext context, [Outfit? fit]) {
  Haptics.tick();
  TabDirection.value = 1;
  context.go(scrollPath(id: fit?.id));
}

// ──────────────────────────────────────────────────────────────────── body

class _HomeBody extends ConsumerStatefulWidget {
  const _HomeBody({required this.fits});
  final List<Outfit> fits;

  @override
  ConsumerState<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends ConsumerState<_HomeBody> {
  final _scroll = ScrollController();

  /// The sections that take a whole page.
  late final _pages = [
    for (var i = 0; i <= PieceKind.values.length; i++) GlobalKey(),
  ];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Where the last scroll began: which way they were going.
  double _from = 0;

  /// Scrolling that stops a little off a full page finishes the job, so the
  /// page is seen whole. Further off than that, it's left where they put it;
  /// except between two kinds of clothes, where there's nothing to see but
  /// two halves: there it goes on the way it was going.
  bool _settle(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification) _from = n.metrics.pixels;
    if (n is ScrollEndNotification) {
      // Once the last of the movement has been laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return false;
  }

  void _finish() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.isScrollingNotifier.value) return; // Off again.
    final view = context.findRenderObject();
    if (view is! RenderBox || !view.hasSize) return;
    final height = view.size.height;
    double? nearest, above, below;
    for (final (i, key) in _pages.indexed) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      if (box.size.height < 100) continue;
      final off = box.localToGlobal(Offset.zero, ancestor: view).dy;
      if (nearest == null || off.abs() < nearest.abs()) nearest = off;
      if (i == 0) continue;
      if (off <= 0) above = off;
      if (off > 0 && off < height) below ??= off;
    }
    if (nearest == null || nearest.abs() < 1) return;
    if (above != null && below != null) {
      // Barely moved: back to the page they were on.
      final down = _scroll.offset > _from;
      final moved = down ? -above : below;
      nearest = (moved > height * 0.12) == down ? below : above;
    } else if (nearest.abs() > height * 0.24) {
      return;
    }
    _scroll.animateTo(
      (_scroll.offset + nearest).clamp(0.0, _scroll.position.maxScrollExtent),
      duration: Motion.dur(context, Motion.content),
      curve: Motion.out,
    );
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(libraryProvider)
      ..invalidate(noticesProvider)
      ..invalidate(feedProvider);
    for (final k in PieceKind.values) {
      ref.invalidate(shelfProvider(k));
    }
    try {
      await ref.read(feedProvider.future);
    } catch (_) {
      // The screen says what went wrong.
    }
    Haptics.tick();
  }

  @override
  Widget build(BuildContext context) {
    final fits = widget.fits;
    final pick = fits.isEmpty ? null : fits.first;
    final theirs = creatorFit(fits.skip(1).toList());
    // The occasions picked in onboarding lead.
    final picked = ref.watch(onboardingProvider.select((p) => p.occasions));
    final occasions = Occasions.pickedFirst(picked);
    final mq = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, room) {
        // Everything under the header, behind the glass bar too. What's on the
        // page keeps itself clear of the bar.
        final frame = math.max(460.0, room.maxHeight);
        return RefreshIndicator(
          color: context.palette.accent,
          backgroundColor: AppColors.surface,
          onRefresh: _refresh,
          child: NotificationListener<ScrollNotification>(
            onNotification: _settle,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _Greeting(),
                            if (pick == null)
                              const _NothingYet()
                            else
                              TodayPick(
                                fit: pick,
                                onOpen: () => _openScroll(context, pick),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (theirs != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 28),
                      child: CreatorTakeover(
                        fit: theirs,
                        height: frame - mq.padding.bottom,
                        onOpen: () => _openScroll(context, theirs),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: HintAnchor(
                      id: 'home.occasions',
                      child: OccasionStage(
                        key: _pages[0],
                        occasions: occasions,
                        height: frame,
                        onOpen: (o) => openFilteredScroll(context, (
                          occasion: o.id,
                          brand: null,
                        )),
                        onAll: () => _browse(context, BrowseBy.occasion),
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: _Brands()),
                const SliverToBoxAdapter(child: SizedBox(height: 26)),
                // Built as they come near, so their pieces load as they come near.
                SliverList.separated(
                  itemCount: PieceKind.values.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => KindStage(
                    PieceKind.values[i],
                    key: _pages[i + 1],
                    height: frame,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      40,
                      16,
                      mq.padding.bottom + 20,
                    ),
                    child: const _AskTaylor(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ──────────────────────────────────────────────────────────────── greeting

/// The clock the greeting reads. Tests swap it to pin the time of day.
DateTime Function() homeClock = DateTime.now;

/// One short hello, by name.
class _Greeting extends ConsumerWidget {
  const _Greeting();

  static String _hello(DateTime t) => switch (t.hour) {
    >= 5 && < 12 => 'Morning',
    >= 12 && < 17 => 'Afternoon',
    >= 17 && < 22 => 'Evening',
    _ => 'Up late',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(
      myProfileProvider.select((p) => p.value?.name.trim() ?? ''),
    );
    final first = name.isEmpty ? '' : name.split(' ').first;
    final hello = _hello(homeClock());
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
      child: Semantics(
        header: true,
        child: Text(
          first.isEmpty ? '$hello.' : '$hello, $first.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.3),
          style: AppText.display(23, lineHeight: 28),
        ),
      ),
    );
  }
}

/// Nothing in the feed yet: say so, and offer the person who can help.
class _NothingYet extends StatelessWidget {
  const _NothingYet();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = StageTone.of(p);
    return ClipRRect(
      borderRadius: BorderRadius.circular(30 * p.roundness),
      child: StageGround(
        tone: tone,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'New fits are on their way.',
                style: AppText.display(24, color: tone.ink, lineHeight: 29),
              ),
              const SizedBox(height: 8),
              Text(
                "You've seen everything we have for you right now. Taylor can "
                'put one together while you wait.',
                style: AppText.manrope(
                  15,
                  color: tone.ink.withValues(alpha: 0.84),
                  lineHeight: 22,
                ),
              ),
              const SizedBox(height: 20),
              AppButton(
                label: 'Ask Taylor',
                caps: false,
                onPressed: () => context.push('/stylist'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────── brands

/// Occasions and brands, all of them, from Home: picking one opens its fits.
void _browse(BuildContext context, BrowseBy by) => showBrowse(
  context,
  start: by,
  current: anyFit,
  onPick: (f) {
    if (f != anyFit) openFilteredScroll(context, f);
  },
);

/// Shop by brand: their own logos. Hidden until the server knows brands with
/// fits.
class _Brands extends ConsumerWidget {
  const _Brands();

  static const _shown = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brands = ref.watch(fitBrandsProvider);
    if (brands.isEmpty) return const SizedBox.shrink();
    // The ones with the most fits, logos first.
    final top = [
      ...brands.where((b) => hasBrandLogo(b.id)),
      ...brands.where((b) => !hasBrandLogo(b.id)),
    ].take(_shown).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 38, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              header: true,
              child: Text(
                'Shop by brand',
                style: AppText.display(22, lineHeight: 27),
              ),
            ),
          ),
          const SizedBox(height: 14),
          BrandGrid(
            brands: top,
            onPick: (id) =>
                openFilteredScroll(context, (occasion: null, brand: id)),
          ),
          const SizedBox(height: 4),
          TextAction(
            brands.length > top.length
                ? 'All ${brands.length} brands'
                : 'Pick a brand',
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onTap: () => _browse(context, BrowseBy.brand),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────── taylor

class _AskTaylor extends StatelessWidget {
  const _AskTaylor();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tap(
      onTap: () => context.push('/stylist'),
      semanticLabel: 'Ask Taylor, your stylist',
      scale: 0.985,
      child: ExcludeSemantics(
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24 * p.roundness),
              child: SizedBox(
                width: 116,
                height: 116,
                child: DripImage(MockContent.taylorAvatar, logicalWidth: 116),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Still stuck?',
                    style: AppText.display(20, lineHeight: 25),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tell Taylor the plan. She picks the fit and says why.',
                    style: AppText.manrope(
                      14,
                      color: AppColors.muted,
                      lineHeight: 20,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────── loading

/// The hero's own shape, waiting.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Greeting(),
            Skeleton(
              height: TodayPick.pictureHeight(MediaQuery.of(context)) + 176,
              radius: 30 * context.palette.roundness,
            ),
          ],
        ),
      ),
    );
  }
}
