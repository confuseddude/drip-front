import 'package:flutter/painting.dart';

/// The choices offered by the onboarding flow and by Your style.

/// A way of dressing, shown as a photo of someone dressed like it.
class StyleOption {
  const StyleOption(this.id, this.label, {this.genre});

  /// Also the photo's name: `assets/onboarding/style-<id>.webp`.
  final String id;
  final String label;

  /// Set when the feed knows this as a genre rather than a mood.
  final String? genre;

  String get image => 'assets/onboarding/style-$id.webp';
}

class ColourOption {
  const ColourOption(this.id, this.name, this.hex);
  final String id;
  final String name;
  final int hex; // 0xFFRRGGBB

  Color get color => Color(hex);
}

/// The type treatments for labels without a logo.
enum MarkFace {
  /// Bungee caps: loud, poster-like.
  poster,

  /// Fredoka, lowercase: friendly and round.
  round,

  /// Manrope light, lowercase: quiet, crafted.
  light,

  /// Manrope extra-bold.
  heavy,

  /// Manrope extra-bold caps, widely tracked.
  spaced,

  /// DM Mono caps, tracked like a price tag.
  tag,
}

class BrandLook {
  const BrandLook(
    this.fill,
    this.ink, {
    this.logo,
    this.ratio = 1,
    this.mark,
    this.face = MarkFace.heavy,
  });

  /// The tile's colour and the colour drawn on it (0xAARRGGBB).
  final int fill;
  final int ink;

  /// An SVG logo, and its width ÷ height.
  final String? logo;
  final double ratio;

  /// Otherwise, the name as set on the tile, and how.
  final String? mark;
  final MarkFace face;
}

/// What someone usually pays for one piece.
class SpendOption {
  const SpendOption(this.upTo, this.big, this.small);

  /// Saved as the budget: rupees for one piece.
  final int upTo;
  final String big;
  final String small;
}

class FitOption {
  const FitOption(this.id, this.label, this.width);
  final String id;
  final String label;

  /// How wide the drawn tee is, 0–1.
  final double width;
}

abstract final class OnboardingData {
  static const styles = [
    StyleOption('streetwear', 'Streetwear'),
    StyleOption('y2k', 'Y2K'),
    StyleOption('minimal', 'Minimal'),
    StyleOption('indo-western', 'Desi fusion', genre: 'Desi fusion'),
    StyleOption('vintage', 'Vintage'),
    StyleOption('athleisure', 'Athleisure', genre: 'Athleisure'),
    StyleOption('grunge', 'Grunge'),
    StyleOption('preppy', 'Preppy'),
    StyleOption('techwear', 'Techwear'),
  ];

  /// Names for the picks in a mood/genre pair, in the order they're offered,
  /// then any genres only older versions asked about.
  static List<String> styleLabels(Set<String> moods, Set<String> genres) => [
    for (final s in styles)
      if (s.genre == null ? moods.contains(s.id) : genres.contains(s.genre))
        s.label,
    ...olderGenres(genres),
  ];

  /// Genres picked in an older version that aren't offered any more.
  static List<String> olderGenres(Set<String> genres) => [
    for (final g in genres)
      if (!styles.any((s) => s.genre == g)) g,
  ];

  static const colours = [
    ColourOption('jet', 'Black', 0xFF15161C),
    ColourOption('cream', 'Cream', 0xFFE8DFC8),
    ColourOption('sand', 'Sand', 0xFFC2A882),
    ColourOption('olive', 'Olive', 0xFF6B7048),
    ColourOption('forest', 'Forest', 0xFF24513A),
    ColourOption('cobalt', 'Cobalt', 0xFF2F4BD6),
    ColourOption('cyan', 'Sky', 0xFF48C8FF),
    ColourOption('lilac', 'Lilac', 0xFFB9A6E8),
    ColourOption('plum', 'Plum', 0xFF5A2A4F),
    ColourOption('blush', 'Blush', 0xFFE9B8B8),
    ColourOption('red', 'Red', 0xFFFF2020),
    ColourOption('burnt', 'Orange', 0xFFD2601F),
  ];

  static String? colourName(String id) =>
      colours.where((c) => c.id == id).firstOrNull?.name;

