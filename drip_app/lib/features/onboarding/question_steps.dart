import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/platform/shop_link.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../home/occasions.dart';
import '../session/session_controller.dart';
import 'onboarding_data.dart';
import 'onboarding_widgets.dart';

// The questions themselves, without any chrome: onboarding shows them one per
// screen, Settings → Your style opens the same ones to edit.

/// Whose clothes lead the feed: two photos and "both".
class WhoStep extends ConsumerWidget {
  const WhoStep({super.key, this.onPicked});

  /// After a tap, so onboarding can move on by itself.
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gender = ref.watch(onboardingProvider.select((s) => s.gender));
    void pick(String v) {
      ref.read(onboardingProvider.notifier).setGender(v);
      onPicked?.call();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 10) / 2;
            return SizedBox(
              // Tall enough to be the screen, short enough to see it all.
              height: math.min(
                w / 0.42,
                math.max(200, MediaQuery.sizeOf(context).height * 0.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: PhotoPick(
                      image: 'assets/onboarding/fit-01.webp',
                      label: 'Women’s',
                      labelSize: 22,
                      width: 260,
                      alignment: const Alignment(0.1, 0),
                      on: gender == 'female',
                      onTap: () => pick('female'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PhotoPick(
                      image: 'assets/onboarding/fit-12.webp',
                      label: 'Men’s',
                      labelSize: 22,
                      width: 260,
                      alignment: const Alignment(0.15, 0),
                      on: gender == 'male',
                      onTap: () => pick('male'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        _WideChoice(
          label: 'Show me both',
          on: gender == 'unspecified',
          onTap: () => pick('unspecified'),
        ),
      ],
    );
  }
}

class _WideChoice extends StatelessWidget {
  const _WideChoice({
    required this.label,
    required this.on,
    required this.onTap,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: ChoiceChipTile(label: label, on: on, onTap: onTap),
  );
}

/// How they dress, as photos of people dressed like it.
class StyleStep extends ConsumerWidget {
  const StyleStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(onboardingProvider);
    final c = ref.read(onboardingProvider.notifier);
    final older = OnboardingData.olderGenres(p.genres);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TileGrid(
          minWidth: 104,
          children: [
            for (final s in OnboardingData.styles)
              PhotoPick(
                image: s.image,
                label: s.label,
                on: s.genre == null
                    ? p.moodIds.contains(s.id)
                    : p.genres.contains(s.genre),
                onTap: () => s.genre == null
                    ? c.toggleMood(s.id)
                    : c.toggleGenre(s.genre!),
              ),
          ],
        ),
        if (older.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            'Also in your mix. Tap to drop one.',
            style: AppText.manrope(14, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in older)
                ChoiceChipTile(
                  label: g,
                  on: true,
                  onTap: () => c.toggleGenre(g),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Paint chips: one tap loves a colour, the next bans it.
class ColoursStep extends ConsumerWidget {
  const ColoursStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(onboardingProvider);
    final c = ref.read(onboardingProvider.notifier);
    return TileGrid(
      ratio: 1.12,
      children: [
        for (final o in OnboardingData.colours)
          _Paint(
            name: o.name,
            hex: o.hex,
            loved: p.paletteIds.contains(o.id),
            banned: p.avoidIds.contains(o.id),
            onTap: () => c.cycleColour(o.id),
          ),
        // Mixed by hand in an older version: still theirs, tap to remove.
        for (final o in p.customColours)
          _Paint(
            name: o.name,
            hex: 0xFF000000 | o.hex,
            loved: p.paletteIds.contains(o.id),
            banned: false,
            onTap: () => c.removeCustomColour(o.id),
          ),
      ],
    );
  }
}

class _Paint extends StatelessWidget {
  const _Paint({
    required this.name,
    required this.hex,
    required this.loved,
    required this.banned,
    required this.onTap,
  });
  final String name;
  final int hex;
  final bool loved;
  final bool banned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Banned: the colour drains out, and its name says so.
    final paint = banned
        ? Color.alphaBlend(Color(hex).withValues(alpha: 0.28), AppColors.base)
        : Color(hex);
    final ink = !banned && OnboardingData.luminance(hex) > 0.5
        ? AppColors.base
        : AppColors.cream;
    final d = Motion.dur(context, Motion.quick);
    final radius = (14 * context.palette.roundness).clamp(4.0, 24.0);
    return LabelledTap(
      onTap: onTap,
      selects: true,
      semanticLabel:
          '$name${loved
              ? ', loved'
              : banned
              ? ', never'
              : ''}',
      child: CustomPaint(
        foregroundPainter: banned ? _StrikePainter(Color(hex)) : null,
        child: AnimatedContainer(
          duration: d,
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: paint,
            borderRadius: BorderRadius.circular(radius),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: loved ? ink : AppColors.cream.withValues(alpha: 0.12),
              width: loved ? 3.5 : 1,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
          ),
          child: Stack(
            children: [
              Align(
                alignment: Alignment.bottomLeft,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Text(
                    banned ? 'No ${name.toLowerCase()}' : name,
                    maxLines: banned ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(
                      14,
                      weight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topRight,
                child: AnimatedScale(
                  scale: loved ? 1 : 0,
                  duration: d,
                  curve: Curves.easeOutBack,
                  child: Icon(Icons.favorite_rounded, size: 22, color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line corner to corner: crossed off.
class _StrikePainter extends CustomPainter {
  const _StrikePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(
    Offset(size.width * 0.88, size.height * 0.14),
    Offset(size.width * 0.12, size.height * 0.62),
    Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round,
  );

  @override
  bool shouldRepaint(_StrikePainter old) => old.color != color;
}

/// What they get dressed for.
class OccasionsStep extends ConsumerWidget {
  const OccasionsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(onboardingProvider.select((s) => s.occasions));
    final c = ref.read(onboardingProvider.notifier);
    return TileGrid(
      minWidth: 104,
      ratio: 0.88,
      children: [
        for (final o in Occasions.all)
          if (o.image != null)
            PhotoPick(
              image: o.image!,
              label: o.label,
              tint: o.tint,
              alignment: Alignment.center,
              on: picked.contains(o.id),
              onTap: () => c.toggleOccasion(o.id),
            ),
      ],
    );
  }
}

/// The labels they wear, out of the ones Drip has clothes from.
class BrandsStep extends ConsumerWidget {
  const BrandsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(onboardingProvider.select((s) => s.brands));
    final c = ref.read(onboardingProvider.notifier);
    final live = ref.watch(metaProvider).value?.brands ?? const [];
    final options = [
      if (live.isEmpty)
        for (final b in OnboardingData.brands) (b, null)
      else
        for (final b in live.take(18)) (b.label, b.logo),
    ];
    // Picked before, and not in today's list: still theirs to see and drop.
    final extra = [
      for (final b in picked)
        if (!options.any((o) => o.$1 == b)) (b, null),
    ];
    return TileGrid(
      columns: 2,
      ratio: 1.75,
      children: [
        for (final (name, logo) in [...extra, ...options])
          BrandPick(
            name: name,
            logo: logo,
            on: picked.contains(name),
            onTap: () => c.toggleBrand(name),
          ),
      ],
    );
  }
}

/// What one piece is worth to them, as price tags.
class SpendStep extends ConsumerWidget {
  const SpendStep({super.key, this.onPicked});
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(onboardingProvider);
    final options = OnboardingData.spends;
    // An older version had a slider: light up the tag the amount falls under.
    final at = p.budgetSet
        ? options.indexWhere((o) => p.budget <= o.upTo)
        : null;
    return TileGrid(
      columns: 2,
      ratio: 0.98,
      gap: 10,
      children: [
        for (final (i, o) in options.indexed)
          _PriceTag(
            option: o,
            on: at == i || (at == -1 && i == options.length - 1),
            onTap: () {
              ref.read(onboardingProvider.notifier).setBudget(o.upTo);
              onPicked?.call();
            },
          ),
      ],
    );
  }
}

class _PriceTag extends StatelessWidget {
  const _PriceTag({
    required this.option,
    required this.on,
    required this.onTap,
  });
  final SpendOption option;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // On a cream skin the ones left on the rail go dark instead.
    final dark = !on && accentIsCream(context);
    final fill = on
        ? p.accent
        : dark
        ? AppColors.elevated
        : AppColors.cream;
    final ink = on
        ? p.onAccent
        : dark
        ? AppColors.cream
        : AppColors.base;
    return LabelledTap(
      onTap: onTap,
      selects: true,
      semanticLabel:
          '${option.big} ${option.small}, for one piece${on ? ', picked' : ''}',
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: fill),
        duration: Motion.dur(context, Motion.quick),
        builder: (context, c, child) => CustomPaint(
          painter: _TagPainter(c ?? fill, AppColors.base),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 44, 12, 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    option.big,
                    style: AppText.manrope(
                      28,
                      weight: FontWeight.w800,
                      color: ink,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    option.small,
                    style: AppText.manrope(
                      14,
                      weight: FontWeight.w600,
                      color: ink,
                    ),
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

/// A swing tag: two clipped corners and a punched hole.
class _TagPainter extends CustomPainter {
  const _TagPainter(this.fill, this.ground);
  final Color fill;
  final Color ground;

  @override
  void paint(Canvas canvas, Size s) {
    final cut = s.width * 0.2;
    const r = 10.0;
    final path = Path()
      ..moveTo(cut, 0)
      ..lineTo(s.width - cut, 0)
      ..lineTo(s.width, cut)
      ..lineTo(s.width, s.height - r)
      ..quadraticBezierTo(s.width, s.height, s.width - r, s.height)
      ..lineTo(r, s.height)
      ..quadraticBezierTo(0, s.height, 0, s.height - r)
      ..lineTo(0, cut)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    final hole = Offset(s.width / 2, cut * 0.72);
    canvas.drawCircle(hole, 7, Paint()..color = ground);
    canvas.drawCircle(
      hole,
      11,
      Paint()
        ..color = ground.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_TagPainter old) =>
      old.fill != fill || old.ground != ground;
}

/// The store apps on their phone, ticked for them where Android lets us look.
class AppsStep extends ConsumerStatefulWidget {
  const AppsStep({super.key});

  @override
  ConsumerState<AppsStep> createState() => _AppsStepState();
}

class _AppsStepState extends ConsumerState<AppsStep> {
  @override
  void initState() {
    super.initState();
    _suggest();
  }

  Future<void> _suggest() async {
    try {
      final found = await ref.read(installedStoreAppsProvider.future);
      if (!mounted) return;
      ref.read(onboardingProvider.notifier).suggestShoppingApps(found);
    } catch (_) {
      // Nothing to suggest: they tick their own.
    }
  }

  @override
  Widget build(BuildContext context) {
    final picked = ref.watch(onboardingProvider.select((s) => s.shoppingApps));
    final here = ref.watch(installedStoreAppsProvider).value ?? const {};
    final options = [...ref.watch(shoppingAppOptionsProvider)]
      ..sort((a, b) {
        final d = (here.contains(b.id) ? 1 : 0) - (here.contains(a.id) ? 1 : 0);
        return d;
      });
    return TileGrid(
      columns: 2,
      ratio: 1.75,
      children: [
        for (final a in options)
          BrandPick(
            name: a.label,
            note: here.contains(a.id) ? 'On this phone' : null,
            on: picked.contains(a.id),
            onTap: () =>
                ref.read(onboardingProvider.notifier).toggleShoppingApp(a.id),
          ),
      ],
    );
  }
}

/// How clothes should sit, and the sizes they know.
class SizesStep extends ConsumerStatefulWidget {
  const SizesStep({super.key});

  @override
  ConsumerState<SizesStep> createState() => _SizesStepState();
}

class _SizesStepState extends ConsumerState<SizesStep> {
  late bool _shoulder = ref.read(onboardingProvider).sizes.shoulderCm != null;

  static String _feet(int cm) {
    final inches = (cm / 2.54).round();
    return '${inches ~/ 12} ft ${inches % 12}';
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(onboardingProvider);
    final c = ref.read(onboardingProvider.notifier);
    final s = p.sizes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final (i, f) in OnboardingData.fits.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _TeeChoice(
                  fit: f,
                  on: p.fit == f.id,
                  onTap: () => c.setFit(f.id),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 26),
        _SizeRow(
          label: 'Tops',
          choices: [
            for (final t in OnboardingData.topSizes)
              ChoiceChipTile(
                label: t,
                semanticLabel: 'Top size $t',
                on: s.top == t,
                onTap: () => c.setSizes(s.withTop(t)),
              ),
          ],
          at: OnboardingData.topSizes.indexOf(s.top ?? 'S'),
        ),
        _SizeRow(
          label: 'Trousers, waist in inches',
          choices: [
            for (final w in OnboardingData.waists)
              ChoiceChipTile(
                label: '$w',
                semanticLabel: 'Waist $w inches',
                on: s.waistIn == w,
                onTap: () => c.setSizes(s.withWaist(w)),
              ),
          ],
          at: OnboardingData.waists.indexOf(s.waistIn ?? 28),
        ),
        _SizeRow(
          label: 'Shoes, UK / India',
          choices: [
            for (final n in OnboardingData.shoes)
              ChoiceChipTile(
                label: '$n',
                semanticLabel: 'Shoe size UK $n',
                on: s.shoe == n,
                onTap: () => c.setSizes(s.withShoe(n)),
              ),
          ],
          at: OnboardingData.shoes.indexOf(s.shoe ?? 6),
        ),
        _Measure(
          label: 'Height',
          value: s.heightCm,
          min: 140,
          max: 205,
          start: 168,
          read: (cm) => '$cm cm, ${_feet(cm)}',
          onChanged: (v) => c.setSizes(s.withHeight(v)),
        ),
        const SizedBox(height: 14),
        if (_shoulder)
          _Measure(
            label: 'Shoulders, seam to seam on a tee that fits',
            value: s.shoulderCm,
            min: 34,
            max: 58,
            start: 44,
            read: (cm) => '$cm cm, ${(cm / 2.54).round()} in',
            onChanged: (v) => c.setSizes(s.withShoulder(v)),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-12, 0),
              child: QuietAction(
                'Know your shoulder width? Add it',
                color: AppColors.cream,
                onTap: () => setState(() => _shoulder = true),
              ),
            ),
          ),
      ],
    );
  }
}

class _SizeRow extends StatefulWidget {
  const _SizeRow({
    required this.label,
    required this.choices,
    required this.at,
  });
  final String label;
  final List<Widget> choices;

  /// The choice to open the row near.
  final int at;

  @override
  State<_SizeRow> createState() => _SizeRowState();
}

class _SizeRowState extends State<_SizeRow> {
  late final _scroll = ScrollController(
    initialScrollOffset: (widget.at < 2 ? 0 : (widget.at - 1) * 60).toDouble(),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppText.manrope(14, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        // Runs off the edge of the screen, so it's plain there's more.
        SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final (i, c) in widget.choices.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                c,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// A length on a slider. Nothing is assumed until it's moved.
class _Measure extends StatelessWidget {
  const _Measure({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.start,
    required this.read,
    required this.onChanged,
  });
  final String label;
  final int? value;
  final int min;
  final int max;
  final int start;
  final String Function(int cm) read;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final v = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(label, style: AppText.manrope(14, weight: FontWeight.w700)),
            Text(
              v == null ? 'Slide to set' : read(v),
              style: AppText.manrope(
                14,
                weight: FontWeight.w700,
                color: v == null ? AppColors.muted : AppColors.cream,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: v == null ? AppColors.elevated : accent,
            inactiveTrackColor: AppColors.elevated,
            thumbColor: v == null ? AppColors.muted : accent,
            overlayColor: accent.withValues(alpha: 0.14),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: Slider(
            value: (v ?? start).clamp(min, max).toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            semanticFormatterCallback: (x) => read(x.round()),
            onChanged: (x) => onChanged(x.round()),
          ),
        ),
      ],
    );
  }
}

/// A tee drawn on the same shoulders at three widths.
class _TeeChoice extends StatelessWidget {
  const _TeeChoice({required this.fit, required this.on, required this.onTap});
  final FitOption fit;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LabelledTap(
      onTap: onTap,
      selects: true,
      semanticLabel: '${fit.label} fit${on ? ', picked' : ''}',
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1.12,
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: on ? p.accent : AppColors.elevated),
              duration: Motion.dur(context, Motion.quick),
              builder: (context, c, _) =>
                  CustomPaint(painter: _TeePainter(c ?? p.accent, fit.width)),
            ),
          ),
          const SizedBox(height: 6),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Text(
              fit.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.manrope(
                14,
                weight: FontWeight.w800,
                color: on ? AppColors.cream : AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeePainter extends CustomPainter {
  const _TeePainter(this.color, this.width);
  final Color color;

  /// 0–1: how much of the space the body takes.
  final double width;

  @override
  void paint(Canvas canvas, Size s) {
    final cx = s.width / 2, h = s.height;
    final body = s.width * 0.31 * width; // half the body
    final sleeve = s.width * 0.48 * (0.4 + 0.6 * width);
    final neck = s.width * 0.1;
    final drop = h * (0.05 + 0.05 * width);
    final hem = h * (0.78 + 0.2 * width);
    Path half(double x) => Path()
      ..moveTo(cx, h * 0.12)
      ..quadraticBezierTo(
        cx + x * neck * 0.8,
        h * 0.12,
        cx + x * neck,
        h * 0.03,
      )
      ..lineTo(cx + x * body * 0.86, h * 0.03 + drop)
      ..lineTo(cx + x * sleeve, h * (0.36 + 0.1 * width))
      ..lineTo(cx + x * (sleeve - s.width * 0.12), h * (0.45 + 0.1 * width))
      ..lineTo(cx + x * body, h * (0.34 + 0.06 * width))
      ..lineTo(cx + x * body, hem)
      ..lineTo(cx, hem)
      ..close();
    final paint = Paint()..color = color;
    canvas.drawPath(
      Path.combine(PathOperation.union, half(1), half(-1)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_TeePainter old) =>
      old.color != color || old.width != width;
}

/// Skin tone and undertone, and what they say about colour.
class SkinStep extends ConsumerWidget {
  const SkinStep({super.key});

  static const _undertones = [
    ('warm', 'Green'),
    ('cool', 'Blue or purple'),
    ('neutral', 'Bit of both'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(onboardingProvider);
    final c = ref.read(onboardingProvider.notifier);
    final season = OnboardingData
        .seasons[OnboardingData.seasonFor(p.skinTone, p.undertone)];
    final d = Motion.dur(context, Motion.content);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 4 * 6) / 5;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (i, hex) in OnboardingData.skinTones.indexed)
                  SizedBox(
                    width: w - 0.01,
                    height: (w * 1.25).clamp(56, 120),
                    child: _Tone(
                      depth: i + 1,
                      hex: hex,
                      on: p.skinTone == 'monk-${i + 1}',
                      onTap: () => c.setSkin(tone: 'monk-${i + 1}'),
                    ),
                  ),
              ],
            );
          },
        ),
        AnimatedSize(
          duration: d,
          curve: Motion.out,
          alignment: Alignment.topCenter,
          child: p.skinTone == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'In daylight, the veins on your wrist look…',
                        style: AppText.manrope(16, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (id, label) in _undertones)
                            ChoiceChipTile(
                              label: label,
                              semanticLabel: 'Veins look $label',
                              on: p.undertone == id,
                              onTap: () => c.setSkin(undertone: id),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
        ),
        AnimatedSize(
          duration: d,
          curve: Motion.out,
          alignment: Alignment.topCenter,
          child: season == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: _Season(name: season.$1, shades: season.$2),
                ),
        ),
      ],
    );
  }
}

class _Tone extends StatelessWidget {
  const _Tone({
    required this.depth,
    required this.hex,
    required this.on,
    required this.onTap,
  });
  final int depth;
  final int hex;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = OnboardingData.luminance(hex) > 0.5
        ? AppColors.base
        : AppColors.cream;
    return LabelledTap(
      onTap: onTap,
      selects: true,
      scale: 0.94,
      semanticLabel:
          'Skin tone $depth of 10, from lightest to deepest'
          '${on ? ', picked' : ''}',
      child: AnimatedContainer(
        duration: Motion.dur(context, Motion.quick),
        decoration: BoxDecoration(
          color: Color(hex),
          borderRadius: BorderRadius.circular(on ? 22 : 12),
          border: Border.all(
            color: on ? ink : AppColors.cream.withValues(alpha: 0.1),
            width: on ? 3.5 : 1,
          ),
        ),
        child: on
            ? Icon(Icons.check_rounded, color: ink, size: 24)
            : const SizedBox.expand(),
      ),
    );
  }
}

class _Season extends StatelessWidget {
  const _Season({required this.name, required this.shades});
  final String name;
  final List<int> shades;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 72,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in shades)
                  Expanded(child: ColoredBox(color: Color(s))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'These should love you back.',
          style: AppText.manrope(16, weight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Colour theory calls it $name. It’s a starting guess, and you can '
          'change it in Colour Theory on your profile.',
          style: AppText.manrope(14, color: AppColors.muted, lineHeight: 20),
        ),
      ],
    ),
  );
}

/// Pieces and extras they already own. Not asked in onboarding; it sharpens
/// the feed from Your style.
class ClosetStep extends ConsumerWidget {
  const ClosetStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(onboardingProvider);
    final c = ref.read(onboardingProvider.notifier);
    Widget group(
      String title,
      List<String> items,
      Set<String> picked,
      ValueChanged<String> onTap,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.manrope(15, weight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in items)
                ChoiceChipTile(
                  label: i,
                  on: picked.contains(i),
                  onTap: () => onTap(i),
                ),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, items) in OnboardingData.clothes)
          group(title, items, p.clothes, c.toggleCloth),
        group(
          'Extras',
          OnboardingData.accessories,
          p.accessories,
          c.toggleAccessory,
        ),
      ],
    );
  }
}
