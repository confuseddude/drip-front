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
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/like_burst.dart';
import '../../core/widgets/line_icon.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/slide_up_sheet.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../brands/brand_logo.dart';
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
import 'fit_reading.dart';
import 'fit_words.dart';
import 'reel_parts.dart';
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
    final width = _pictureWidth(context);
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

  void _browse() => showBrowse(
    context,
    current: _filter,
    // Straight to what they're using, else to occasions.
    start: widget.brand != null && widget.occasion == null
        ? BrowseBy.brand
        : BrowseBy.occasion,
    onPick: _openFilter,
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
      onBrowse: _browse,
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
                        ? ReelDepth(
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

/// Where a flat-lay stands: edge to edge, from just under the status bar to
/// behind the words (their shade starts below the shoes).
({double top, double bottom}) _standing(BuildContext context) {
  final pad = MediaQuery.paddingOf(context);
  final words = MediaQuery.textScalerOf(context)
      .clamp(maxScaleFactor: 1.5)
      .scale(68);
  // `pad.bottom` already has the floating nav's height (the shell adds it).
  return (top: pad.top + 24, bottom: pad.bottom + words + 70);
}

/// How wide the picture gets: what it's decoded for.
double _pictureWidth(BuildContext context) {
  final screen = MediaQuery.sizeOf(context);
  final at = _standing(context);
  return math.min(screen.width, (screen.height - at.top - at.bottom) * 0.6);
}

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

/// The Scroll's top bar: back (when there's somewhere to go back to), then the
/// one control for what's being browsed. It names what's on (the brand by its
/// logo) and opens occasions and brands together.
class _TopChrome extends ConsumerWidget {
  const _TopChrome({
    required this.onBack,
    required this.filter,
    required this.onBrowse,
  });

  final VoidCallback? onBack;
  final FeedFilter filter;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final occasion = Occasions.byId(filter.occasion)?.label;
    final id = filter.brand;
    final brand = id == null
        ? null
        : brandLabel(ref.watch(fitBrandsProvider), id);
    final on = [?occasion, ?brand].join(', ');
    Widget word(String s) => Flexible(
      child: Text(
        s,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.manrope(14.5, weight: FontWeight.w800),
      ),
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.35,
          child: Row(
            children: [
              if (onBack != null) ...[
                ReelBack(onTap: onBack!),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Tap(
                  onTap: onBrowse,
                  scale: 0.96,
                  semanticLabel: on.isEmpty
                      ? 'Browse by occasion or brand'
                      : 'Showing $on. Browse something else',
                  child: ExcludeSemantics(
                    child: ReelPill(
                      padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (on.isEmpty) word('Browse'),
                          if (occasion != null) word(occasion),
                          if (occasion != null && brand != null)
                            const SizedBox(width: 10),
                          if (brand != null)
                            hasBrandLogo(id!)
                                ? _LogoChip(id: id, label: brand)
                                : word(brand),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: AppColors.cream,
                          ),
                        ],
                      ),
                    ),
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

class _LogoChip extends StatelessWidget {
  const _LogoChip({required this.id, required this.label});
  final String id;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: brandGround(id),
      borderRadius: BorderRadius.circular(10 * context.palette.roundness),
    ),
    child: BrandLogo(id, label: label, box: const Size(76, 24)),
  );
}

// ──────────────────────────────────────────────────────────────────── page

/// One fit with the whole screen to itself: no card and no frame, the clothes
/// standing straight on the page, edge to edge. Over the foot of it the name,
/// why it works, and its pieces to shop. Beside it, try on, like, save, share.
///
/// The page is dark, lit behind the clothes by as much as they need to stand
/// out from it. An on-body photo fills it corner to corner. Once the user has tried it on, the picture turns over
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
    final at = _standing(context);
    final tone = StageTone.behind(
      context.palette,
      tint: fit.tint,
      clothes: [
        for (final p in fit.pieces)
          if (p.hex != null && p.slot != 'ACCESSORY') p.hex!,
      ],
    );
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
    final width = _pictureWidth(context);
    final print = FitPicture.printGround(fit);

    final picture = _Turning(
      over: showWorn,
      front: photo
          ? DripImage(fit.image, alignment: Alignment.topCenter)
          : ColoredBox(
              // An older flat-lay's own ground, carried to the edges.
              color: print ?? Colors.transparent,
              child: Padding(
                padding: EdgeInsets.only(top: at.top, bottom: at.bottom),
                child: _Shoppable(
                  fit: fit,
                  width: width,
                  spots: showWorn ? const [] : _spots,
                  onOpen: _expanded ? null : _openShop,
                  child: FitPicture(
                    fit,
                    logicalWidth: width,
                    bare: true,
                    semanticLabel: fit.title,
                  ),
                ),
              ),
            ),
      back: worn == null ? null : _Worn(image: worn, title: fit.title),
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
            // Double-tap to like covers the picture only. Over the rail it
            // made every button wait for a second tap, and quick taps on Share
            // liked the fit instead.
            HintAnchor(
              id: 'scroll.stage',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: _doubleTapLike,
                onTap: _expanded ? _toggle : null,
                child: picture,
              ),
            ),
            if (photo || showWorn || print != null)
              ReelShade(height: 150, colour: tone.ground, down: true),
            // The words' own dark, deeper while they're all open.
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _expanded ? 1 : 0,
                duration: Motion.dur(context, Motion.content),
                child: ColoredBox(color: tone.ground.withValues(alpha: 0.72)),
              ),
            ),
            ReelShade(
              height: photo || showWorn ? screen.height * 0.5 : at.bottom + 36,
              colour: tone.ground,
            ),
            Column(
              children: [
                SizedBox(height: pad.top + 60),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4, bottom: 6),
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

/// The user in the fit, corner to corner behind the words.
class _Worn extends StatelessWidget {
  const _Worn({required this.image, required this.title});
  final String image;
  final String title;

  @override
  Widget build(BuildContext context) => DripImage(
    image,
    logicalWidth: MediaQuery.sizeOf(context).width,
    alignment: Alignment.topCenter,
    backdrop: false,
    semanticLabel: 'You, wearing $title',
  );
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

/// At the foot of the picture: who made it (when a person did), its name, the
/// colour theory it runs on and why that works, and its pieces to shop.
/// Tapping the words opens the whole explanation in place.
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
    final reading = FitReading.of(outfit);
    // Their own words about their fit come first.
    final own = creator != null && words.hasWords;
    final line = AppText.manrope(
      14.5,
      lineHeight: 21,
      color: AppColors.cream.withValues(alpha: 0.9),
    );
    final short = reading == null || own
        ? words.painted(ground, line)
        : TextSpan(
            children: [
              TextSpan(
                text: '${reading.theory}. ',
                style: line.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.cream,
                ),
              ),
              words.paint(reading.colours, ground, line, also: reading.names),
            ],
          );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            // However big the text, the clothes keep half the screen; opened,
            // it's there to be read.
            maxHeight:
                MediaQuery.sizeOf(context).height * (expanded ? 0.78 : 0.5),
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
                        '${outfit.title}. '
                        '${reading == null || own ? words.plain : '${reading.theory}. ${reading.colours}'} '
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
                            if (!expanded || reading == null || own) ...[
                              if (short.toPlainText().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text.rich(
                                  short,
                                  maxLines: expanded ? null : 2,
                                  overflow: expanded
                                      ? TextOverflow.clip
                                      : TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                            if (expanded) ...[
                              if (outfit.palette.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                FitSwatches(outfit.palette, named: true),
                              ],
                              if (reading != null)
                                FitWhy(outfit, reading, ground: ground),
                              if (words.facts.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Text(
                                  words.facts,
                                  style: AppText.manrope(
                                    13,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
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

/// Try on, like, save, share, report: five of the same button. Nothing is
/// louder than the clothes.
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
        RailButton(
          icon: liked ? LineIcon.heartOn : LineIcon.heart,
          color: liked ? AppColors.red : AppColors.cream,
          semantic: liked ? 'Unlike' : 'Like',
          onTap: () {
            Haptics.commit();
            toggleLikeWithToast(context, ref, outfit.id);
          },
        ),
        RailButton(
          icon: saved ? LineIcon.bookmarkOn : LineIcon.bookmark,
          semantic: saved ? 'Remove from saved' : 'Save',
          onTap: () {
            Haptics.commit();
            toggleSaveWithToast(context, ref, outfit.id);
          },
        ),
        RailButton(
          icon: LineIcon.share,
          semantic: 'Share',
          onTap: () => showShareFit(context, outfit),
        ),
        RailButton(
          icon: LineIcon.flag,
          semantic: 'Report a bug',
          onTap: () =>
              showReportBug(context, screen: 'scroll', fitId: outfit.id),
        ),
      ],
    );
  }
}

/// Puts the user in the fit. While that's being made it says so, and once
/// it's done it turns the picture over.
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
    if (waiting) {
      return RailButton(
        icon: LineIcon.hanger,
        waiting: true,
        semantic: 'Your try-on is on its way. Open your try-ons',
        onTap: () => context.push('/tryons'),
      );
    }
    if (canFlip) {
      return RailButton(
        icon: LineIcon.turn,
        semantic: flipped ? 'Show the fit' : 'Show it on you',
        onTap: onFlip,
      );
    }
    return RailButton(
      icon: LineIcon.hanger,
      semantic: 'Try this fit on',
      onTap: () => startTryOn(context, ref, request),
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
              Spacer(),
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