  /// The Monk Skin Tone scale: ten tones from lightest to deepest, made by
  /// Dr Ellis Monk so that darker and South Asian skin isn't an afterthought
  /// (skintone.google, open to use).
  static const skinTones = [
    0xFFF6EDE4,
    0xFFF3E7DB,
    0xFFF7EAD0,
    0xFFEADABA,
    0xFFD7BD96,
    0xFFA07E56,
    0xFF825C43,
    0xFF604134,
    0xFF3A312A,
    0xFF292420,
  ];

  /// 1–10 for `monk-1`…`monk-10`, or null.
  static int? toneDepth(String? id) {
    final n = int.tryParse((id ?? '').replaceFirst('monk-', ''));
    return n == null || n < 1 || n > 10 ? null : n;
  }

  /// The colour season (a `GET /colour/seasons` id) a tone and undertone point
  /// to. A starting guess from the usual colour-theory chart, not an analysis:
  /// the user can change it in Colour Theory.
  static String? seasonFor(String? tone, String? undertone) {
    final d = toneDepth(tone);
    if (d == null || undertone == null) return null;
    return switch (undertone) {
      'warm' when d <= 3 => 'spring-light',
      'warm' when d <= 5 => 'spring-warm',
      'warm' when d == 6 => 'autumn-warm',
      'warm' => 'autumn-deep',
      'cool' when d <= 3 => 'summer-cool',
      'cool' when d <= 5 => 'winter-true',
      'cool' when d <= 7 => 'winter-cool',
      'cool' => 'winter-deep',
      _ when d <= 3 => 'summer-soft',
      _ when d <= 6 => 'autumn-soft',
      _ => 'winter-bright',
    };
  }

  /// Name and a few shades of each season [seasonFor] can give, from the
  /// server's own palettes.
  static const seasons = <String, (String, List<int>)>{
    'spring-light': (
      'Light Spring',
      [0xFFFFAA85, 0xFFFDE047, 0xFF86EFAC, 0xFF67E8F9, 0xFFF472B6],
    ),
    'spring-warm': (
      'Warm Spring',
      [0xFFFF6F59, 0xFFF5B700, 0xFF7AC74F, 0xFF2FC3B2, 0xFFC68954],
    ),
    'autumn-warm': (
      'Warm Autumn',
      [0xFFB5541A, 0xFFD3A02C, 0xFF6B6B2A, 0xFF3F5B39, 0xFF5A3A22],
    ),
    'autumn-deep': (
      'Deep Autumn',
      [0xFFC46210, 0xFF8B3A1C, 0xFFA0522D, 0xFF2D382A, 0xFF5C2C16],
    ),
    'autumn-soft': (
      'Soft Autumn',
      [0xFFC49A76, 0xFFBA8759, 0xFF9D6B53, 0xFF6B7158, 0xFFD9C3B0],
    ),
    'summer-cool': (
      'Cool Summer',
      [0xFFA9C6D8, 0xFFB7A6D9, 0xFFD69AA6, 0xFF8FBFAE, 0xFFA8547A],
    ),
    'summer-soft': (
      'Soft Summer',
      [0xFF8F9CA6, 0xFFB49EA7, 0xFFBC987E, 0xFF708090, 0xFFD1C2BA],
    ),
    'winter-true': (
      'True Winter',
      [0xFFC8102E, 0xFF1B3F8B, 0xFF00693E, 0xFFFFFFFF, 0xFFC6017E],
    ),
    'winter-cool': (
      'Cool Winter',
      [0xFFC8102E, 0xFF1B3F8B, 0xFF00693E, 0xFFFFFFFF, 0xFFC6017E],
    ),
    'winter-deep': (
      'Deep Winter',
      [0xFF8B1E3F, 0xFF38184C, 0xFF0B3C49, 0xFFDDE2E5, 0xFF4A0E17],
    ),
    'winter-bright': (
      'Bright Winter',
      [0xFFE0115F, 0xFF0047AB, 0xFF00A86B, 0xFFFFFFFF, 0xFF8A2BE2],
    ),
  };

  static const clothes = [
    ('Tops', ['Graphic tees', 'Shirts', 'Hoodies', 'Knitwear', 'Crop tops']),
    (
      'Bottoms',
      ['Cargos', 'Baggy denim', 'Tailored trousers', 'Skirts', 'Shorts'],
    ),
    (
      'Layers',
      ['Bombers', 'Overcoats', 'Puffers', 'Leather jackets', 'Blazers'],
    ),
    ('Shoes', ['Sneakers', 'Boots', 'Loafers', 'Chunky soles', 'Sandals']),
  ];

