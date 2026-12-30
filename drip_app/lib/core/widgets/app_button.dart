import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'tap.dart';

enum AppButtonStyle {
  /// Accent-filled (primary call to action). One per screen.
  primary,

  /// Transparent with a hairline border.
  outline,

  /// Elevated dark fill (secondary actions).
  subtle,

  /// Dark surface with an accent-red border (destructive).
  danger,
}

/// The Drip button.
///
/// Labels are set in Manrope: DM Mono is for prices and data, and headlines
/// keep the poster face. [caps] false says it in sentence case, a size up.
/// Size follows [height] (36 small, 44 medium, 52 large) and the corner
/// follows the active skin's roundness.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = AppButtonStyle.primary,
    this.height = 52,
    this.loading = false,
    this.padding,
    this.expand = true,
    this.caps = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonStyle style;
  final double height;
  final bool loading;

  /// Defaults to a horizontal inset that scales with [height].
  final EdgeInsetsGeometry? padding;
  final bool expand;
  final bool caps;

  /// Shown before the label.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null && !loading;
    // A disabled primary goes quiet (dark fill, muted label) instead of
    // turning into a muddy half-transparent slab of accent.
    final (bg, fg, border) = switch (style) {
      _ when onPressed == null => (
        AppColors.elevated.withValues(alpha: 0.6),
        AppColors.muted,
        null,
      ),
      AppButtonStyle.primary => (p.accent, p.onAccent, null),
      AppButtonStyle.outline => (
        AppColors.transparent,
        AppColors.cream,
        AppColors.cream.withValues(alpha: 0.22),
      ),
      AppButtonStyle.subtle => (AppColors.elevated, AppColors.cream, null),
      AppButtonStyle.danger => (
        AppColors.surface,
        AppColors.red,
        AppColors.red.withValues(alpha: 0.6),
      ),
    };
    final small = height < 40;
    final text = AppText.manrope(
      caps ? (small ? 11 : 12.5) : (small ? 13 : 15),
      color: fg,
      weight: FontWeight.w800,
      letterSpacing: caps ? 0.6 : 0,
    );
    final radius = (height * 0.3 * p.roundness).clamp(8.0, height / 2);

    return Tap(
      onTap: enabled ? onPressed : null,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: Motion.quick,
        curve: Motion.out,
        // Grows with large text instead of clipping it.
        height: math.max(
          height,
          MediaQuery.textScalerOf(context).scale(text.fontSize!) * 1.4 + 14,
        ),
        width: expand ? double.infinity : null,
        padding:
            padding ??
            EdgeInsets.symmetric(
              horizontal: small ? 12 : (height < 48 ? 16 : 24),
            ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          border: border == null ? null : Border.all(color: border),
        ),
        child: AnimatedSwitcher(
          duration: Motion.quick,
          child: loading
              ? SizedBox(
                  key: const ValueKey('loading'),
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.6, color: fg),
                )
              : Row(
                  key: const ValueKey('label'),
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: small ? 16 : 19, color: fg),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        caps ? label.toUpperCase() : label,
                        style: text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
