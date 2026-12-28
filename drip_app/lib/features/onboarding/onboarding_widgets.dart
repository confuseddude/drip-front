import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import 'onboarding_data.dart';

/// Fades and slides its child in after [delay] (the flow's "rise" entrance).
/// Under reduced motion it just appears.
class Enter extends StatefulWidget {
  const Enter({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.dy = 16,
    this.dx = 0,
    this.duration = const Duration(milliseconds: 600),
  });

  final Widget child;
  final Duration delay;
  final double dy;
  final double dx;
  final Duration duration;

  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _c, curve: Motion.out);
    return AnimatedBuilder(
      animation: curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: curve.value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(
            widget.dx * (1 - curve.value),
            widget.dy * (1 - curve.value),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A [Tap] whose [semanticLabel] already says everything (name and picked
/// state), so the visuals inside aren't read out again: without this a tile
/// reads "Minimal, ✓ ACTIVE, Minimal", even when it isn't picked.
class LabelledTap extends StatelessWidget {
  const LabelledTap({
    super.key,
    required this.onTap,
    required this.semanticLabel,
    required this.child,
    this.scale = 0.97,
    this.selects = false,
  });

  final VoidCallback? onTap;
  final String semanticLabel;
  final Widget child;
  final double scale;

  /// A pick (era, colour, piece, label, fit): confirmed with a selection
  /// tick, so a choice registers by feel as well as by sight.
  final bool selects;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap == null
        ? null
        : () {
            if (selects) Haptics.tick();
            onTap!();
          },
    scale: scale,
    semanticLabel: semanticLabel,
    child: ExcludeSemantics(child: child),
  );
}

/// The one big button of a screen. It says what happens next in plain words,
/// and grows with the user's text size.
class BigButton extends StatelessWidget {
  const BigButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.loading = false,
    this.quiet = false,
    this.leading,
    this.fill,
    this.ink,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// Outlined: the second choice on a screen.
  final bool quiet;
  final Widget? leading;

  /// Overrides the accent (the Google button is cream).
  final Color? fill;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final off = onPressed == null;
    final fg = quiet
        ? AppColors.cream
        : off
        ? AppColors.muted
        : ink ?? p.onAccent;
    return Tap(
      onTap: loading ? null : onPressed,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Motion.dur(context, Motion.quick),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: quiet
                ? AppColors.transparent
                : off
                ? AppColors.elevated
                : fill ?? p.accent,
            borderRadius: BorderRadius.circular(
              (16 * p.roundness).clamp(6, 28),
            ),
            border: quiet
                ? Border.all(color: AppColors.cream.withValues(alpha: 0.28))
                : null,
          ),
          child: loading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 12),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppText.manrope(
                          16,
                          weight: FontWeight.w800,
                          color: fg,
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

/// A plain text action with a full-size touch target ("Skip").
class TextAction extends StatelessWidget {
  const TextAction(
    this.label, {
    super.key,
    required this.onTap,
    this.color = AppColors.muted,
  });
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    semanticLabel: label,
    child: ExcludeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.manrope(
                14,
                weight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The accent disc with a check that lands on a picked tile.
class PickedMark extends StatelessWidget {
  const PickedMark({super.key, required this.on, this.size = 26});
  final bool on;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedScale(
      scale: on ? 1 : 0,
      duration: Motion.dur(context, Motion.quick),
      curve: Curves.easeOutBack,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
        child: Icon(Icons.check_rounded, size: size * 0.68, color: p.onAccent),
      ),
    );
  }
}

/// A tile's outline when picked: heavy, in the accent, and drawn inside so
/// nothing moves.
class _PickedFrame extends StatelessWidget {
  const _PickedFrame({required this.on, required this.radius});
  final bool on;
  final double radius;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Motion.dur(context, Motion.quick),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: on ? context.palette.accent : AppColors.transparent,
        width: 3.5,
      ),
    ),
  );
}

/// Labels on tiles grow a little with the user's text size, not so much that
/// they swallow the picture; the semantics label carries the full name.
class _TileText extends StatelessWidget {
  const _TileText({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: child,
  );
}

/// A photo to tap, with its name on it.
class PhotoPick extends StatelessWidget {
  const PhotoPick({
    super.key,
    required this.image,
    required this.label,
    required this.on,
    required this.onTap,
    this.labelSize = 14,
    this.width = 180,
    this.alignment = Alignment.topCenter,
    this.tint,
  });

  final String image;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double labelSize;

  /// About how wide it's drawn, so the photo is decoded at that size.
  final double width;
  final Alignment alignment;

  /// Behind the photo while it loads.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final radius = (14 * context.palette.roundness).clamp(4.0, 24.0);
    return LabelledTap(
      onTap: onTap,
      selects: true,
      semanticLabel: '$label${on ? ', picked' : ''}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tint ?? AppColors.elevated),
            DripImage(image, logicalWidth: width, alignment: alignment),
            // Only under the name, so the photo stays a photo.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(0, 0.35),
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000E1018), Color(0xD90E1018)],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 9,
              child: _TileText(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(
                    labelSize,
                    weight: FontWeight.w800,
                    lineHeight: labelSize * 1.15,
                  ),
                ),
              ),
            ),
            _PickedFrame(on: on, radius: radius),
            Positioned(top: 8, right: 8, child: PickedMark(on: on)),
          ],
        ),
      ),
    );
  }
}