  static const accessories = [
    'Chains',
    'Rings',
    'Caps',
    'Beanies',
    'Shades',
    'Watches',
    'Belts',
    'Bags',
    'Scarves',
    'Bracelets',
    'Earrings',
    'Gloves',
  ];

  /// Labels whose clothes are in Drip, for when `GET /meta` can't say.
  static const brands = [
    'Snitch',
    'Powerlook',
    'Urban Monkey',
    'Nobero',
    'Bluorng',
    'Almost Gods',
    'Huemn',
    'Six5Six',
    'Jaywalking',
    'NorBlackNorWhite',
    'Rare Rabbit',
    'The Bear House',
    'The Pant Project',
    'XYXX',
  ];

  static const brandLooks = <String, BrandLook>{
    'Nike': BrandLook(
      0xFFF36F21,
      0xFFFFFFFF,
      logo: 'assets/brands/nike.svg',
      ratio: 2.86,
    ),
    'Adidas': BrandLook(
      0xFFF4F4F2,
      0xFF111111,
      logo: 'assets/brands/adidas.svg',
      ratio: 1.59,
    ),
    'Zara': BrandLook(
      0xFF101010,
      0xFFF4F1EA,
      logo: 'assets/brands/zara.svg',
      ratio: 2.4,
    ),
    'H&M': BrandLook(
      0xFFE50010,
      0xFFFFFFFF,
      logo: 'assets/brands/hm.svg',
      ratio: 1.51,
    ),
    'Uniqlo': BrandLook(
      0xFFF4F4F2,
      0xFFE60012,
      logo: 'assets/brands/uniqlo.svg',
      ratio: 1,
    ),
    'Levi’s': BrandLook(
      0xFF24395C, // denim indigo
      0xFFF4F1EA,
      mark: 'LEVI’S',
      face: MarkFace.poster,
    ),
    'Puma': BrandLook(
      0xFF161616,
      0xFFFFFFFF,
      logo: 'assets/brands/puma.svg',
      ratio: 1.3,
    ),
    'New Balance': BrandLook(
      0xFF77797B, // the grey of the grey sneakers
      0xFFFFFFFF,
      logo: 'assets/brands/newbalance.svg',
      ratio: 2.08,
    ),
    'Bewakoof': BrandLook(
      0xFFFDD835,
      0xFF111111,
      mark: 'bewakoof',
      face: MarkFace.round,
    ),
    'Snitch': BrandLook(
      0xFFE9E2D6,
      0xFF111111,
      mark: 'SNITCH',
      face: MarkFace.spaced,
    ),
    'Fabindia': BrandLook(
      0xFFB5532A, // terracotta, for the handloom
      0xFFF6EBDD,
      mark: 'fabindia',
      face: MarkFace.light,
    ),
    'Powerlook': BrandLook(
      0xFF15161C,
      0xFFF4F1EA,
      mark: 'POWER\nLOOK',
      face: MarkFace.poster,
    ),
    'Urban Monkey': BrandLook(
      0xFFFFC629,
      0xFF15161C,
      mark: 'URBAN\nMONKEY',
      face: MarkFace.poster,
    ),
    'Nobero': BrandLook(
      0xFF24513A,
      0xFFF4F1EA,
      mark: 'nobero',
      face: MarkFace.round,
    ),
    'Bluorng': BrandLook(
      0xFFF2682A,
      0xFF101B4D,
      mark: 'BLUORNG',
      face: MarkFace.heavy,
    ),
    'Almost Gods': BrandLook(
      0xFFEDE6D8,
      0xFF15161C,
      mark: 'ALMOST\nGODS',
      face: MarkFace.spaced,
    ),
    'Huemn': BrandLook(
      0xFF2F4BD6,
      0xFFF4F1EA,
      mark: 'HUEMN',
      face: MarkFace.heavy,
    ),
    'Six5Six': BrandLook(
      0xFFD7FF3A,
      0xFF15161C,
      mark: '6 5 6',
      face: MarkFace.poster,
    ),
    'Jaywalking': BrandLook(
      0xFFF4F4F2,
      0xFF15161C,
      mark: 'jaywalking',
      face: MarkFace.heavy,
    ),
    'NorBlackNorWhite': BrandLook(
      0xFFE86AA6,
      0xFF1E1530,
      mark: 'nor black\nnor white',
      face: MarkFace.heavy,
    ),
    'Rare Rabbit': BrandLook(
      0xFF1C2A4A,
      0xFFE9DCC0,
      mark: 'RARE\nRABBIT',
      face: MarkFace.spaced,
    ),
    'The Bear House': BrandLook(
      0xFF6B4A32,
      0xFFF6EBDD,
      mark: 'the bear\nhouse',
      face: MarkFace.round,
    ),
    'The Pant Project': BrandLook(
      0xFFC2A882,
      0xFF2A2219,
      mark: 'the pant\nproject',
      face: MarkFace.light,
    ),
    'XYXX': BrandLook(
      0xFFE5E3DE,
      0xFFD4281F,
      mark: 'XYXX',
      face: MarkFace.poster,
    ),
    'Cord': BrandLook(
      0xFF9C6B4E,
      0xFFF6EBDD,
      mark: 'cord',
      face: MarkFace.light,
    ),
    'Offduty': BrandLook(
      0xFFF2C4CE,
      0xFF15161C,
      mark: 'offduty',
      face: MarkFace.round,
    ),
    // Store apps, on the same kind of tile.
    'Myntra': BrandLook(
      0xFFF13A72,
      0xFFFFFFFF,
      mark: 'myntra',
      face: MarkFace.heavy,
    ),
    'AJIO': BrandLook(
      0xFF2C4152,
      0xFFFFFFFF,
      mark: 'AJIO',
      face: MarkFace.spaced,
    ),
    'Amazon': BrandLook(
      0xFFFF9900,
      0xFF15161C,
      mark: 'amazon',
      face: MarkFace.heavy,
    ),
    'Tata CLiQ': BrandLook(
      0xFF15161C,
      0xFFF4F1EA,
      mark: 'TATA\nCLiQ',
      face: MarkFace.heavy,
    ),
    'Thrifted': BrandLook(
      0xFFC2A882, // Drip sand
      0xFF2A2219,
      mark: 'THRIFTED',
      face: MarkFace.tag,
    ),
    'Indie labels': BrandLook(
      0xFFB9A6E8, // Drip lilac
      0xFF1E1530,
      mark: 'indie\nlabels',
      face: MarkFace.heavy,
    ),
    'Sneaker drops': BrandLook(
      0xFFD7FF3A, // volt
      0xFF111111,
      mark: 'SNEAKER\nDROPS',
      face: MarkFace.poster,
    ),
  };

