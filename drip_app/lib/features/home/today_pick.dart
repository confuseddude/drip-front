import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/fit_stage.dart';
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

  /// Tall enough to be the hero, short enough that the next thing shows.
  static double heightFor(Size screen) =>
      (screen.height * 0.68).clamp(440.0, 720.0);

  /// How wide the fit is drawn: what it's decoded, and precached, for.
  static double pictureWidth(Size screen) =>
      math.min(screen.width - 24, (heightFor(screen) - 130) * 1080 / 1800);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final screen = MediaQuery.sizeOf(context);
    final tone = StageTone.of(p, tint: fit.tint);
    final photo = !fit.isCollage;
    final n = fit.pieces.length;
    final ink = photo ? const Color(0xFFE8DFC8) : tone.ink;
    return Tap(
      onTap: onOpen,
      semanticLabel: "Today's pick: ${fit.title}. Open it",
      scale: 0.99,
      child: Container(
        height: heightFor(screen),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30 * p.roundness),
        ),
        child: StageGround(
          tone: tone,
          child: Stack(
            children: [
              if (photo)
                Positioned.fill(
                  child: FitPicture(fit, logicalWidth: screen.width - 24),
                )
              else
                Positioned(
                  top: 14,
                  left: 12,
                  right: 12,
                  bottom: 126,
                  child: FitPicture(fit, logicalWidth: pictureWidth(screen)),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        (photo ? p.ground : tone.ground).withValues(
                          alpha: 0.96,
                        ),
                        (photo ? p.ground : tone.ground).withValues(alpha: 0),
                      ],
                      stops: const [0.55, 1],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 44, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          fit.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.display(
                            25,
                            color: ink,
                            lineHeight: 29,
                          ),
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
                              child: AppButton(
                                label: 'Try it on',
                                caps: false,
                                onPressed: () => startTryOn(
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
                                child: Icon(
                                  Icons.ios_share_rounded,
                                  size: 21,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: 18,
                child: Text(
                  "Today's pick",
                  style: AppText.manrope(
                    15,
                    weight: FontWeight.w800,
                    color: ink,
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
