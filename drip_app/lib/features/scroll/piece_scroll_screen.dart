import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/line_icon.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../brands/brand_logo.dart';
import '../home/feed_filters.dart';
import '../home/piece_shelf.dart';
import '../outfits/shop_sheet.dart';
import '../photoshoot/picture_out.dart' show shareOrigin;
import '../studio/colour_theory.dart';
import '../tryon/start_tryon.dart';
import '../tryon/tryon_queue.dart';
import 'reel_parts.dart';
import 'reel_physics.dart';

/// Nothing but one kind of piece, full screen, a swipe at a time: tops, or
/// shoes, or layers. Opened from that kind's page on Home, on the piece that
/// was showing.
class PieceScrollScreen extends ConsumerStatefulWidget {
  const PieceScrollScreen({super.key, required this.kind, this.startId});
  final PieceKind kind;
  final String? startId;

  @override
  ConsumerState<PieceScrollScreen> createState() => _PieceScrollScreenState();
}

class _PieceScrollScreenState extends ConsumerState<PieceScrollScreen> {
  /// Ask for more this many pieces before the end.
  static const _prefetch = 5;

  PageController? _pc;
  final _paging = ReelPaging();
  bool _asking = false;

  @override
  void dispose() {
    _pc?.dispose();
    super.dispose();
  }

  PageController _controllerFor(List<StudioPiece> items) {
    if (_pc != null) return _pc!;
    final at = items.indexWhere((p) => p.id == widget.startId);
    final start = at < 0 ? 0 : at;
    _paging.page = start;
    return _pc = PageController(initialPage: start);
  }

  Future<void> _more() async {
    if (_asking) return;
    _asking = true;
    await ref.read(shelfProvider(widget.kind).notifier).loadMore();
    _asking = false;
    if (mounted) setState(() {});
  }

  void _onPage(List<StudioPiece> items, int i) {
    for (final j in [i + 1, i + 2]) {
      if (j >= items.length) break;
      precacheImage(
        dripImageFor(context, items[j].image, _pictureWidth(context)),
        context,
        onError: (_, _) {},
      );
    }
    if (i >= items.length - _prefetch) _more();
  }

  void _back() => context.canPop() ? context.pop() : context.go('/home');

