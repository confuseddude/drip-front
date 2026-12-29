import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/line_icon.dart';
import '../../core/widgets/tap.dart';

/// What the full-screen feeds (fits, and pieces of one kind) share.

/// A dark, see-through pill that reads on any picture without blurring what's
/// under it: a live blur would be redrawn on every frame of every swipe.
class ReelPill extends StatelessWidget {
  const ReelPill({super.key, required this.child, this.width, this.padding});
  final Widget child;
  final double? width;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 48,
    padding: padding,
    decoration: BoxDecoration(
      color: AppColors.base.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(24 * context.palette.roundness),
    ),
    // As wide as its words, not as the row.
    child: Center(widthFactor: width == null ? 1 : null, child: child),
  );
}

/// Back, at the top left of a feed.
class ReelBack extends StatelessWidget {
  const ReelBack({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    scale: 0.92,
    semanticLabel: 'Back',
    child: const ReelPill(
      width: 48,
      child: Icon(
        Icons.arrow_back_ios_new_rounded,
        size: 17,
        color: AppColors.cream,
      ),
    ),
  );
}

/// One thing to do with what's on screen. Every button on the rail is this:
/// the same box, the same icon size, the same colour until it's switched on.
class RailButton extends StatelessWidget {
  const RailButton({
    super.key,
    required this.icon,
    required this.semantic,
    required this.onTap,
    this.color = AppColors.cream,
    this.waiting = false,
  });

  static const width = 52.0;
  static const height = 52.0;
  static const iconSize = 27.0;

  final LineIcon icon;
  final Color color;
  final String semantic;
  final VoidCallback onTap;

  /// Being made: a thin ring round the icon.
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      scale: 0.86,
      semanticLabel: semantic,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (waiting)
              SizedBox(
                width: 45,
                height: 45,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.cream,
                  // Held still when motion is reduced.
                  value: Motion.reduced(context) ? 0.35 : null,
                ),
              ),
            AnimatedSwitcher(
              duration: Motion.dur(context, Motion.quick),
              switchInCurve: Curves.easeOutBack,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: DripIcon(
                icon,
                key: ValueKey((icon, color)),
                size: waiting ? 22 : iconSize,
                color: color,
                outlined: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps words legible over a picture, in the page's own dark.
class ReelShade extends StatelessWidget {
  const ReelShade({
    super.key,
    required this.height,
    required this.colour,
    this.down = false,
  });
  final double height;
  final Color colour;

  /// From the top edge downwards.
  final bool down;

  @override
  Widget build(BuildContext context) => Positioned(
    top: down ? 0 : null,
    bottom: down ? null : 0,
    left: 0,
    right: 0,
    height: height,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: down ? Alignment.topCenter : Alignment.bottomCenter,
            end: down ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [
              colour.withValues(alpha: down ? 0.7 : 0.97),
              colour.withValues(alpha: 0),
            ],
            stops: [down ? 0 : 0.42, 1],
          ),
        ),
      ),
    ),
  );
}

/// Depth on the way out: the page you swipe away sinks back a little and
/// dims, so the next one reads as coming over it.
class ReelDepth extends StatelessWidget {
  const ReelDepth({
    super.key,
    required this.controller,
    required this.index,
    required this.child,
  });
  final PageController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Its own layer: the page underneath isn't repainted as this one moves.
    final page = RepaintBoundary(child: child);
    if (Motion.reduced(context)) return page;
    return AnimatedBuilder(
      animation: controller,
      child: page,
      builder: (context, child) {
        final at = controller.hasClients && controller.position.haveDimensions
            ? controller.page ?? index.toDouble()
            : index.toDouble();
        final out = (at - index).clamp(0.0, 1.0);
        // The same widgets every frame (only their values change), so the
        // page keeps its state while it moves.
        return Transform.scale(
          scale: 1 - 0.06 * out,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28 * out),
            clipBehavior: out > 0 ? Clip.antiAlias : Clip.none,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child!,
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45 * out),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
