import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';

/// The pieces the profile, wardrobe, Studio and photo studio screens are set
/// with: a real headline, plain-worded controls, pictures doing the talking.

/// Side margin of these screens.
const double kGutter = 20;

/// How wide a page of text and controls gets before it stops growing.
const double kReadable = 620;

/// The headline of a screen with its actions. [back] adds the way out.
class PageHead extends StatelessWidget {
  const PageHead(
    this.title, {
    super.key,
    this.back = false,
    this.onBack,
    this.actions = const [],
    this.size = 26,
  });
  final String title;
  final bool back;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(back ? 6 : kGutter, 6, 8, 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (back) BackAction(onTap: onBack),
            Expanded(
              child: Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: AppText.display(back ? size - 6 : size),
                  ),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// The way back: to the last screen, or [to] when there isn't one.
class BackAction extends StatelessWidget {
  const BackAction({super.key, this.onTap, this.to = '/home'});
  final VoidCallback? onTap;
  final String to;

  @override
  Widget build(BuildContext context) => IconAction(
    Icons.arrow_back_rounded,
    label: 'Back',
    onTap: onTap ?? () => context.canPop() ? context.pop() : context.go(to),
  );
}

/// A 48 px icon in a header or a toolbar. Dims when there's nothing to do.
class IconAction extends StatelessWidget {
  const IconAction(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.dot = false,
    this.color,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Something new behind it.
  final bool dot;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Tap(
        onTap: onTap,
        scale: 0.9,
        semanticLabel: label,
        child: SizedBox.square(
          dimension: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                size: 23,
                color: (color ?? AppColors.cream).withValues(
                  alpha: onTap == null ? 0.3 : 1,
                ),
              ),
              if (dot)
                Positioned(
                  right: 11,
                  top: 11,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: context.palette.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: context.palette.ground),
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

enum PillKind {
  /// The one thing to do here: the theme's accent.
  accent,

  /// Strong but not the point: cream.
  solid,

  /// Everything else: a quiet fill.
  quiet,
}

/// A button that says what it does in a sentence, not in capitals.
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    required this.onTap,
    this.kind = PillKind.quiet,
    this.icon,
    this.busy = false,
    this.expand = false,
    this.height = 48,
    this.semanticLabel,
  });
  final String label;
  final VoidCallback? onTap;
  final PillKind kind;
  final IconData? icon;
  final bool busy;
  final bool expand;
  final double height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (fill, ink) = switch (kind) {
      PillKind.accent => (p.accent, p.onAccent),
      PillKind.solid => (AppColors.cream, AppColors.base),
      PillKind.quiet => (AppColors.elevated, AppColors.cream),
    };
    final off = onTap == null && !busy;
    return Tap(
      onTap: busy ? null : onTap,
      semanticLabel: semanticLabel ?? label,
      scale: 0.97,
      child: AnimatedOpacity(
        duration: Motion.dur(context, Motion.quick),
        opacity: off ? 0.45 : 1,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(16 * p.roundness),
          ),
          child: Center(
            widthFactor: expand ? null : 1,
            heightFactor: 1,
            child: busy
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: ink,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 18, color: ink),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.manrope(
                            14.5,
                            weight: FontWeight.w800,
                            color: ink,
                            lineHeight: 19,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Words with a line under the one you're on.
class TextTabs extends StatelessWidget {
  const TextTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: kGutter),
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (final (i, l) in labels.indexed) ...[
            if (i > 0) const SizedBox(width: 24),
            Semantics(
              selected: i == index,
              child: Tap(
                onTap: () {
                  if (i == index) return;
                  Haptics.tick();
                  onChanged(i);
                },
                semanticLabel: l,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    child: AnimatedContainer(
                      duration: Motion.dur(context, Motion.quick),
                      padding: const EdgeInsets.fromLTRB(0, 6, 0, 5),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: 3,
                            color: i == index
                                ? context.palette.accent
                                : AppColors.transparent,
                          ),
                        ),
                      ),
                      child: Text(
                        l,
                        style: AppText.manrope(
                          16,
                          weight: FontWeight.w800,
                          color: i == index ? AppColors.cream : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A word to narrow a list by. The chosen one is filled.
class ChoicePill extends StatelessWidget {
  const ChoicePill(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
    this.dot,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Tap(
        onTap: () {
          Haptics.tick();
          onTap();
        },
        semanticLabel: label,
        scale: 0.95,
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            child: AnimatedContainer(
              duration: Motion.dur(context, Motion.quick),
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.cream : AppColors.elevated,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dot != null) ...[
                    Swatch(dot!, size: 14),
                    const SizedBox(width: 7),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    style: AppText.manrope(
                      13.5,
                      weight: FontWeight.w700,
                      color: selected ? AppColors.base : AppColors.cream,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of [ChoicePill]s that scrolls off both edges.
class PillRow extends StatelessWidget {
  const PillRow({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: kGutter),
  });
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          c,
        ],
      ],
    ),
  );
}

/// One colour, with an edge so dark ones still show on a dark page.
class Swatch extends StatelessWidget {
  const Swatch(this.color, {super.key, this.size = 22});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.cream.withValues(alpha: 0.28)),
    ),
  );
}

/// Nothing here yet: says what will be, and the way to start.
class Blank extends StatelessWidget {
  const Blank({
    super.key,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
    this.secondary,
    this.onSecondary,
    this.padding = const EdgeInsets.fromLTRB(kGutter, 28, kGutter, 24),
  });
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  final String? secondary;
  final VoidCallback? onSecondary;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.display(22, lineHeight: 27)),
            const SizedBox(height: 10),
            Text(
              body,
              style: AppText.manrope(
                15,
                color: AppColors.muted,
                lineHeight: 22,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  PillButton(action!, kind: PillKind.solid, onTap: onAction),
                  if (secondary != null)
                    PillButton(secondary!, onTap: onSecondary),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Something went wrong: what, and try again.
class Trouble extends StatelessWidget {
  const Trouble(this.message, {super.key, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Blank(
    title: "That didn't load",
    body: message,
    action: 'Try again',
    onAction: onRetry,
  );
}

/// The light ground Drip's collages are laid on.
const Color kCollageGround = Color(0xFFF4F4F2);

/// A fit's picture, whole, on its own ground, so a collage is never cropped
/// and never sits in a visible box.
class FitPicture extends StatelessWidget {
  const FitPicture({
    super.key,
    required this.image,
    this.tint,
    this.cover = false,
    this.radius = 18,
    this.label,
  });

  FitPicture.of(Outfit o, {super.key, this.radius = 18, this.label})
    : image = o.thumb,
      tint = o.tint == null ? null : Color(o.tint!),
      cover = !o.isCollage;

  final String image;
  final Color? tint;

  /// A photo fills the tile; a collage is shown whole.
  final bool cover;
  final double radius;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius * context.palette.roundness),
      child: ColoredBox(
        color: image.isEmpty
            ? AppColors.elevated
            : cover
            ? AppColors.elevated
            : tint ?? kCollageGround,
        child: image.isEmpty
            ? Center(
                child: Icon(
                  Icons.checkroom_rounded,
                  size: 26,
                  color: AppColors.muted,
                ),
              )
            : LayoutBuilder(
                builder: (context, box) => DripImage(
                  image,
                  fit: cover ? BoxFit.cover : BoxFit.contain,
                  backdrop: false,
                  logicalWidth: box.maxWidth.isFinite ? box.maxWidth : null,
                  semanticLabel: label,
                ),
              ),
      ),
    );
  }
}

/// How many columns of about [tile] px fit in [width], at least [min].
int columnsFor(double width, {double tile = 170, int min = 2}) {
  final n = (width / tile).floor();
  return n < min ? min : n;
}

/// One thing to do, as a row in a sheet.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.color,
  });
  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? AppColors.cream;
    return Tap(
      onTap: onTap,
      semanticLabel: detail == null ? label : '$label. $detail',
      scale: 0.99,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 38, child: Icon(icon, size: 22, color: ink)),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppText.manrope(
                        15.5,
                        weight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (detail != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          detail!,
                          style: AppText.manrope(
                            13,
                            color: AppColors.muted,
                            lineHeight: 18,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a bottom sheet of these screens starts with, and its body.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.title,
    this.lead,
    required this.children,
  });
  final String title;
  final String? lead;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.display(20, lineHeight: 25)),
          if (lead != null) ...[
            const SizedBox(height: 8),
            Text(
              lead!,
              style: AppText.manrope(
                14.5,
                color: AppColors.muted,
                lineHeight: 21,
              ),
            ),
          ],
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}