  void _pickKind() => showDripSheet<void>(
    context,
    builder: (ctx) => SheetContent(
      title: 'Show me',
      children: [
        for (final k in PieceKind.values)
          PickRow(
            label: k.label,
            on: k == widget.kind,
            onTap: () {
              Navigator.of(ctx).pop();
              if (k == widget.kind) return;
              Haptics.tick();
              context.pushReplacement(piecesPath(k));
            },
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pieces = ref.watch(shelfProvider(widget.kind));
    final word = widget.kind.label.toLowerCase();
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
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
        child: Stack(
          fit: StackFit.expand,
          children: [
            pieces.when(
              skipLoadingOnReload: true,
              loading: () => const _Waiting(),
              error: (e, _) => ErrorState.from(
                e,
                onRetry: () => ref.invalidate(shelfProvider(widget.kind)),
              ),
              data: (items) => items.isEmpty
                  ? EmptyState(
                      title: 'No $word yet',
                      message: 'We add new pieces all the time.',
                      actionLabel: 'Back to Home',
                      onAction: () => context.go('/home'),
                    )
                  : _feed(items),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.35,
                    child: Row(
                      children: [
                        ReelBack(onTap: _back),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Tap(
                            onTap: _pickKind,
                            scale: 0.96,
                            semanticLabel: 'Showing $word. Show something else',
                            child: ExcludeSemantics(
                              child: ReelPill(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  10,
                                  0,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.kind.label,
                                      style: AppText.manrope(
                                        14.5,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _feed(List<StudioPiece> items) {
    final pc = _controllerFor(items);
    final more = ref.read(shelfProvider(widget.kind).notifier).hasMore;
    return NotificationListener<ScrollEndNotification>(
      onNotification: (n) {
        if (n.depth == 0) _paging.settle(n.metrics);
        return false;
      },
      child: PageView.builder(
        controller: pc,
        scrollDirection: Axis.vertical,
        // One swipe, one piece: ReelPhysics does the snapping.
        pageSnapping: false,
        physics: ReelPhysics(_paging, parent: const ClampingScrollPhysics()),
        allowImplicitScrolling: true,
        itemCount: items.length + 1,
        onPageChanged: (i) => _onPage(items, i),
        itemBuilder: (context, i) => i < items.length
            ? ReelDepth(
                controller: pc,
                index: i,
                child: _PiecePage(key: ValueKey(items[i].id), piece: items[i]),
              )
            : _asking
            ? const _Waiting()
            : EmptyState(
                title: more ? "Couldn't load more" : "That's all of them",
                message: more
                    ? 'Check your connection and try again.'
                    : "You've seen every one we have. New ones land soon.",
                actionLabel: more ? 'Try again' : 'Back to the top',
                onAction: () {
                  if (more) {
                    _more();
                    setState(() {});
                  } else {
                    pc.animateToPage(
                      0,
                      duration: Motion.page,
                      curve: Motion.out,
                    );
                  }
                },
              ),
      ),
    );
  }
}

double _pictureWidth(BuildContext context) =>
    math.min(MediaQuery.sizeOf(context).width, 640) - 24;

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => StageGround(
    tone: StageTone.of(context.palette, night: true),
    child: const ShimmerScope(
      child: Center(child: Skeleton(width: 250, height: 340, radius: 28)),
    ),
  );
}

/// One piece with the page to itself.
class _PiecePage extends ConsumerWidget {
  const _PiecePage({super.key, required this.piece});
  final StudioPiece piece;

  Future<void> _share(BuildContext context) async {
    final url = piece.buyUrl ?? '';
    final from = piece.brand == null ? '' : ' from ${piece.brand}';
    final origin = shareOrigin(context);
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: '${piece.name}$from ${url.isEmpty ? '' : url}'.trim(),
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (context.mounted) showDripToast(context, "Couldn't open sharing");
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final pad = MediaQuery.paddingOf(context);
    final hex = piece.hex;
    final tone = StageTone.behind(p, tint: hex, clothes: [?hex]);
    final wished = ref.watch(
      wishedPiecesProvider.select((w) => w.containsKey(piece.id)),
    );
    final request = TryOnRequest.pieces(
      [piece.id],
      title: piece.name,
      image: piece.image,
    );
    final waiting = ref.watch(
      tryOnQueueProvider.select((q) => q.value?.isWaitingFor(request) ?? false),
    );
    void shop() =>
        openStoreLink(context, piece.buyUrl, store: piece.brand ?? '');
    return StageGround(
      tone: tone,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ReelShade(height: pad.bottom + 230, colour: tone.ground),
          Column(
            children: [
              SizedBox(height: pad.top + 58),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Tap(
                        onTap: shop,
                        scale: 1,
                        semanticLabel: '${piece.name}. Open it in the shop',
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                          child: DripImage(
                            piece.image,
                            fit: BoxFit.contain,
                            logicalWidth: _pictureWidth(context),
                            backdrop: false,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: 6,
                      top: 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomRight,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RailButton(
                              icon: LineIcon.hanger,
                              waiting: waiting,
                              semantic: waiting
                                  ? 'Your try-on is on its way. Open your '
                                        'try-ons'
                                  : 'Try this on',
                              onTap: () => waiting
                                  ? context.push('/tryons')
                                  : startTryOn(context, ref, request),
                            ),
                            RailButton(
                              icon: wished ? LineIcon.heartOn : LineIcon.heart,
                              color: wished ? AppColors.red : AppColors.cream,
                              semantic: wished
                                  ? 'Take ${piece.name} off your wishlist'
                                  : 'Add ${piece.name} to your wishlist',
                              onTap: () => toggleWish(context, ref, piece.id),
                            ),
                            RailButton(
                              icon: LineIcon.share,
                              semantic: 'Share',
                              onTap: () => _share(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _PieceWords(piece: piece, ground: tone.ground, onShop: shop),
              SizedBox(height: pad.bottom + 12),
            ],
          ),
        ],
      ),
    );
  }
}

/// What it is, what it goes with, and where to get it.
class _PieceWords extends StatelessWidget {
  const _PieceWords({
    required this.piece,
    required this.ground,
    required this.onShop,
  });
  final StudioPiece piece;
  final Color ground;
  final VoidCallback onShop;

  @override
  Widget build(BuildContext context) {
    final hex = piece.hex;
    final colour = hex == null ? null : Color(0xFF000000 | hex);
    final goes = colour == null
        ? const <Color>[]
        : coloursToTry([colour], limit: 4);
    final brand = piece.brand;
    final id = brand == null ? null : brandIdOf(brand);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  piece.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.display(21, lineHeight: 26),
                ),
                if (goes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Goes with',
                        style: AppText.manrope(
                          14,
                          color: AppColors.cream.withValues(alpha: 0.86),
                        ),
                      ),
                      const SizedBox(width: 10),
                      for (final c in goes)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Semantics(
                            label: NamedColour.of(c).name,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: c,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.cream.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Tap(
                  onTap: onShop,
                  scale: 0.98,
                  semanticLabel: brand == null
                      ? 'Shop it'
                      : 'Shop it at $brand',
                  child: ExcludeSemantics(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 58),
                      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
                      decoration: BoxDecoration(
                        color: AppColors.cream.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(
                          18 * context.palette.roundness,
                        ),
                      ),
                      child: Row(
                        children: [
                          if (id != null && hasBrandLogo(id)) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: brandGround(id),
                                borderRadius: BorderRadius.circular(
                                  12 * context.palette.roundness,
                                ),
                              ),
                              child: BrandLogo(
                                id,
                                label: brand!,
                                box: const Size(78, 28),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ] else
                            const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              id != null && hasBrandLogo(id)
                                  ? 'Shop it'
                                  : 'Shop it at ${brand ?? 'the store'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.manrope(
                                15,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (piece.price > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              formatPrice(piece.price),
                              style: AppText.mono(15),
                            ),
                          ],
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: AppColors.cream,
                          ),
                        ],
                      ),
                    ),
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
