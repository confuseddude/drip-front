import 'package:flutter/material.dart';

import '../../data/models/outfit.dart';
import '../motion.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import '../theme/contrast.dart';
import 'drip_image.dart';
import 'tap.dart';

/// The ground a fit stands on. Fits used to bring their own pastel ground
/// with them, which glared in a dark app; now the theme sets the room and the
/// clothes are the brightest thing in it.
@immutable
class StageTone {
  const StageTone({
    required this.ground,
    required this.lift,
    required this.ink,
  });

  /// The room.
  final Color ground;

  /// The same, a little lighter: a soft light behind the clothes, so a black
  /// tee still has an edge.
  final Color lift;

  /// Text on it.
  final Color ink;

  static StageTone lerp(StageTone a, StageTone b, double t) => StageTone(
    ground: Color.lerp(a.ground, b.ground, t)!,
    lift: Color.lerp(a.lift, b.lift, t)!,
    ink: Color.lerp(a.ink, b.ink, t)!,
  );

  /// The full-screen feed's room for clothes of these colours. Dark at the
  /// edges like the rest of the feed, but lit behind the clothes by as much as
  /// they need: black trousers would vanish into a black page.
  static StageTone behind(
    DripPalette p, {
    int? tint,
    Iterable<int> clothes = const [],
  }) {
    final night = of(p, tint: tint, night: true);
    var darkest = 1.0;
    for (final c in clothes) {
      final l = Color(0xFF000000 | c).computeLuminance();
      if (l < darkest) darkest = l;
    }
    // 0 for a pale fit, 1 when something in it is nearly black.
    final need = clothes.isEmpty ? 0.4 : (1 - darkest / 0.16).clamp(0.0, 1.0);
    final hue = HSLColor.fromColor(tint == null ? p.wash : Color(tint));
    final lit = HSLColor.fromAHSL(
      1,
      hue.hue,
      (hue.saturation * 0.4).clamp(0.05, 0.22),
      0.26 + 0.24 * need,
    ).toColor();
    return StageTone(ground: night.ground, lift: lit, ink: night.ink);
  }

  /// The room for one piece of colour [hex] on Home: the theme's paper, or its
  /// dark lit behind the piece by as much as it needs ([behind]).
  static StageTone show(DripPalette p, int? hex) => p.clarity <= 0.2
      ? of(p, tint: hex)
      : behind(p, tint: hex, clothes: [?hex]);

  /// Paper themes (Vault Cream, Oxblood Linen) get a paper room; every other
  /// theme a dark one. [night] keeps it dark whatever the theme, for the
  /// Scroll.
  static StageTone of(DripPalette p, {int? tint, bool night = false}) {
    if (!night && p.clarity <= 0.2) {
      final paper = Color.lerp(AppColors.cream, p.wash, 0.16)!;
      return StageTone(
        ground: paper,
        lift: Color.lerp(paper, const Color(0xFFF6EFDD), 0.45)!,
        ink: const Color(0xFF1B1712),
      );
    }
    // The theme's own colour, turned low, with a breath of the fit's.
    var room = Color.lerp(p.ground, p.wash, night ? 0.2 : 0.3)!;
    if (tint != null) {
      final h = HSLColor.fromColor(Color(tint));
      final hue = h
          .withSaturation((h.saturation * 0.45).clamp(0, 0.4))
          .withLightness(0.2)
          .toColor();
      room = Color.lerp(room, hue, 0.35)!;
    }
    return StageTone(
      ground: Color.lerp(p.ground, room, night ? 0.45 : 0.75)!,
      lift: Color.lerp(room, const Color(0xFFBFC4D2), night ? 0.13 : 0.12)!,
      ink: AppColors.cream,
    );
  }
}

/// Paints a [StageTone]: a length of linen in the theme's colour, lit a little
/// above the middle. One neutral weave is dyed per theme, so every theme has
/// its own cloth for the price of one small picture.
class StageGround extends StatelessWidget {
  const StageGround({super.key, required this.tone, this.child});
  final StageTone tone;
  final Widget? child;

  static const _linen = ResizeImage(
    AssetImage('assets/images/backdrop_linen.webp'),
    width: 540,
  );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.lift,
        image: DecorationImage(
          image: _linen,
          fit: BoxFit.cover,
          colorFilter: ColorFilter.mode(tone.lift, BlendMode.modulate),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.1, -0.25),
            radius: 0.95,
            colors: [tone.ground.withValues(alpha: 0), tone.ground],
            stops: const [0.1, 1],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// A [StageGround] that changes colour smoothly when its [tone] does.
class LivingGround extends StatelessWidget {
  const LivingGround({super.key, required this.tone, this.child});
  final StageTone tone;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<StageTone>(
    tween: _ToneTween(end: tone),
    duration: Motion.dur(context, Motion.theme),
    child: child,
    builder: (_, tone, child) => StageGround(tone: tone, child: child),
  );
}

class _ToneTween extends Tween<StageTone> {
  _ToneTween({super.end});

  @override
  StageTone lerp(double t) => StageTone.lerp(begin!, end!, t);
}

/// Keeps words legible over a photo that fills the stage: dark at the top
/// edge and under the words at the foot.
class StageShade extends StatelessWidget {
  const StageShade({super.key, required this.colour});
  final Color colour;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colour.withValues(alpha: 0.72),
              colour.withValues(alpha: 0),
              colour.withValues(alpha: 0),
              colour.withValues(alpha: 0.96),
            ],
            stops: const [0, 0.22, 0.5, 0.82],
          ),
        ),
      ),
    ),
  );
}

