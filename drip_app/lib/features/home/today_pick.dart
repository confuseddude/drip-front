import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/line_icon.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../share/share_sheet.dart';
import '../tryon/start_tryon.dart';

/// Today's pick, the first thing on Home: one fit standing in the theme's own
/// room, big. Tapping it opens the Scroll there, and the rest of the day's
/// fits follow with a swipe.
class TodayPick extends ConsumerWidget {
  const TodayPick({super.key, required this.fit, required this.onOpen});
  final Outfit fit;
  final VoidCallback onOpen;

  /// The picture: as tall as leaves the name and the button in view above
  /// the navigation.
  static double pictureHeight(MediaQueryData mq) =>
      (mq.size.height - mq.viewPadding.top - 462).clamp(230.0, 560.0);

  /// How wide the fit is drawn: what it's decoded, and precached, for.
  static double pictureWidth(MediaQueryData mq) =>
      math.min(mq.size.width - 24, pictureHeight(mq) * 1080 / 1800);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mq = MediaQuery.of(context);
    final tone = StageTone.of(p, tint: fit.tint);
    final photo = !fit.isCollage;
    final n = fit.pieces.length;
    // Over a photo the words sit on the theme's dark, whatever the stage.
    final ink = photo ? AppColors.cream : tone.ink;
    final foot = photo ? p.ground : tone.ground;
    return Tap(
      onTap: onOpen,
      semanticLabel: "Today's pick: ${fit.title}. Open it",
      scale: 0.99,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30 * p.roundness),
        child: StageGround(
          tone: tone,
          child: Stack(
            children: [
              if (photo) ...[
                Positioned.fill(
                  child: FitPicture(fit, logicalWidth: mq.size.width - 24),
                ),
                StageShade(colour: foot),
              ],
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "Today's pick",
                        style: AppText.manrope(
                          15,
                          weight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: pictureHeight(mq),
                        width: double.infinity,
                        child: photo
                            ? null
                            : FitPicture(fit, logicalWidth: pictureWidth(mq)),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        fit.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(25, color: ink, lineHeight: 29),
                      ),
                      if (n > 0) ...[
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            text: n == 1 ? '1 piece' : '$n pieces',
                            children: [
                              if (fit.price > 0) ...[
                                const TextSpan(text: ', '),
                                TextSpan(
                                  text: formatPrice(fit.price),
                                  style: AppText.mono(
                                    14,
                                    color: ink,
                                    weight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          style: AppText.manrope(
                            14,
                            color: ink.withValues(alpha: 0.82),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: StageButton(
                              'Try it on',
                              tone: tone,
                              ink: ink,
                              accent: true,
                              onTap: () => startTryOn(
                                context,
                                ref,
                                TryOnRequest.fit(
                                  fit.id,
                                  title: fit.title,
                                  image: fit.thumb,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Tap(
                            onTap: () => showShareFit(context, fit),
                            semanticLabel: 'Share this fit',
                            scale: 0.92,
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  16 * p.roundness,
                                ),
                              ),
                              child: Center(
                                child: DripIcon(
                                  LineIcon.share,
                                  size: 23,
                                  color: ink,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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