/// A label or store as a flat poster tile: its colour, its name set in one of
/// Drip's faces (or its logo, where there's a free one).
class BrandPick extends StatelessWidget {
  const BrandPick({
    super.key,
    required this.name,
    required this.on,
    required this.onTap,
    this.logo,
    this.note,
  });

  final String name;
  final bool on;
  final VoidCallback onTap;

  /// A logo from the server.
  final String? logo;

  /// A few words under the name ("On this phone").
  final String? note;

  @override
  Widget build(BuildContext context) {
    final look = OnboardingData.lookFor(name);
    final ink = Color(look.ink);
    final radius = (14 * context.palette.roundness).clamp(4.0, 24.0);
    final Widget mark;
    if (logo != null) {
      mark = DripImage(
        logo!,
        fit: BoxFit.contain,
        backdrop: false,
        logicalWidth: 120,
      );
    } else if (look.logo != null) {
      mark = LayoutBuilder(
        builder: (context, box) {
          // Same optical size for every logo, wide or square.
          const area = 1300.0;
          final w = math.sqrt(area * look.ratio);
          final h = math.sqrt(area / look.ratio);
          final fit = math.min(
            1.0,
            math.min(box.maxWidth / w, box.maxHeight / h),
          );
          return Center(
            child: SvgPicture.asset(
              look.logo!,
              width: w * fit,
              height: h * fit,
              colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
            ),
          );
        },
      );
    } else {
      mark = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          look.mark ?? name,
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: _markStyle(look.face, ink),
        ),
      );
    }
    return LabelledTap(
      onTap: onTap,
      selects: true,
      semanticLabel: [
        name,
        ?note,
        if (on) 'picked',
      ].join(', '),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Color(look.fill)),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, note == null ? 14 : 28),
              child: Center(child: mark),
            ),
            if (note != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 9,
                child: _TileText(
                  child: Text(
                    note!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(
                      11.5,
                      weight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
              ),
            // Dark tiles would melt into the ground without an edge.
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: AppColors.cream.withValues(alpha: 0.12),
                ),
              ),
            ),
            _PickedFrame(on: on, radius: radius),
            Positioned(top: 8, right: 8, child: PickedMark(on: on)),
          ],
        ),
      ),
    );
  }

  static TextStyle _markStyle(MarkFace face, Color ink) => switch (face) {
    MarkFace.poster => AppText.display(20, lineHeight: 21, color: ink),
    MarkFace.round => AppText.fredoka(27, lineHeight: 28, color: ink),
    MarkFace.light => AppText.manrope(
      25,
      weight: FontWeight.w300,
      lineHeight: 27,
      letterSpacing: 0.5,
      color: ink,
    ),
    MarkFace.heavy => AppText.manrope(
      22,
      weight: FontWeight.w800,
      lineHeight: 22,
      color: ink,
    ),
    MarkFace.spaced => AppText.manrope(
      18,
      weight: FontWeight.w800,
      lineHeight: 23,
      letterSpacing: 5,
      color: ink,
    ),
    MarkFace.tag => AppText.mono(
      16,
      weight: FontWeight.w500,
      letterSpacing: 3.5,
      color: ink,
    ),
  };
}

/// Tiles in as many columns as fit: [columns] on a phone, more on a tablet.
class TileGrid extends StatelessWidget {
  const TileGrid({
    super.key,
    required this.children,
    this.columns = 3,
    this.ratio = 0.72,
    this.gap = 8,
  });

  final List<Widget> children;
  final int columns;

  /// Width ÷ height of a tile.
  final double ratio;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final extra = ((box.maxWidth - 480) / 200).floor().clamp(0, 2);
      final n = columns + extra;
      final w = (box.maxWidth - gap * (n - 1)) / n;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final c in children)
            SizedBox(width: w - 0.01, height: w / ratio, child: c),
        ],
      );
    },
  );
}

/// A choice in a row of sizes, or a small set of words.
class ChoiceChipTile extends StatelessWidget {
  const ChoiceChipTile({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.semanticLabel,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LabelledTap(
      onTap: onTap,
      selects: true,
      scale: 0.94,
      semanticLabel: '${semanticLabel ?? label}${on ? ', picked' : ''}',
      child: AnimatedContainer(
        duration: Motion.dur(context, Motion.quick),
        constraints: const BoxConstraints(minWidth: 52, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? p.accent : AppColors.elevated,
          borderRadius: BorderRadius.circular((12 * p.roundness).clamp(4, 24)),
        ),
        child: Text(
          label,
          style: AppText.manrope(
            16,
            weight: FontWeight.w800,
            color: on ? p.onAccent : AppColors.cream,
          ),
        ),
      ),
    );
  }
}

/// Google's own mark, for the sign-in button.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/icons/google_g.svg', width: 20, height: 20);
}
