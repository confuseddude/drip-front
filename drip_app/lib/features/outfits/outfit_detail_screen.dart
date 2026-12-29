import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/contrast.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/line_icon.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../../routing/main_shell.dart';
import '../scroll/fit_reading.dart';
import '../scroll/fit_words.dart';
import '../share/share_sheet.dart';
import '../tryon/start_tryon.dart';
import 'fit_actions.dart';
import 'outfit_controller.dart';
import 'piece_row.dart';

/// Everything about one fit: the picture, why it works, and each piece to
/// shop, try on or want.
class OutfitDetailScreen extends ConsumerWidget {
  const OutfitDetailScreen({super.key, required this.outfitId});
  final String outfitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outfit = ref.watch(outfitProvider(outfitId));
    final fit = outfit.value;
    return ShellPage(
      child: Column(
        children: [
          DripTopBar(
            title: 'The breakdown',
            leading: const BackGlyph(),
            trailing: fit == null
                ? null
                : GlassIconButton(
                    semanticLabel: 'Share',
                    onTap: () => showShareFit(context, fit),
                    child: const DripIcon(
                      LineIcon.share,
                      size: 22,
                      color: AppColors.cream,
                    ),
                  ),
          ),
          Expanded(
            child: outfit.whenDrip(
              onRetry: () => ref.invalidate(outfitProvider(outfitId)),
              data: (outfit) => outfit == null
                  ? const EmptyState(
                      title: 'This fit is gone',
                      message: "Whoever posted it took it down, or we did.",
                    )
                  : _Content(outfit: outfit),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({required this.outfit});
  final Outfit outfit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final saved = ref.watch(
      fitMarksProvider.select((m) => m.isSaved(outfit.id)),
    );
    final tone = StageTone.of(p, tint: outfit.tint);
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * 0.5).clamp(300.0, 560.0);
    final words = FitWords(outfit);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28 * p.roundness),
                child: SizedBox(
                  height: height,
                  child: StageGround(
                    tone: tone,
                    child: Padding(
                      padding: EdgeInsets.all(outfit.isCollage ? 14 : 0),
                      child: FitPicture(
                        outfit,
                        logicalWidth: outfit.isCollage
                            ? height * 0.6
                            : screen.width,
                        semanticLabel: outfit.title,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outfit.title,
                      style: AppText.display(26, lineHeight: 31),
                    ),
                    if (words.hasWords) ...[
                      const SizedBox(height: 8),
                      Text.rich(
                        words.painted(
                          p.ground,
                          AppText.manrope(16, lineHeight: 24),
                        ),
                      ),
                    ],
                    if (FitReading.of(outfit) case final reading?)
                      FitWhy(outfit, reading, ground: p.ground),
                    if (outfit.palette.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      FitSwatches(outfit.palette, named: true),
                    ],
                    if (words.facts.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        words.facts,
                        style: AppText.manrope(14, color: AppColors.muted),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text('The pieces', style: AppText.display(19)),
                        ),
                        if (outfit.price > 0)
                          Text(
                            formatPrice(outfit.price),
                            style: AppText.mono(16),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final piece in outfit.pieces)
                      PieceRow(piece, tryOn: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Try it on',
                  caps: false,
                  onPressed: () => startTryOn(
                    context,
                    ref,
                    TryOnRequest.fit(
                      outfit.id,
                      title: outfit.title,
                      image: outfit.thumb,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Tap(
                onTap: () {
                  Haptics.commit();
                  toggleSaveWithToast(context, ref, outfit.id);
                },
                semanticLabel: saved ? 'Remove from saved' : 'Save this fit',
                scale: 0.92,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.elevated,
                    borderRadius: BorderRadius.circular(16 * p.roundness),
                  ),
                  child: Icon(
                    saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: saved ? accentInk(p) : AppColors.cream,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
