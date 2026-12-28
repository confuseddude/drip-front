import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/shop_link.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/overlays.dart';
import '../../data/models/outfit.dart';
import '../bag/bag_controller.dart';
import 'piece_row.dart';

/// Opens a piece's product page at its shop: in that shop's app when the phone has it, else over
/// Drip, so the feed stays one swipe away (see [openShopLink]).
Future<void> openProductPage(BuildContext context, OutfitPiece piece) =>
    openStoreLink(context, piece.buyUrl, store: piece.brand);

/// Opens any product link the same way ([openProductPage] for a fit's piece; discovered products
/// use it directly).
Future<void> openStoreLink(
  BuildContext context,
  String? url, {
  String store = '',
}) async {
  if (url == null || Uri.tryParse(url)?.hasScheme != true) {
    showDripToast(context, 'No shop link for this one yet.');
    return;
  }
  var opened = false;
  try {
    opened = await openShopLink(url, merchant: store.isEmpty ? null : store);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    showDripToast(
      context,
      "Couldn't open ${store.isEmpty ? 'the shop' : store}. Try again.",
    );
  }
}

/// "Shop this fit", right over the feed: every piece with its store and price. Tapping a piece
/// opens it on the store; [onFullBreakdown] goes to the Fit Analysis screen.
Future<void> showShopSheet(
  BuildContext context,
  Outfit outfit, {
  VoidCallback? onFullBreakdown,
}) {
  return showDripSheet<void>(
    context,
    scrollable: true,
    builder: (_) =>
        _ShopSheet(outfit: outfit, onFullBreakdown: onFullBreakdown),
  );
}

class _ShopSheet extends ConsumerWidget {
  const _ShopSheet({required this.outfit, this.onFullBreakdown});
  final Outfit outfit;
  final VoidCallback? onFullBreakdown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pieces = outfit.pieces;
    final total = pieces.fold<int>(0, (s, p) => s + p.price);
    final n = pieces.length;
    final count = n == 1 ? '1 piece' : '$n pieces';
    return SheetContent(
      title: 'Shop this fit',
      subtitle: total > 0 ? '$count, ${formatPrice(total)} all in' : count,
      children: [
        for (final p in pieces) PieceRow(p),
        const SizedBox(height: 14),
        AppButton(
          label: 'Add all to your shop list',
          caps: false,
          style: AppButtonStyle.outline,
          onPressed: () {
            final added = ref
                .read(bagProvider.notifier)
                .addAll(pieces.map(BagLine.piece));
            showDripToast(
              context,
              added == 0
                  ? "They're all on your shop list already."
                  : added == 1
                  ? 'Added 1 piece to your shop list.'
                  : 'Added $added pieces to your shop list.',
            );
          },
        ),
        if (onFullBreakdown != null)
          Center(
            child: TextAction(
              'The full breakdown',
              onTap: () {
                Navigator.of(context).pop();
                onFullBreakdown!();
              },
            ),
          ),
      ],
    );
  }
}
