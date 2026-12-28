import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/contrast.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/like_burst.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/slide_up_sheet.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../hints/hints.dart';
import '../home/feed_controller.dart';
import '../home/feed_filters.dart';
import '../home/occasions.dart';
import '../outfits/fit_actions.dart';
import '../outfits/outfit_controller.dart';
import '../outfits/shop_sheet.dart';
import '../report/report_bug_sheet.dart';
import '../share/share_sheet.dart';
import '../tryon/start_tryon.dart';
import '../tryon/tryon_queue.dart';
import 'fit_pieces_sheet.dart';
import 'fit_words.dart';
import 'reel_physics.dart';
import 'shop_the_look.dart';

/// The Fashion Scroll: full-screen, one fit at a time, snapping vertically.
///
/// Fits come a page at a time from `GET /scroll` (ranked, not seen before);
/// the next page loads as you near the end, and the last page is a
/// "caught up" card. Each card reports how long it was on screen (`open` or
/// `skip`), which trains the ranking.
///
/// Only the visible page is built (`PageView.builder`), the next images are
/// pre-cached, and everything laid over the photo is either a gradient or a
/// small glass element. The room is dark and quiet, so the clothes are the
/// brightest thing on screen.
class FashionScrollScreen extends ConsumerStatefulWidget {
  const FashionScrollScreen({
    super.key,
    this.startId,
    this.occasion,
    this.brand,
  });

  /// Fit to open on (from Home). Null starts at the top of the feed.
  final String? startId;

  /// Only fits that suit this occasion (an `Occasions` id), from Home's
  /// occasion cards. Null is the full feed.
  final String? occasion;

  /// Only fits from this brand (a brand id from `/meta`). Null is every brand.
  final String? brand;

  @override
  ConsumerState<FashionScrollScreen> createState() =>
      _FashionScrollScreenState();
}

class _FashionScrollScreenState extends ConsumerState<FashionScrollScreen> {
  /// A card viewed at least this long counts as `open`, else `skip`.
  static const _openAfter = Duration(milliseconds: 2000);

  /// Start loading the next page this many cards before the end.
  static const _prefetch = 3;

  /// The feed this Scroll reads: the full one, or an occasion's.
  late final FeedFilter _filter = (
    occasion: widget.occasion,
    brand: widget.brand,
  );
  late final _feedProvider = scrollFeedProvider(_filter);

  PageController? _pc;

  /// The card on screen. A page turn moves this, not the whole screen.
  final _page = ValueNotifier(0);

  /// Where the next swipe is measured from (see [ReelPhysics]).
  final _paging = ReelPaging();
  String? _viewingId;
  final _viewing = Stopwatch();

  /// Held so the last card can still be reported from [dispose], when `ref`
  /// can no longer be used.
  FeedController? _feed;

  @override
  void dispose() {
    _reportView();
    _pc?.dispose();
    _page.dispose();
    super.dispose();
  }

  PageController _controllerFor(List<Outfit> items) {
    if (_pc != null) return _pc!;
    final start = widget.startId == null
        ? 0
        : items
              .indexWhere((o) => o.id == widget.startId)
              .clamp(0, items.length);
    _page.value = start;
    _paging.page = start;
    return _pc = PageController(initialPage: start);
  }

  /// The next two pictures, decoded at the size they'll be shown.
  void _precache(List<Outfit> items, int i) {
    final width = _pictureWidth(MediaQuery.sizeOf(context));
    for (final j in [i + 1, i + 2]) {
      if (j >= items.length) break;
      final source = FitPicture.source(items[j]);
      if (source.isEmpty) continue;
      precacheImage(
        dripImageFor(context, source, width),
        context,
        onError: (_, _) {},
      );
    }
  }

  /// Starts timing the card now on screen (reporting the previous one).
  void _startViewing(List<Outfit> items, int i) {
    final id = i < items.length ? items[i].id : null;
    if (id == _viewingId) return;
    _reportView();
    _feed = ref.read(_feedProvider.notifier);
    _viewingId = id;
    if (id != null) _feed?.reading(id);
    _viewing
      ..reset()
      ..start();
  }