/// The button on a stage: the theme's accent, or the stage's own ink where the
/// accent would sink into it (cream on a paper ground). [quiet] is an outline.
class StageButton extends StatelessWidget {
  const StageButton(
    this.label, {
    super.key,
    required this.tone,
    required this.onTap,
    this.accent = false,
    this.quiet = false,
    this.ink,
  });
  final String label;
  final StageTone tone;
  final VoidCallback onTap;
  final bool accent;
  final bool quiet;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = ink ?? tone.ink;
    final loud = accent && contrastRatio(p.accent, tone.lift) >= 2;
    final fill = loud ? p.accent : line;
    return Tap(
      onTap: onTap,
      semanticLabel: label,
      scale: 0.97,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: quiet ? null : fill,
          borderRadius: BorderRadius.circular(16 * p.roundness),
          border: quiet ? Border.all(color: line, width: 1.5) : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppText.manrope(
            15.5,
            weight: FontWeight.w800,
            color: quiet
                ? line
                : loud
                ? p.onAccent
                : tone.ground,
          ),
        ),
      ),
    );
  }
}

/// A fit's picture on whatever is behind it: the cut-outs on their own when
/// the server has them, else the flat-lay as a print, its bright ground
/// turned down.
class FitPicture extends StatelessWidget {
  const FitPicture(
    this.fit, {
    super.key,
    required this.logicalWidth,
    this.small = false,
    this.bare = false,
    this.semanticLabel,
  });

  final Outfit fit;

  /// How wide it's shown (what it's decoded for).
  final double logicalWidth;

  /// A tile: the small file is plenty.
  final bool small;

  /// Fills a page of its own colour ([printGround]): no rounded corners.
  final bool bare;
  final String? semanticLabel;

  /// The page a flat-lay with no cut-out layer sits on, so its edges can't be
  /// seen: the picture's own ground, turned down as the picture is. Null when
  /// it doesn't need one.
  static Color? printGround(Outfit fit) {
    final layer = fit.imageLayer;
    final tint = fit.tint;
    if (!fit.isCollage || tint == null || (layer?.isNotEmpty ?? false)) {
      return null;
    }
    final c = Color(tint);
    return Color.from(
      alpha: 1,
      red: c.r * _dusk.r,
      green: c.g * _dusk.g,
      blue: c.b * _dusk.b,
    );
  }

  /// What it loads first, for precaching.
  static String source(Outfit fit, {bool small = false}) {
    final layer = fit.imageLayer;
    if (fit.isCollage && layer != null && layer.isNotEmpty) return layer;
    return small ? fit.thumb : fit.image;
  }

  /// Multiplied over a flat-lay, so a pastel ground sits back.
  static const _dusk = Color(0xFFCBC6BE);

  @override
  Widget build(BuildContext context) {
    final layer = fit.imageLayer;
    if (!fit.isCollage) {
      return DripImage(
        fit.image,
        logicalWidth: logicalWidth,
        alignment: Alignment.topCenter,
        backdrop: false,
        semanticLabel: semanticLabel,
      );
    }
    final print = _Print(
      image: small ? fit.thumb : fit.image,
      logicalWidth: logicalWidth,
      semanticLabel: semanticLabel,
      round: !bare,
    );
    if (layer == null || layer.isEmpty) return print;
    return DripImage(
      layer,
      fit: BoxFit.contain,
      logicalWidth: logicalWidth,
      backdrop: false,
      semanticLabel: semanticLabel,
      instead: print,
    );
  }
}

/// Builds with the shape (width / height) of [image], once it has decoded.
/// Flat-lays are 1080 × 1800; older ones aren't always.
class PictureAspect extends StatefulWidget {
  const PictureAspect({
    super.key,
    required this.image,
    required this.logicalWidth,
    required this.builder,
  });
  final String image;
  final double logicalWidth;
  final Widget Function(BuildContext context, double aspect) builder;

  @override
  State<PictureAspect> createState() => _PictureAspectState();
}

class _PictureAspectState extends State<PictureAspect> {
  double _aspect = 1080 / 1800;
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    final a = info.image.width / info.image.height;
    info.dispose();
    if (mounted && (a - _aspect).abs() > 0.005) setState(() => _aspect = a);
  }, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PictureAspect old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _resolve();
  }

  void _resolve() {
    if (widget.image.isEmpty) return;
    final next = dripImageFor(
      context,
      widget.image,
      widget.logicalWidth,
    ).resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _aspect);
}

/// The flat-lay as a print: whole, rounded, its bright ground turned down.
class _Print extends StatelessWidget {
  const _Print({
    required this.image,
    required this.logicalWidth,
    required this.semanticLabel,
    required this.round,
  });
  final bool round;
  final String image;
  final double logicalWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => PictureAspect(
    image: image,
    logicalWidth: logicalWidth,
    builder: (context, aspect) => Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            round ? 20 * context.palette.roundness : 0,
          ),
          child: ColorFiltered(
            colorFilter: const ColorFilter.mode(
              FitPicture._dusk,
              BlendMode.multiply,
            ),
            child: DripImage(
              image,
              logicalWidth: logicalWidth,
              backdrop: false,
              semanticLabel: semanticLabel,
            ),
          ),
        ),
      ),
    ),
  );
}
