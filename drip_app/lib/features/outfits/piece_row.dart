import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../home/piece_shelf.dart';
import '../tryon/start_tryon.dart';
import 'shop_sheet.dart';

/// One piece of a fit: what it is, whose, how much, and what can be done with
/// it. Tapping it opens the shop.
class PieceRow extends ConsumerWidget {
  const PieceRow(this.piece, {super.key, this.tryOn = false});
  final OutfitPiece piece;

  /// Offer to try just this piece on.
  final bool tryOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = piece.id;
    final shop = piece.buyUrl?.isNotEmpty ?? false;
    final wished =
        id != null &&
        ref.watch(wishedPiecesProvider.select((w) => w.containsKey(id)));
    final name = piece.name.isEmpty
        ? '${piece.slot[0]}${piece.slot.substring(1).toLowerCase()}'
        : piece.name;
    final store = piece.brand;
    void open() => openProductPage(context, piece);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Tap(
              onTap: open,
              scale: 0.985,
              child: Container(
                width: 72,
                height: 84,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.elevated,
                  borderRadius: BorderRadius.circular(
                    16 * context.palette.roundness,
                  ),
                ),
                child: piece.image == null || piece.image!.isEmpty
                    ? const Icon(
                        Icons.checkroom_rounded,
                        color: AppColors.muted,
                      )
                    : DripImage(
                        piece.imageSmall ?? piece.image!,
                        fit: BoxFit.contain,
                        logicalWidth: 72,
                        backdrop: false,
                        instead: const SizedBox.shrink(),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tap(
                  onTap: open,
                  semanticLabel: shop
                      ? '$name. Open it at ${store.isEmpty ? 'the shop' : store}'
                      : '$name. No shop link yet',
                  scale: 0.985,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.manrope(
                              15,
                              weight: FontWeight.w700,
                              lineHeight: 20,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text.rich(
                            TextSpan(
                              text: [
                                if (store.isNotEmpty) store,
                                if (!shop) 'no shop link yet',
                                if (piece.owned) 'you own one like it',
                              ].join(', '),
                              children: [
                                if (piece.price > 0)
                                  TextSpan(
                                    text: '  ${formatPrice(piece.price)}',
                                    style: AppText.mono(13),
                                  ),
                              ],
                            ),
                            style: AppText.manrope(
                              13,
                              color: AppColors.muted,
                              lineHeight: 19,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Wrap(
                  spacing: 20,
                  children: [
                    if (shop)
                      TextAction(
                        'Shop it',
                        padding: EdgeInsets.zero,
                        color: tryOn ? AppColors.cream : null,
                        onTap: open,
                      ),
                    if (tryOn && id != null)
                      TextAction(
                        'Try it on',
                        padding: EdgeInsets.zero,
                        onTap: () => startTryOn(
                          context,
                          ref,
                          TryOnRequest.pieces(
                            [id],
                            title: name,
                            image: piece.image,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (id != null)
            Tap(
              onTap: () => toggleWish(context, ref, id),
              scale: 0.86,
              semanticLabel: wished
                  ? 'Take $name off your wishlist'
                  : 'Add $name to your wishlist',
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  wished
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 22,
                  color: wished ? AppColors.red : AppColors.cream,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
