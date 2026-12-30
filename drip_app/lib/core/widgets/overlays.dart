import 'package:flutter/material.dart';

import '../motion.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import '../theme/contrast.dart';
import 'app_button.dart';
import 'bottom_nav.dart';
import 'glass.dart';
import 'tap.dart';

/// Bottom sheet in DRIP's glass material, with a drag-handle and
/// keyboard-aware padding. Slides in on the iOS drawer curve (fast start, soft
/// landing) and leaves quicker than it arrives.
Future<T?> showDripSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrollable = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: const Color(0x8C000000),
    showDragHandle: false,
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.content,
      reverseDuration: Motion.nav,
      curve: Motion.drawer,
      reverseCurve: Curves.easeIn,
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: Glass(
        thickness: GlassThickness.thick,
        shadow: false,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 6),
              Flexible(child: builder(ctx)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Title + body wrapper for sheet content.
class SheetContent extends StatelessWidget {
  const SheetContent({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: AppText.display(20)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: AppText.manrope(
                14,
                color: AppColors.muted,
                lineHeight: 20,
              ),
            ),
          ],
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// Confirmation dialog. Returns `true` when the user confirms.
Future<bool> showDripConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'CONFIRM',
  String cancelLabel = 'CANCEL',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0xB3000000),
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.display(16)),
            const SizedBox(height: 10),
            Text(
              message,
              style: AppText.manrope(
                13,
                color: AppColors.muted,
                lineHeight: 19,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: cancelLabel,
                    style: AppButtonStyle.outline,
                    height: 44,
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: confirmLabel,
                    style: destructive
                        ? AppButtonStyle.danger
                        : AppButtonStyle.primary,
                    height: 44,
                    onPressed: () => Navigator.of(ctx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}

/// For UI that stays visible in the beta but has no backend yet: says so
/// instead of pretending.
void showAfterBeta(BuildContext context, [String? feature]) {
  Haptics.tick();
  showDripToast(
    context,
    feature == null
        ? "This isn't ready yet. It's coming after the beta."
        : "$feature isn't ready yet. It's coming after the beta.",
  );
}

/// Brief floating message: a glass pill that clears the floating nav. With an
/// [action] it stays a little longer, so there's time to take it.
void showDripToast(
  BuildContext context,
  String message, {
  String? action,
  VoidCallback? onAction,
}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  final act = action != null && onAction != null;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        duration: Duration(milliseconds: act ? 5000 : 2400),
        // Flutter keeps a bar with an action up until it's closed.
        persist: false,
        padding: EdgeInsets.zero,
        margin: EdgeInsets.fromLTRB(20, 0, 20, NavMetrics.extent(context) + 4),
        content: Glass(
          radius: 18,
          thickness: GlassThickness.regular,
          padding: EdgeInsets.fromLTRB(
            18,
            act ? 2 : 13,
            act ? 6 : 18,
            act ? 2 : 13,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  message,
                  textAlign: act ? TextAlign.start : TextAlign.center,
                  style: AppText.manrope(
                    13.5,
                    weight: FontWeight.w600,
                    lineHeight: 19,
                  ),
                ),
              ),
              if (act) ...[
                const SizedBox(width: 6),
                TextAction(
                  action,
                  onTap: () {
                    m.hideCurrentSnackBar();
                    onAction();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
}

/// A word to tap, in the theme's accent: "See it", "Try again". The target is
/// 48 px high whatever the text is.
class TextAction extends StatelessWidget {
  const TextAction(
    this.label, {
    super.key,
    required this.onTap,
    this.color,
    this.size = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double size;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Padding(
          padding: padding,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ExcludeSemantics(
              child: Text(
                label,
                style: AppText.manrope(
                  size,
                  weight: FontWeight.w800,
                  color: color ?? accentInk(context.palette),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