  void _reportView() {
    final id = _viewingId;
    if (id == null) return;
    final dwell = _viewing.elapsed;
    _viewingId = null;
    _feed?.signal(
      id,
      dwell >= _openAfter ? 'open' : 'skip',
      dwellMs: dwell.inMilliseconds,
    );
  }

  void _onPage(FeedState feed, int i) {
    _page.value = i;
    _precache(feed.items, i);
    _startViewing(feed.items, i);
    if (i >= feed.items.length - _prefetch) {
      ref.read(_feedProvider.notifier).loadMore();
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  /// Opens the Scroll on [filter]'s fits, in place of this one.
  void _openFilter(FeedFilter filter) {
    if (filter == _filter) return;
    Haptics.tick();
    final to = scrollPath(filter: filter);
    if (context.canPop()) {
      context.pushReplacement(to);
    } else {
      context.go(to);
    }
  }

  void _pickOccasion() => showOccasionPicker(
    context,
    current: widget.occasion,
    onPick: (id) => _openFilter((occasion: id, brand: widget.brand)),
  );

  void _pickBrand() => showBrandPicker(
    context,
    current: widget.brand,
    onPick: (id) => _openFilter((occasion: widget.occasion, brand: id)),
  );

  void _toTop() {
    Haptics.tick();
    _pc?.animateToPage(0, duration: Motion.page, curve: Motion.out);
  }

  Widget _chrome() => Positioned(
    top: 0,
    left: 0,
    right: 0,
    child: _TopChrome(
      onBack: context.canPop() ? _back : null,
      filter: _filter,
      onOccasion: _pickOccasion,
      onBrand: _pickBrand,
    ),
  );

  /// Nothing suits both: say which, and widen by the narrower half first.
  Widget _nothing() {
    final occasion = Occasions.byId(widget.occasion)?.label;
    final brand = widget.brand == null
        ? null
        : brandLabel(ref.read(fitBrandsProvider), widget.brand!);
    if (occasion == null && brand == null) {
      return EmptyState(
        title: 'New fits are on their way',
        message: "You've seen everything we have for you. Check back soon.",
        actionLabel: 'Check again',
        onAction: () => ref.invalidate(_feedProvider),
      );
    }
    final both = occasion != null && brand != null;
    return EmptyState(
      title: both
          ? 'No $brand for ${occasion.toLowerCase()} yet'
          : brand != null
          ? 'No $brand fits yet'
          : 'Nothing for ${occasion!.toLowerCase()} yet',
      message: both
          ? 'Try every brand for it, or go back to the full feed.'
          : 'We add fits all the time. The full feed has plenty.',
      actionLabel: both ? 'Any brand' : 'Show me everything',
      onAction: () =>
          _openFilter(both ? (occasion: widget.occasion, brand: null) : anyFit),
    );
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(_feedProvider);
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        // Reached via the tab (no Home underneath): back goes Home, not out.
        if (!didPop) context.go('/home');
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Color(0xFF0E1018),
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: feed.when(
          loading: () => Stack(
            fit: StackFit.expand,
            children: [const _ReelSkeleton(), _chrome()],
          ),
          error: (e, _) =>
              ErrorState.from(e, onRetry: () => ref.invalidate(_feedProvider)),
          data: (state) {
            final items = state.items;
            if (items.isEmpty) {
              return Stack(
                fit: StackFit.expand,
                children: [_nothing(), _chrome()],
              );
            }
            final pc = _controllerFor(items);
            if (_viewingId == null && _page.value < items.length) {
              _startViewing(items, _page.value);
              _precache(items, _page.value);
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                NotificationListener<ScrollEndNotification>(
                  onNotification: (n) {
                    if (n.depth == 0) _paging.settle(n.metrics);
                    return false;
                  },
                  child: PageView.builder(
                    controller: pc,
                    scrollDirection: Axis.vertical,
                    // One swipe, one fit: ReelPhysics does the snapping.
                    pageSnapping: false,
                    physics: ReelPhysics(
                      _paging,
                      parent: const ClampingScrollPhysics(),
                    ),
                    // The fit after this one is built (and its picture
                    // decoded) before the swipe, so it slides in ready.
                    allowImplicitScrolling: true,
                    itemCount: items.length + 1,
                    onPageChanged: (i) => _onPage(state, i),
                    itemBuilder: (context, i) => i < items.length
                        ? _Depth(
                            controller: pc,
                            index: i,
                            child: _ReelPage(
                              key: ValueKey(items[i].id),
                              outfit: items[i],
                              index: i,
                              page: _page,
                            ),
                          )
                        : _FeedTail(
                            state: state,
                            onRetry: () =>
                                ref.read(_feedProvider.notifier).loadMore(),
                            onTop: _toTop,
                          ),
                  ),
                ),
                _chrome(),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// How wide a flat-lay gets on the Scroll's stage: what it's decoded for.
double _pictureWidth(Size screen) =>
    math.min(math.min(screen.width, 720) - 24, screen.height * 0.36);

/// The page after the last fit: loading the next page, a retry, or the end.
class _FeedTail extends StatelessWidget {
  const _FeedTail({
    required this.state,
    required this.onRetry,
    required this.onTop,
  });
  final FeedState state;
  final VoidCallback onRetry;
  final VoidCallback onTop;

  @override
  Widget build(BuildContext context) {
    if (state.hasMore && !state.loadMoreFailed) {
      return const _ReelSkeleton();
    }
    if (state.loadMoreFailed) {
      return ErrorState(message: "Couldn't load more fits.", onRetry: onRetry);
    }
    return EmptyState(
      title: "That's all of them",
      message: "You've seen every fit in here. New ones land soon.",
      actionLabel: 'Back to the top',
      onAction: onTop,
    );
  }
}

// ────────────────────────────────────────────────────────────────── chrome

/// The Scroll's top bar: back (when there's somewhere to go back to), then
/// what's being browsed: an occasion and a brand, each a pill that opens its
/// picker. They combine.
///
/// Solid tinted surfaces, never live blur: a blur here would be redrawn every
/// frame of every swipe underneath it, the main cause of jank on mid-range
/// Android phones.
class _TopChrome extends ConsumerWidget {
  const _TopChrome({
    required this.onBack,
    required this.filter,
    required this.onOccasion,
    required this.onBrand,
  });

  final VoidCallback? onBack;
  final FeedFilter filter;
  final VoidCallback onOccasion;
  final VoidCallback onBrand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brands = ref.watch(fitBrandsProvider);
    final occasion = Occasions.byId(filter.occasion)?.label;
    final brand = filter.brand == null
        ? null
        : brandLabel(brands, filter.brand!);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.35,
          child: Row(
            children: [
              if (onBack != null) ...[
                Tap(
                  onTap: onBack,
                  scale: 0.92,
                  semanticLabel: 'Back',
                  child: const _Scrim(
                    width: 48,
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 17,
                      color: AppColors.cream,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: _FilterPill(
                  label: occasion ?? 'Any occasion',
                  on: occasion != null,
                  semantic:
                      '${occasion == null ? 'Any occasion' : 'Fits for '
                                '$occasion'}. Change the occasion',
                  onTap: onOccasion,
                ),
              ),
              // An older server knows no brands: nothing to pick then.
              if (brands.isNotEmpty || brand != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: _FilterPill(
                    label: brand ?? 'Any brand',
                    on: brand != null,
                    semantic:
                        '${brand == null ? 'Any brand' : 'Fits from $brand'}. '
                        'Change the brand',
                    onTap: onBrand,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One half of the filter: cream when it's narrowing the feed.
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.on,
    required this.semantic,
    required this.onTap,
  });
  final String label;
  final bool on;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = on ? AppColors.base : AppColors.cream;
    return Tap(
      onTap: onTap,
      scale: 0.96,
      semanticLabel: semantic,
      child: ExcludeSemantics(
        child: _Scrim(
          on: on,
          padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(
                    14,
                    weight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dark, see-through pill that reads on any picture (pale flat-lays too)
/// without blurring what's under it.
class _Scrim extends StatelessWidget {
  const _Scrim({
    required this.child,
    this.width,
    this.padding,
    this.on = false,
  });
  final Widget child;
  final double? width;
  final EdgeInsetsGeometry? padding;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      padding: padding,
      decoration: BoxDecoration(
        color: on ? AppColors.cream : AppColors.base.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24 * context.palette.roundness),
      ),
      // As wide as its words, not as the row.
      child: Center(widthFactor: width == null ? 1 : null, child: child),
    );
  }
}

/// Depth on the way out: the fit you swipe away sinks back a little and
/// dims, so the next one reads as coming over it.
class _Depth extends StatelessWidget {
  const _Depth({
    required this.controller,
    required this.index,
    required this.child,
  });
  final PageController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Its own layer: the page underneath isn't repainted as this one moves.
    final page = RepaintBoundary(child: child);
    if (Motion.reduced(context)) return page;
    return AnimatedBuilder(
      animation: controller,
      child: page,
      builder: (context, child) {
        final at = controller.hasClients && controller.position.haveDimensions
            ? controller.page ?? index.toDouble()
            : index.toDouble();
        final out = (at - index).clamp(0.0, 1.0);
        // The same widgets every frame (only their values change), so the
        // page keeps its state while it moves.
        return Transform.scale(
          scale: 1 - 0.06 * out,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28 * out),
            clipBehavior: out > 0 ? Clip.antiAlias : Clip.none,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child!,
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45 * out),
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

// ──────────────────────────────────────────────────────────────────── page

/// One fit, full screen, on the theme's own dark cloth. The picture is the
/// hero: under it the name, a line or two in the fit's own colours, and what
/// it costs. Beside it, try on, like, save and share.
///
/// A flat-lay is shown whole in the space the chrome leaves (never cropped,
/// never under the info). An on-body photo stays full-bleed with the chrome
/// over a soft scrim. Once the user has tried it on, the picture turns over
/// to show them wearing it.
class _ReelPage extends ConsumerStatefulWidget {
  const _ReelPage({
    super.key,
    required this.outfit,
    required this.index,
    required this.page,
  });
  final Outfit outfit;
  final int index;

  /// The page on screen.
  final ValueListenable<int> page;

  @override
  ConsumerState<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends ConsumerState<_ReelPage> {
  int _burst = 0;
  bool _expanded = false;

  /// Turned over, to the user wearing it.
  bool _worn = false;

  /// Shop the look: the sheet is open on this spot's piece.
  int? _shopAt;
  late List<ShopSpot> _spots = shopSpots(widget.outfit);

  bool get _active => widget.page.value == widget.index;

  @override
  void initState() {
    super.initState();
    widget.page.addListener(_turned);
  }

  /// Leaving a card closes what was open on it.
  void _turned() {
    if (_active || (!_expanded && _shopAt == null)) return;
    setState(() {
      _expanded = false;
      _shopAt = null;
    });
  }

  @override
  void didUpdateWidget(_ReelPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.page, widget.page)) {
      old.page.removeListener(_turned);
      widget.page.addListener(_turned);
    }
    if (!identical(old.outfit, widget.outfit)) {
      _spots = shopSpots(widget.outfit);
      _shopAt = null;
    }
  }

  @override
  void dispose() {
    widget.page.removeListener(_turned);
    super.dispose();
  }

  void _openShop(int i) {
    Haptics.tick();
    setState(() => _shopAt = i);
  }

  void _closeShop() => setState(() => _shopAt = null);

  /// "Shop the look" for the tapped piece: the fit's pieces with a cut-out,
  /// starting at that one.
  Widget? _shopSheet() {
    final at = _shopAt;
    if (at == null || at >= _spots.length) return null;
    final pieces = [
      for (final p in widget.outfit.pieces)
        if (p.image != null && p.image!.isNotEmpty) p,
    ];
    if (pieces.isEmpty) return null;
    return FitPiecesSheet(
      key: ValueKey('shop-${widget.outfit.id}'),
      pieces: pieces,
      initial: pieces.indexOf(_spots[at].piece),
      onClose: _closeShop,
    );
  }

  void _doubleTapLike() {
    final id = widget.outfit.id;
    if (!ref.read(fitMarksProvider).isLiked(id)) {
      toggleLikeWithToast(context, ref, id);
    }
    Haptics.thump();
    setState(() => _burst++);
  }

  void _toggle() {
    Haptics.tick();
    setState(() => _expanded = !_expanded);
  }

  void _flip() {
    Haptics.commit();
    setState(() => _worn = !_worn);
  }

  @override
  Widget build(BuildContext context) {
    final fit = widget.outfit;
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    // Clear of the status bar and the top bar. `pad.bottom` already includes
    // the floating nav's height (the shell adds it).
    final top = pad.top + 60.0;
    final tone = StageTone.of(context.palette, tint: fit.tint, night: true);
    final worn =
        fit.wornImage ??
        ref.watch(
          tryOnQueueProvider.select((q) => q.value?.wearing(fit.id)?.outputUrl),
        );
    // It arrived while they were looking at it: turn it over for them.
    ref.listen(tryOnQueueProvider.select((q) => q.value?.wearing(fit.id)?.id), (
      was,
      now,
    ) {
      if (was == null && now != null && _active && !_worn) _flip();
    });
    final showWorn = _worn && worn != null;
    final photo = !fit.isCollage;
    final width = _pictureWidth(screen);

    final picture = _Turning(
      over: showWorn,
      front: photo
          ? DripImage(fit.image, alignment: Alignment.topCenter)
          : FitPicture(fit, logicalWidth: width, semanticLabel: fit.title),
      back: worn == null
          ? null
          : _Worn(image: worn, title: fit.title, full: photo),
    );

    return SlideUpSheet(
      sheet: _shopSheet(),
      onClose: _closeShop,
      heightFactor: 0.6,
      bottomInset: pad.bottom,
      child: StageGround(
        tone: tone,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo) ...[
              picture,
              _Shade(height: 150, colour: tone.ground, down: true),
              _Shade(height: screen.height * 0.5, colour: tone.ground),
            ],
            Column(
              children: [
                SizedBox(height: top),
                Expanded(
                  child: Stack(
                    children: [
                      // Double-tap to like covers the picture only. Over the
                      // rail it made every button wait for a second tap, and
                      // quick taps on Share liked the fit instead.
                      Positioned.fill(
                        child: HintAnchor(
                          id: 'scroll.stage',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onDoubleTap: _doubleTapLike,
                            onTap: _expanded ? _toggle : null,
                            child: photo
                                ? const SizedBox.expand()
                                : Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      4,
                                      12,
                                      10,
                                    ),
                                    child: _Shoppable(
                                      fit: fit,
                                      width: width,
                                      spots: showWorn ? const [] : _spots,
                                      onOpen: _expanded ? null : _openShop,
                                      child: picture,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 4,
                        bottom: 6,
                        top: 0,
                        child: Align(
                          alignment: Alignment.bottomRight,
                          // Smaller rather than overflowing on a short screen.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomRight,
                            child: IgnorePointer(
                              ignoring: _expanded,
                              child: AnimatedOpacity(
                                opacity: _expanded ? 0 : 1,
                                duration: Motion.dur(context, Motion.quick),
                                child: HintAnchor(
                                  id: 'scroll.rail',
                                  child: _ActionRail(
                                    outfit: fit,
                                    tryOn: _TryOnButton(
                                      outfit: fit,
                                      canFlip: worn != null,
                                      flipped: showWorn,
                                      onFlip: _flip,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _InfoPanel(
                  outfit: fit,
                  ground: tone.ground,
                  expanded: _expanded,
                  onToggle: _toggle,
                  bottom: pad.bottom,
                ),
              ],
            ),
            Center(child: LikeBurst(trigger: _burst, size: 110)),
          ],
        ),
      ),
    );
  }
}

/// Keeps words legible over a photo, in the page's own dark.
class _Shade extends StatelessWidget {
  const _Shade({required this.height, required this.colour, this.down = false});
  final double height;
  final Color colour;
  final bool down;

  @override
  Widget build(BuildContext context) => Positioned(
    top: down ? 0 : null,
    bottom: down ? null : 0,
    left: 0,
    right: 0,
    height: height,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: down ? Alignment.topCenter : Alignment.bottomCenter,
            end: down ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [
              colour.withValues(alpha: down ? 0.7 : 0.97),
              colour.withValues(alpha: 0),
            ],
            stops: [down ? 0 : 0.42, 1],
          ),
        ),
      ),
    ),
  );
}

/// The flat-lay with tap-to-shop laid exactly over it, so a tap on a piece is
/// that piece whatever the picture's shape.
class _Shoppable extends StatelessWidget {
  const _Shoppable({
    required this.fit,
    required this.width,
    required this.spots,
    required this.onOpen,
    required this.child,
  });
  final Outfit fit;
  final double width;
  final List<ShopSpot> spots;
  final ValueChanged<int>? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => PictureAspect(
    image: FitPicture.source(fit),
    logicalWidth: width,
    builder: (context, aspect) => Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: ShopTheLook(spots: spots, onOpen: onOpen, child: child),
      ),
    ),
  );
}

/// The user in the fit.
class _Worn extends StatelessWidget {
  const _Worn({required this.image, required this.title, required this.full});
  final String image;
  final String title;

  /// Edge to edge, behind the chrome (a photo fit), or a print on the stage.
  final bool full;

  @override
  Widget build(BuildContext context) {
    final picture = DripImage(
      image,
      logicalWidth: MediaQuery.sizeOf(context).width,
      alignment: Alignment.topCenter,
      backdrop: false,
      semanticLabel: 'You, wearing $title',
    );
    return full
        ? picture
        : ClipRRect(
            borderRadius: BorderRadius.circular(22 * context.palette.roundness),
            child: picture,
          );
  }
}

/// Turns a card over, once, briskly. Reduced motion swaps the sides instead.
class _Turning extends StatelessWidget {
  const _Turning({required this.over, required this.front, required this.back});
  final bool over;
  final Widget front;
  final Widget? back;

  @override
  Widget build(BuildContext context) {
    final back = this.back;
    if (back == null) return front;
    if (Motion.reduced(context)) return over ? back : front;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: over ? 1 : 0),
      duration: Motion.content,
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) {
        final behind = t > 0.5;
        // The far side is mirrored, so it's turned back round.
        final angle = (behind ? t - 1 : t) * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle),
          child: SizedBox.expand(child: behind ? back : front),
        );
      },
    );
  }
}

// ──────────────────────────────────────────────────────────── info panel

/// Under the picture: who made it (when a person did), its name, a sentence
/// in the fit's own colours, and its pieces to shop. Tapping the words opens the
/// rest of them in place.
class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.outfit,
    required this.ground,
    required this.expanded,
    required this.onToggle,
    required this.bottom,
  });
  final Outfit outfit;
  final Color ground;
  final bool expanded;
  final VoidCallback onToggle;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final creator = outfit.creator;
    final words = FitWords(outfit);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            // However big the text, the clothes keep half the screen.
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(18, 0, 18, bottom + 12),
            child: AnimatedSize(
              duration: Motion.dur(context, Motion.content),
              curve: Motion.out,
              alignment: Alignment.bottomCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (creator != null) _MadeBy(creator: creator),
                  Semantics(
                    button: true,
                    label:
                        '${outfit.title}. ${words.plain}. '
                        '${expanded ? 'Show less' : 'Show more'}',
                    excludeSemantics: true,
                    onTap: onToggle,
                    child: GestureDetector(
                      onTap: onToggle,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              outfit.title,
                              maxLines: expanded ? 3 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.display(21, lineHeight: 26),
                            ),
                            if (words.hasWords) ...[
                              const SizedBox(height: 4),
                              Text.rich(
                                words.painted(
                                  ground,
                                  AppText.manrope(
                                    14.5,
                                    lineHeight: 21,
                                    color: AppColors.cream.withValues(
                                      alpha: 0.88,
                                    ),
                                  ),
                                ),
                                maxLines: expanded ? null : 2,
                                overflow: expanded
                                    ? TextOverflow.clip
                                    : TextOverflow.ellipsis,
                              ),
                            ],
                            if (outfit.palette.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              FitSwatches(outfit.palette, named: expanded),
                            ],
                            if (expanded && words.facts.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                words.facts,
                                style: AppText.manrope(
                                  13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (outfit.pieces.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _ShopStrip(outfit: outfit),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MadeBy extends StatelessWidget {
  const _MadeBy({required this.creator});
  final FitCreator creator;

  @override
  Widget build(BuildContext context) {
    final avatar = creator.avatarUrl;
    return Tap(
      onTap: () => context.push('/u/${creator.username}'),
      semanticLabel: 'By ${creator.name}. Open their profile',
      scale: 0.985,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              if (avatar != null && avatar.isNotEmpty) ...[
                DripAvatar(avatar, size: 32),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  'By ${creator.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(14.5, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Shop the look": the pieces' cut-outs, the total and the budget band in
/// colour. Tapping opens the pieces over the feed; each links to its store.
class _ShopStrip extends ConsumerWidget {
  const _ShopStrip({required this.outfit});
  final Outfit outfit;

  static const _thumb = 40.0;
  static const _inBudget = Color(0xFF7BE0A0);
  static const _overBudget = Color(0xFFFFB27A);

  /// The server's budget band, said plainly, so a jump in price as the feed
  /// moves past the fits in budget doesn't come as a surprise.
  static (String, Color)? _band(String? band) => switch (band) {
    'in' => ('in budget', _inBudget),
    'over' => ('over budget', _overBudget),
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = outfit.price;
    final n = outfit.pieces.length;
    final faces = [
      for (final p in outfit.pieces)
        if (p.image?.isNotEmpty ?? false) p.imageSmall ?? p.image!,
    ].take(3).toList();
    final band = _band(outfit.budgetBand);
    return Tap(
      onTap: () {
        ref.read(feedProvider.notifier).signal(outfit.id, 'open');
        showShopSheet(
          context,
          outfit,
          onFullBreakdown: () => context.push('/outfit/${outfit.id}'),
        );
      },
      semanticLabel: 'Shop ${outfit.title}',
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        decoration: BoxDecoration(
          color: AppColors.cream.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(18 * context.palette.roundness),
        ),
        child: Row(
          children: [
            if (faces.isNotEmpty) ...[
              SizedBox(
                width: _thumb + (_thumb - 10) * (faces.length - 1),
                height: _thumb,
                child: Stack(
                  children: [
                    for (var i = faces.length - 1; i >= 0; i--)
                      Positioned(
                        left: i * (_thumb - 10),
                        child: Container(
                          width: _thumb,
                          height: _thumb,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE8DF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.base,
                              width: 1.5,
                            ),
                          ),
                          child: DripImage(
                            faces[i],
                            fit: BoxFit.contain,
                            logicalWidth: _thumb,
                            backdrop: false,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n == 1 ? 'Shop the piece' : 'Shop all $n pieces',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(15, weight: FontWeight.w800),
                  ),
                  if (total > 0)
                    Text.rich(
                      TextSpan(
                        text: formatPrice(total),
                        style: AppText.mono(13),
                        children: [
                          if (band != null)
                            TextSpan(
                              text: '  ${band.$1}',
                              style: AppText.manrope(
                                13,
                                weight: FontWeight.w700,
                                color: band.$2,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: AppColors.cream,
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────── rail

/// Try on, like, save, share, report. Try on is the loud one: it's what Drip
/// is for. No blur, so nothing is redrawn while the page moves.
class _ActionRail extends ConsumerWidget {
  const _ActionRail({required this.outfit, required this.tryOn});
  final Outfit outfit;
  final Widget tryOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (liked, saved) = ref.watch(
      fitMarksProvider.select(
        (m) => (m.isLiked(outfit.id), m.isSaved(outfit.id)),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        tryOn,
        const SizedBox(height: 8),
        _RailButton(
          icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: liked ? AppColors.red : AppColors.cream,
          size: 29,
          semantic: liked ? 'Unlike' : 'Like',
          onTap: () {
            Haptics.commit();
            toggleLikeWithToast(context, ref, outfit.id);
          },
        ),
        _RailButton(
          icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
          color: saved ? accentInk(context.palette) : AppColors.cream,
          semantic: saved ? 'Remove from saved' : 'Save',
          onTap: () {
            Haptics.commit();
            toggleSaveWithToast(context, ref, outfit.id);
          },
        ),
        _RailButton(
          icon: Icons.ios_share_rounded,
          size: 25,
          semantic: 'Share',
          onTap: () => showShareFit(context, outfit),
        ),
        _RailButton(
          icon: Icons.outlined_flag_rounded,
          color: AppColors.cream.withValues(alpha: 0.7),
          size: 23,
          semantic: 'Report a bug',
          onTap: () =>
              showReportBug(context, screen: 'scroll', fitId: outfit.id),
        ),
      ],
    );
  }
}

/// Puts the user in the fit. While that's being made it says so, and once
/// it's done it turns the card over.
class _TryOnButton extends ConsumerWidget {
  const _TryOnButton({
    required this.outfit,
    required this.canFlip,
    required this.flipped,
    required this.onFlip,
  });
  final Outfit outfit;
  final bool canFlip;
  final bool flipped;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = TryOnRequest.fit(
      outfit.id,
      title: outfit.title,
      image: outfit.thumb,
    );
    final waiting = ref.watch(
      tryOnQueueProvider.select((q) => q.value?.isWaitingFor(request) ?? false),
    );
    final p = context.palette;
    final (label, semantic, onTap) = waiting
        ? (
            'Coming',
            'Your try-on is on its way. Open your try-ons',
            () {
              context.push('/tryons');
            },
          )
        : canFlip
        ? (
            flipped ? 'The fit' : 'On you',
            flipped ? 'Show the fit' : 'Show it on you',
            onFlip,
          )
        : (
            'Try on',
            'Try this fit on',
            () {
              startTryOn(context, ref, request);
            },
          );
    final quiet = waiting || canFlip;
    final bg = quiet ? AppColors.cream : p.accent;
    final ink = quiet ? AppColors.base : p.onAccent;
    return Tap(
      onTap: onTap,
      scale: 0.9,
      semanticLabel: semantic,
      child: ExcludeSemantics(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: SizedBox(
            width: 68,
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (waiting)
                        SizedBox(
                          width: 46,
                          height: 46,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: ink,
                            // Held still when motion is reduced.
                            value: Motion.reduced(context) ? 0.35 : null,
                          ),
                        ),
                      Icon(
                        canFlip && !waiting
                            ? Icons.flip_camera_android_outlined
                            : Icons.checkroom_rounded,
                        size: 27,
                        color: ink,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  style: AppText.manrope(13, weight: FontWeight.w800).copyWith(
                    shadows: const [
                      Shadow(color: Color(0x99000000), blurRadius: 8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.semantic,
    required this.onTap,
    this.color = AppColors.cream,
    this.size = 28,
  });

  final IconData icon;
  final Color color;
  final double size;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      scale: 0.86,
      semanticLabel: semantic,
      child: SizedBox(
        width: 52,
        height: 50,
        child: Center(
          child: AnimatedSwitcher(
            duration: Motion.dur(context, Motion.quick),
            switchInCurve: Curves.easeOutBack,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              icon,
              key: ValueKey(icon),
              size: size,
              color: color,
              shadows: const [Shadow(color: Color(0x99000000), blurRadius: 10)],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────── loading

/// Loading placeholder: the same silhouette as a reel page.
class _ReelSkeleton extends StatelessWidget {
  const _ReelSkeleton();

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return StageGround(
      tone: StageTone.of(context.palette, night: true),
      child: ShimmerScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, pad.top + 72, 18, pad.bottom + 14),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1080 / 1800,
                    child: Skeleton(radius: 24),
                  ),
                ),
              ),
              SizedBox(height: 22),
              Skeleton(width: 210, height: 20, radius: 8),
              SizedBox(height: 12),
              Skeleton(width: 280, height: 13, radius: 6),
              SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: Skeleton(height: 56, radius: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
