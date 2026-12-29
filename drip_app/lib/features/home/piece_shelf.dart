import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../outfits/shop_sheet.dart';
import '../session/session_controller.dart';
import '../tryon/start_tryon.dart';
import '../tryon/tryon_queue.dart';

/// A kind of piece Home has a shelf for. Each is cut to the shape of what's
/// on it: trousers stand tall, shoes lie wide.
enum PieceKind {
  tops('top', 'Tops', 164, 176),
  bottoms('bottom', 'Bottoms', 148, 216),
  shoes('shoes', 'Shoes', 188, 138),
  layers('outer', 'Layers', 176, 190),
  extras('accessory', 'Extras', 148, 140);

  const PieceKind(this.slot, this.label, this.width, this.height);
  final String slot;
  final String label;
  final double width;

  /// Of the picture; the words go under it.
  final double height;
}

/// One shelf's pieces, a page at a time.
class ShelfController extends AsyncNotifier<List<StudioPiece>> {
  ShelfController(this.kind);
  final PieceKind kind;
  String? _next;
  String? _gender;
  bool _loading = false;

  @override
  Future<List<StudioPiece>> build() async {
    // Scrolled past and back: it's still there.
    ref.keepAlive();
    _gender = ref.watch(onboardingProvider.select((s) => s.shopsFor));
    final page = await ref
        .watch(feedRepositoryProvider)
        .pieces(kind.slot, gender: _gender);
    _next = page.nextCursor;
    return _usable(page.items);
  }

  static List<StudioPiece> _usable(List<StudioPiece> all) => [
    for (final p in all)
      if (p.image.isNotEmpty) p,
  ];

  Future<void> loadMore() async {
    final now = state.value;
    final cursor = _next;
    if (now == null || cursor == null || _loading) return;
    _loading = true;
    try {
      final page = await ref
          .read(feedRepositoryProvider)
          .pieces(kind.slot, cursor: cursor, gender: _gender);
      if (!ref.mounted) return;
      _next = page.nextCursor;
      final seen = {for (final p in now) p.id};
      state = AsyncData([
        ...now,
        for (final p in _usable(page.items))
          if (!seen.contains(p.id)) p,
      ]);
    } on ApiException {
      // Asked again at the next scroll to the end.
    } finally {
      _loading = false;
    }
  }
}

final shelfProvider =
    AsyncNotifierProvider.family<ShelfController, List<StudioPiece>, PieceKind>(
      ShelfController.new,
    );

/// Garments the user wants, by garment id → wishlist id, kept up with taps
/// before the server answers.
class WishedPieces extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    final items = ref.watch(wishlistProvider).value ?? const <WishlistItem>[];
    return {
      for (final i in items)
        if (i.garmentId != null) i.garmentId!: i.id,
    };
  }

  /// Returns whether it's on the list now. Throws when the server says no.
  Future<bool> toggle(String garmentId) async {
    final repo = ref.read(wishlistRepositoryProvider);
    final was = state;
    final id = was[garmentId];
    if (id != null) {
      state = {...was}..remove(garmentId);
      try {
        if (id.isNotEmpty) await repo.remove(id);
      } catch (_) {
        if (ref.mounted) state = was;
        rethrow;
      }
    } else {
      state = {...was, garmentId: ''};
      try {
        final item = await repo.addGarment(garmentId);
        if (ref.mounted) state = {...state, garmentId: item.id};
      } catch (_) {
        if (ref.mounted) state = was;
        rethrow;
      }
    }
    if (ref.mounted) ref.invalidate(wishlistProvider);
    return id == null;
  }
}

final wishedPiecesProvider =
    NotifierProvider<WishedPieces, Map<String, String>>(WishedPieces.new);