  /// Tiles for names without a [brandLooks] entry, so a new label from the
  /// server still looks like it belongs.
  static const _spareLooks = [
    BrandLook(0xFF24395C, 0xFFF4F1EA),
    BrandLook(0xFFE9E2D6, 0xFF15161C, face: MarkFace.spaced),
    BrandLook(0xFFB5532A, 0xFFF6EBDD, face: MarkFace.round),
    BrandLook(0xFF6B7048, 0xFFF4F1EA, face: MarkFace.poster),
    BrandLook(0xFFB9A6E8, 0xFF1E1530),
    BrandLook(0xFF15161C, 0xFFF4F1EA, face: MarkFace.light),
  ];

  static BrandLook lookFor(String name) {
    final known = brandLooks[name];
    if (known != null) return known;
    final n = name.codeUnits.fold<int>(0, (a, c) => a + c);
    return _spareLooks[n % _spareLooks.length];
  }

  static const spends = [
    SpendOption(1000, '₹1,000', 'and under'),
    SpendOption(2500, '₹2,500', 'or so'),
    SpendOption(5000, '₹5,000', 'if it’s good'),
    SpendOption(budgetMax, 'No limit', 'when it’s right'),
  ];

  static const fits = [
    FitOption('oversized', 'Oversized', 1),
    FitOption('regular', 'Regular', 0.78),
    FitOption('slim', 'Fitted', 0.58),
  ];

  static const topSizes = ['XS', 'S', 'M', 'L', 'XL', 'XXL', '3XL'];
  static final waists = [for (var w = 24; w <= 46; w += 2) w];
  static final shoes = [for (var s = 3; s <= 13; s++) s];

  static const budgetMin = 500;
  static const budgetMax = 15000;

  /// Perceived luminance 0–1 (for picking a readable tick colour).
  static double luminance(int hex) {
    final r = (hex >> 16) & 0xFF, g = (hex >> 8) & 0xFF, b = hex & 0xFF;
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255;
  }
}
