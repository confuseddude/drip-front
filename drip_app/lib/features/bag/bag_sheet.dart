import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../outfits/shop_sheet.dart';
import 'bag_controller.dart';

/// Opens the shop list.
Future<void> showBagSheet(BuildContext context) {
  return showDripSheet<void>(
    context,
    scrollable: true,
    builder: (_) => const _BagSheet(),
  );
}

class _BagSheet extends ConsumerWidget {
  const _BagSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bag = ref.watch(bagProvider);
    final total = bag.fold<int>(0, (s, l) => s + l.price);

    return SheetContent(
      title: 'Shop list',
      subtitle: bag.isEmpty
          ? 'Nothing on it yet. Open a fit and add its pieces, and they wait '
                'here until payday.'
          : 'Tap a piece to buy it from its own shop.',
      children: [
        for (final line in bag) _Line(line),
        if (bag.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'All of it',
                  style: AppText.manrope(15, color: AppColors.muted),
                ),
              ),
              Text(
                formatPrice(total),
                style: AppText.mono(18, weight: FontWeight.w500),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextAction(
              'Clear the list',
              padding: EdgeInsets.zero,
              color: AppColors.muted,
              onTap: () => ref.read(bagProvider.notifier).clear(),
            ),
          ),
        ],
      ],
    );
  }
}

class _Line extends ConsumerWidget {
  const _Line(this.line);
  final BagLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: Tap(
            onTap: () => openStoreLink(context, line.url, store: line.store),
            semanticLabel: 'Open ${line.name} at its shop',
            scale: 0.985,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 64,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.elevated,
                        borderRadius: BorderRadius.circular(
                          14 * context.palette.roundness,
                        ),
                      ),
                      child: line.image == null || line.image!.isEmpty
                          ? const Icon(
                              Icons.checkroom_rounded,
                              color: AppColors.muted,
                            )
                          : DripImage(
                              line.image!,
                              fit: BoxFit.contain,
                              logicalWidth: 56,
                              backdrop: false,
                              instead: const SizedBox.shrink(),
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            line.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.manrope(15, weight: FontWeight.w700),
                          ),
                          Text.rich(
                            TextSpan(
                              text: line.subtitle,
                              children: [
                                if (line.price > 0)
                                  TextSpan(
                                    text: '  ${formatPrice(line.price)}',
                                    style: AppText.mono(13),
                                  ),
                              ],
                            ),
                            style: AppText.manrope(13, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Tap(
          onTap: () => ref.read(bagProvider.notifier).remove(line.name),
          semanticLabel: 'Remove ${line.name}',
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
          ),
        ),
      ],
    );
  }
}