/// Adds or removes a piece and says so.
Future<void> toggleWish(
  BuildContext context,
  WidgetRef ref,
  String garmentId,
) async {
  Haptics.commit();
  try {
    final on = await ref.read(wishedPiecesProvider.notifier).toggle(garmentId);
    if (context.mounted) {
      showDripToast(context, on ? 'On your wishlist.' : 'Off your wishlist.');
    }
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}

/// A row of pieces of one kind, each to try on, shop or want. Nothing at all
/// when the catalogue has none, or can't be reached (Home has already said
/// so at the top).
class PieceShelf extends ConsumerWidget {
  const PieceShelf(this.kind, {super.key});
  final PieceKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pieces = ref.watch(shelfProvider(kind));
    final list = pieces.value;
    if (pieces.hasError && list == null) return const SizedBox.shrink();
    if (list != null && list.isEmpty) return const SizedBox.shrink();
    // The words under the picture grow with the user's text size.
    final words = MediaQuery.textScalerOf(context).scale(60) + 58;
    return Padding(
      padding: const EdgeInsets.only(top: 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Semantics(
              header: true,
              child: Text(kind.label, style: AppText.display(22)),
            ),
          ),
          SizedBox(
            height: kind.height + words,
            child: list == null
                ? _ShelfSkeleton(kind: kind)
                : NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.extentAfter < 500) {
                        ref.read(shelfProvider(kind).notifier).loadMore();
                      }
                      return true;
                    },
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => _PieceCard(
                        key: ValueKey(list[i].id),
                        piece: list[i],
                        kind: kind,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PieceCard extends ConsumerWidget {
  const _PieceCard({super.key, required this.piece, required this.kind});
  final StudioPiece piece;
  final PieceKind kind;

  void _tryOn(BuildContext context, WidgetRef ref) => startTryOn(
    context,
    ref,
    TryOnRequest.pieces([piece.id], title: piece.name, image: piece.image),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final tone = StageTone.of(p);
    final wished = ref.watch(
      wishedPiecesProvider.select((w) => w.containsKey(piece.id)),
    );
    return SizedBox(
      width: kind.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: kind.height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Tap(
                    onTap: () => openStoreLink(
                      context,
                      piece.buyUrl,
                      store: piece.brand ?? '',
                    ),
                    semanticLabel: '${piece.name}. Open it in the shop',
                    scale: 0.985,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18 * p.roundness),
                      child: StageGround(
                        tone: tone,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: SizedBox.expand(
                            child: DripImage(
                              piece.image,
                              fit: BoxFit.contain,
                              logicalWidth: kind.width,
                              backdrop: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: Tap(
                    onTap: () => toggleWish(context, ref, piece.id),
                    scale: 0.86,
                    semanticLabel: wished
                        ? 'Take ${piece.name} off your wishlist'
                        : 'Add ${piece.name} to your wishlist',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        wished
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 21,
                        color: wished ? AppColors.red : tone.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            piece.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.manrope(14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 1),
          Row(
            children: [
              if (piece.price > 0) ...[
                Text(formatPrice(piece.price), style: AppText.mono(12.5)),
                const SizedBox(width: 7),
              ],
              if (piece.brand != null)
                Flexible(
                  child: Text(
                    piece.brand!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(12.5, color: AppColors.muted),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextAction(
                  'Try on',
                  padding: EdgeInsets.zero,
                  // Quiet: the screen's one loud button is on today's pick.
                  color: AppColors.cream,
                  onTap: () => _tryOn(context, ref),
                ).alignedStart,
              ),
              if (piece.buyUrl != null && piece.buyUrl!.isNotEmpty)
                Tap(
                  onTap: () => openStoreLink(
                    context,
                    piece.buyUrl,
                    store: piece.brand ?? '',
                  ),
                  semanticLabel: 'Shop ${piece.name}',
                  scale: 0.9,
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.shopping_bag_outlined,
                      size: 20,
                      color: AppColors.cream,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

extension on Widget {
  Widget get alignedStart =>
      Align(alignment: Alignment.centerLeft, widthFactor: 1, child: this);
}

class _ShelfSkeleton extends StatelessWidget {
  const _ShelfSkeleton({required this.kind});
  final PieceKind kind;

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => SizedBox(
          width: kind.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: kind.width, height: kind.height, radius: 18),
              const SizedBox(height: 12),
              const Skeleton(width: 110, height: 12, radius: 6),
              const SizedBox(height: 8),
              const Skeleton(width: 70, height: 12, radius: 6),
            ],
          ),
        ),
      ),
    );
  }
}
