import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/tryon.dart';

/// Brand logos, bundled (`assets/brands/logos/<id>.webp`, trimmed to the ink):
/// brand id to its shape (width / height) and whether it's a light mark, drawn
/// for a dark ground. A brand that isn't here is set in type.
const _logos = <String, (double, bool)>{
  'adidas': (1.59, false),
  'accessorize-london': (5.33, false),
  'aldo': (5.52, false),
  'almost-gods': (9.41, false),
  'american-eagle': (4.85, false),
  'bata': (4.36, false),
  'bluorng': (0.99, false),
  'bombay-trooper': (7.27, false),
  'campus': (7.87, false),
  'capsul': (3.36, false),
  'carlton-london': (1.83, false),
  'columbia': (5.58, false),
  'commonground': (4.87, false),
  'cord': (4.14, true),
  'decathlon': (6.67, false),
  'duke': (6.67, false),
  'gap': (1.34, false),
  'huemn': (6.40, false),
  'idee': (2.64, false),
  'jack-jones': (9.06, false),
  'jaywalking': (8.28, false),
  'jockey': (1.85, false),
  'john-jacobs': (3.40, false),
  'lacoste': (1.67, false),
  'lotto': (6.00, false),
  'marks-spencer': (2.61, false),
  'miraggio': (7.06, false),
  'mochi': (3.45, false),
  'nobero': (1.50, false),
  'norblacknorwhite': (2.59, false),
  'offduty': (2.62, false),
  'only': (4.29, false),
  'powerlook': (7.50, false),
  'puma': (1.29, false),
  'rare-rabbit': (1.00, false),
  'ray-ban': (1.47, false),
  'red-chief': (0.80, false),
  'rising-among': (4.80, false),
  'shoetopia': (3.77, false),
  'six5six': (5.05, false),
  'snitch': (6.32, false),
  'spykar': (4.00, false),
  'the-bear-house': (3.58, false),
  'the-pant-project': (7.50, false),
  'timex': (5.58, false),
  'under-armour': (15.00, false),
  'united-colors-of-benetton': (1.00, false),
  'urban-monkey': (12.31, false),
  'vincent-chase': (11.71, true),
  'wrogn': (1.31, false),
  'xyxx': (3.53, true),
};

bool hasBrandLogo(String id) => _logos.containsKey(id);

/// The id behind a brand's name, the way the server makes them:
/// "Jack & Jones" is "jack-jones".
String brandIdOf(String label) => label
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

const _paper = Color(0xFFF6F2EA);
const _night = Color(0xFF15161B);
const _ink = Color(0xFF17171A);

/// What a brand's logo is drawn on: its own paper, or night for a light mark.
Color brandGround(String id) => (_logos[id]?.$2 ?? false) ? _night : _paper;

/// A brand's own logo inside [box]. Logos are evened out by area, so a long
/// word and a round mark carry the same weight side by side.
class BrandLogo extends StatelessWidget {
  const BrandLogo(this.id, {super.key, required this.label, required this.box});
  final String id;
  final String label;
  final Size box;

  @override
  Widget build(BuildContext context) {
    final known = _logos[id];
    if (known == null) {
      return SizedBox(
        width: box.width,
        height: box.height,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textScaler: TextScaler.noScaling,
            style: AppText.manrope(
              20,
              weight: FontWeight.w800,
              letterSpacing: -0.4,
              color: _ink,
            ),
          ),
        ),
      );
    }
    final aspect = known.$1;
    final area = box.width * box.height * 0.42;
    var w = math.sqrt(area * aspect), h = math.sqrt(area / aspect);
    final over = math.max(1.0, math.max(w / box.width, h / box.height));
    w /= over;
    h /= over;
    return SizedBox(
      width: box.width,
      height: box.height,
      child: Center(
        child: id == 'adidas'
            ? SvgPicture.asset(
                'assets/brands/adidas.svg',
                width: w,
                height: h,
                excludeFromSemantics: true,
              )
            : Image.asset(
                'assets/brands/logos/$id.webp',
                width: w,
                height: h,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}

/// A brand to tap: its logo on a label. [on] rings the one in use, [count]
/// adds how many fits it has.
class BrandTile extends StatelessWidget {
  const BrandTile({
    super.key,
    required this.brand,
    required this.onTap,
    this.height = 84,
    this.on = false,
    this.count = false,
  });
  final BrandOption brand;
  final VoidCallback onTap;
  final double height;
  final bool on;
  final bool count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ground = brandGround(brand.id);
    final fits = brand.fitCount == 1 ? '1 fit' : '${brand.fitCount} fits';
    return Tap(
      onTap: onTap,
      scale: 0.97,
      semanticLabel: on
          ? '${brand.label}, showing now'
          : 'Fits from ${brand.label}${count ? ', $fits' : ''}',
      child: ExcludeSemantics(
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: ground,
            borderRadius: BorderRadius.circular(18 * p.roundness),
            border: on
                ? Border.all(color: p.accent, width: 3)
                : ground == _night
                ? Border.all(color: const Color(0x33FFFFFF))
                : null,
          ),
          child: LayoutBuilder(
            builder: (context, c) => Stack(
              children: [
                Positioned.fill(
                  bottom: count ? 18 : 0,
                  child: Center(
                    child: BrandLogo(
                      brand.id,
                      label: brand.label,
                      box: Size(
                        math.max(0, math.min(c.maxWidth - 36, 150)),
                        height * (count ? 0.42 : 0.5),
                      ),
                    ),
                  ),
                ),
                if (count)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 7,
                    child: Text(
                      fits,
                      textAlign: TextAlign.center,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.2),
                      style: AppText.manrope(
                        12,
                        color: ground == _night
                            ? const Color(0xFFC9C5BC)
                            : const Color(0xFF5E5A52),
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

/// Brand labels in rows: two across on a phone, more where there's room.
class BrandGrid extends StatelessWidget {
  const BrandGrid({
    super.key,
    required this.brands,
    required this.onPick,
    this.current,
    this.count = false,
  });
  final List<BrandOption> brands;
  final ValueChanged<String> onPick;
  final String? current;
  final bool count;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final across = (c.maxWidth / 190).floor().clamp(2, 6);
      final width = (c.maxWidth - _gap * (across - 1)) / across;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final b in brands)
            SizedBox(
              // A hair under, so rounding never wraps a row early.
              width: width - 0.01,
              child: BrandTile(
                brand: b,
                on: b.id == current,
                count: count,
                height: count ? 96 : 84,
                onTap: () => onPick(b.id),
              ),
            ),
        ],
      );
    },
  );
}
