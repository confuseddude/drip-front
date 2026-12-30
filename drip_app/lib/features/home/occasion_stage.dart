import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/auto_pager.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import 'occasions.dart';

/// Shop by occasion: one at a time, each filling the page, turning by
/// themselves. Tap one for its fits.
class OccasionStage extends StatefulWidget {
  const OccasionStage({
    super.key,
    required this.occasions,
    required this.height,
    required this.onOpen,
    required this.onAll,
  });

  /// Theirs first.
  final List<Occasion> occasions;
  final double height;
  final ValueChanged<Occasion> onOpen;

  /// See them all at once.
  final VoidCallback onAll;

  @override
  State<OccasionStage> createState() => _OccasionStageState();
}

class _OccasionStageState extends State<OccasionStage> {
  @override
  Widget build(BuildContext context) {
    final all = widget.occasions;
    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AutoPager(
            count: all.length,
            itemBuilder: (_, i) =>
                _Page(occasion: all[i], onTap: () => widget.onOpen(all[i])),
          ),
          Positioned(
            left: 20,
            right: 12,
            top: 12,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(
                children: [
                  Expanded(
                    child: IgnorePointer(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Shop by occasion',
                          style: AppText.display(22),
                        ),
                      ),
                    ),
                  ),
                  TextAction(
                    'See all',
                    color: AppColors.cream,
                    onTap: widget.onAll,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.occasion, required this.onTap});
  final Occasion occasion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: 'Fits for ${occasion.label}',
      scale: 1,
      child: ExcludeSemantics(
        child: ColoredBox(
          color: occasion.tint,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (occasion.image != null)
                DripImage(
                  occasion.image!,
                  logicalWidth: MediaQuery.sizeOf(context).width,
                  alignment: const Alignment(0, -0.15),
                  backdrop: false,
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xB30B0C12),
                      Color(0x000B0C12),
                      Color(0x000B0C12),
                      Color(0xE00B0C12),
                    ],
                    stops: [0, 0.2, 0.52, 1],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: MediaQuery.paddingOf(context).bottom + 20,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              occasion.label,
                              style: AppText.display(42, lineHeight: 44),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              occasion.line,
                              style: AppText.manrope(16, lineHeight: 22),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const StageGo(color: AppColors.cream),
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

/// "This opens": an arrow in a thin ring, at the foot of a full page on Home.
class StageGo extends StatelessWidget {
  const StageGo({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 1.6),
    ),
    child: Icon(Icons.arrow_forward_rounded, size: 23, color: color),
  );
}
