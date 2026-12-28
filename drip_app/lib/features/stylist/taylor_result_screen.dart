import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/mock/mock_content.dart';
import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../bag/bag_controller.dart';
import '../tryon/start_tryon.dart';
import 'stylist_controller.dart';

/// The fit Taylor picked, and why.
class TaylorResultScreen extends ConsumerWidget {
  const TaylorResultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = ref.watch(stylistProvider).blueprint.value;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 8.0);
    return Scaffold(
      backgroundColor: AppColors.base,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DripTopBar(title: "Taylor's pick", leading: BackGlyph()),
            Expanded(
              child: pick == null
                  ? EmptyState(
                      title: 'Nothing picked yet',
                      message: 'Tell Taylor the plan and the mood first.',
                      actionLabel: 'Ask Taylor',
                      onAction: () => context.go('/stylist'),
                    )
                  : _Pick(pick: pick),
            ),
            if (pick != null)
              Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, bottom + 8),
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: pick.fitId == null
                            ? 'Open the canvas'
                            : 'See the fit',
                        caps: false,
                        style: AppButtonStyle.outline,
                        onPressed: () => pick.fitId == null
                            ? context.push('/studio/builder')
                            : context.push('/outfit/${pick.fitId}'),
                      ),
                    ),
                    if (pick.fitId != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          label: 'Try it on',
                          caps: false,
                          onPressed: () => startTryOn(
                            context,
                            ref,
                            TryOnRequest.fit(
                              pick.fitId!,
                              title: pick.headline,
                              image: pick.banner,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pick extends ConsumerWidget {
  const _Pick({required this.pick});
  final Blueprint pick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final height = (MediaQuery.sizeOf(context).height * 0.46).clamp(
      280.0,
      520.0,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28 * p.roundness),
          child: SizedBox(
            height: height,
            child: StageGround(
              tone: StageTone.of(p),
              child: DripImage(
                pick.banner,
                fit: BoxFit.contain,
                logicalWidth: MediaQuery.sizeOf(context).width,
                backdrop: false,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pick.headline, style: AppText.display(26, lineHeight: 31)),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DripAvatar(MockContent.taylorAvatar, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      pick.reasoning,
                      style: AppText.manrope(16, lineHeight: 24),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Text('The pieces', style: AppText.display(19)),
              const SizedBox(height: 6),
              for (final piece in pick.pieces) _Piece(piece),
            ],
          ),
        ),
      ],
    );
  }
}

class _Piece extends ConsumerWidget {
  const _Piece(this.piece);
  final BlueprintPiece piece;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listed = ref.watch(
      bagProvider.select((b) => b.any((l) => l.name == piece.name)),
    );
    final bag = ref.read(bagProvider.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 74,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.elevated,
              borderRadius: BorderRadius.circular(
                16 * context.palette.roundness,
              ),
            ),
            child: DripImage(
              piece.image,
              fit: BoxFit.contain,
              logicalWidth: 64,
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
                  piece.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(15, weight: FontWeight.w700),
                ),
                if (piece.price > 0)
                  Text(
                    formatPrice(piece.price),
                    style: AppText.mono(13, color: AppColors.muted),
                  ),
              ],
            ),
          ),
          TextAction(
            listed ? 'On your list' : 'Add to list',
            color: listed ? AppColors.muted : null,
            onTap: () => listed
                ? bag.remove(piece.name)
                : bag.addAll([
                    BagLine(
                      name: piece.name,
                      subtitle: piece.category,
                      price: piece.price,
                      image: piece.image,
                    ),
                  ]),
          ),
        ],
      ),
    );
  }
}
