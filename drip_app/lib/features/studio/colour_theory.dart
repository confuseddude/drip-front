import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// How clothes' colours work together, worked out on the phone: no model, no
/// network. A colour is read the way people dress with it (navy, denim, tan
/// and brown count as neutrals), then the fit's hues are compared on the
/// colour wheel.

/// A colour as someone would name it.
class NamedColour {
  const NamedColour(this.color, this.name, {required this.neutral});
  final Color color;
  final String name;

  /// Goes with nearly anything.
  final bool neutral;

  double get hue => HSLColor.fromColor(color).hue;

  factory NamedColour.of(Color c) {
    final hsl = HSLColor.fromColor(c);
    final h = hsl.hue, l = hsl.lightness;
    // How strong it looks: HSL saturation alone overrates very dark and very
    // light colours.
    final chroma = hsl.saturation * (1 - (2 * l - 1).abs());
    NamedColour n(String name) => NamedColour(c, name, neutral: true);
    NamedColour hued(String name) => NamedColour(c, name, neutral: false);

    if (l < 0.11) return n('black');
    if (l > 0.93) return n('white');
    if (chroma < 0.075) {
      // Barely any colour: warm greys near white read as cream.
      if (l > 0.8) {
        return n(h > 20 && h < 75 && chroma > 0.02 ? 'cream' : 'off-white');
      }
      if (l < 0.28) return n('charcoal');
      return n('grey');
    }
    if (h >= 18 && h < 65 && l > 0.78) return n('cream');
    if (h >= 18 && h < 52 && chroma < 0.36) {
      if (l > 0.6) return n('beige');
      if (l > 0.42) return n('tan');
      return n('brown');
    }
    if (h >= 10 && h < 40 && l < 0.27) return n('brown');
    if (h >= 200 && h < 255 && l < 0.27) return n('navy');
    if (h >= 195 && h < 235 && chroma < 0.32) return n('denim blue');
    if (h >= 45 && h < 100 && l < 0.5 && chroma < 0.42) return hued('olive');

    if (h < 12 || h >= 346) {
      if (l < 0.33) return hued('maroon');
      return hued(l > 0.7 ? 'pink' : 'red');
    }
    if (h < 42) {
      return hued(
        l > 0.7
            ? 'peach'
            : l < 0.42
            ? 'rust'
            : 'orange',
      );
    }
    if (h < 68) return hued(l < 0.5 ? 'mustard' : 'yellow');
    if (h < 165) {
      return hued(
        l > 0.7
            ? 'mint'
            : l < 0.3
            ? 'forest green'
            : 'green',
      );
    }
    if (h < 196) return hued('teal');
    if (h < 255) return hued(l > 0.7 ? 'sky blue' : 'blue');
    if (h < 292) return hued(l > 0.7 ? 'lilac' : 'purple');
    return hued(
      l > 0.7
          ? 'pink'
          : l < 0.4 || chroma < 0.35
          ? 'plum'
          : 'magenta',
    );
  }
}

/// A colour word in a piece's name or tag ("Olive cargo trousers") as a
/// colour. Null when there isn't one.
Color? colourFromWords(String text) {
  final words = text.toLowerCase();
  (int, Color)? best;
  for (final e in _words.entries) {
    final at = RegExp('\\b${e.key}\\b').firstMatch(words)?.start;
    if (at != null && (best == null || at < best.$1)) best = (at, e.value);
  }
  return best?.$2;
}

const _words = <String, Color>{
  'black': Color(0xFF15151A),
  'white': Color(0xFFF7F7F5),
  'off-white': Color(0xFFEFEBE1),
  'cream': Color(0xFFEBE1CB),
  'ivory': Color(0xFFEFE8D6),
  'beige': Color(0xFFD3C1A3),
  'sand': Color(0xFFD0BC98),
  'tan': Color(0xFFB08B5E),
  'khaki': Color(0xFFA8976A),
  'brown': Color(0xFF6B4A30),
  'chocolate': Color(0xFF4B3022),
  'grey': Color(0xFF8D8F94),
  'gray': Color(0xFF8D8F94),
  'charcoal': Color(0xFF3A3C42),
  'silver': Color(0xFFBFC2C7),
  'navy': Color(0xFF1B2744),
  'blue': Color(0xFF2F5FB3),
  'indigo': Color(0xFF2C3A6B),
  'denim': Color(0xFF55708F),
  'teal': Color(0xFF1F7A78),
  'green': Color(0xFF2F7A45),
  'olive': Color(0xFF656B3A),
  'mint': Color(0xFFA9DCC0),
  'yellow': Color(0xFFE9C83C),
  'mustard': Color(0xFFC1922B),
  'gold': Color(0xFFC5A04A),
  'orange': Color(0xFFE0762A),
  'rust': Color(0xFFA64F27),
  'peach': Color(0xFFF2BFA0),
  'red': Color(0xFFC62B2B),
  'maroon': Color(0xFF6B1F2A),
  'burgundy': Color(0xFF6B1F2A),
  'wine': Color(0xFF651F31),
  'pink': Color(0xFFE79AB6),
  'purple': Color(0xFF6D4699),
  'lilac': Color(0xFFC3ADDD),
  'lavender': Color(0xFFC3B3E0),
};

enum Harmony {
  /// Fewer than two pieces with a colour.
  tooSoon,
  neutrals,
  oneColour,
  tonal,
  neighbours,
  opposites,
  busy,
  clash,
}

/// What a fit's colours are doing.
class ColourRead {
  const ColourRead(this.harmony, this.line, this.why, this.score);
  final Harmony harmony;

  /// Short: sits under the canvas.
  final String line;

  /// The reason, and what to do about it.
  final String why;

  /// For ranking pieces only; never shown.
  final double score;

  bool get works => harmony != Harmony.busy && harmony != Harmony.clash;
}

double _hueGap(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

String _list(Iterable<String> names) {
  final n = names.toSet().toList();
  if (n.isEmpty) return '';
  if (n.length == 1) return n.first;
  return '${n.sublist(0, n.length - 1).join(', ')} and ${n.last}';
}

String _cap(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Reads [colours] (one per piece on the canvas).
ColourRead readColours(List<Color> colours) {
  final all = [for (final c in colours) NamedColour.of(c)];
  if (all.length < 2) {
    return const ColourRead(
      Harmony.tooSoon,
      'Add two pieces to see how the colours sit',
      'Colour theory needs at least two pieces to compare.',
      0.6,
    );
  }
  final loud = [
    for (final c in all)
      if (!c.neutral) c,
  ];
  final quiet = [
    for (final c in all)
      if (c.neutral) c,
  ];
  final lights = [for (final c in colours) c.computeLuminance()];
  final contrast = lights.reduce(math.max) - lights.reduce(math.min);

  if (loud.isEmpty) {
    final names = quiet.map((c) => c.name).toSet();
    if (names.length == 1) {
      return ColourRead(
        Harmony.neutrals,
        'All ${names.first}',
        'One colour head to toe is a look on its own. Mix the textures so it '
            "doesn't go flat, or let the shoes break it.",
        0.8,
      );
    }
    return ColourRead(
      Harmony.neutrals,
      '${_cap(_list(names.take(3)))}: all neutrals',
      contrast < 0.12
          ? 'Safe, and a bit samey: everything is about as dark as everything '
                'else. One lighter piece, or one real colour, wakes it up.'
          : 'Neutrals go with each other every time, and the light against '
                'dark gives it shape. Room for one loud extra if you want it.',
      contrast < 0.12 ? 0.7 : 0.85,
    );
  }

  // Loud colours of the same family count once.
  final families = <NamedColour>[];
  for (final c in loud) {
    if (families.every((f) => _hueGap(f.hue, c.hue) > 24)) families.add(c);
  }
  final names = _list(families.map((c) => c.name));

  if (families.length == 1) {
    if (quiet.isEmpty) {
      return ColourRead(
        Harmony.tonal,
        'Shades of ${families.first.name}',
        'Different depths of one colour always look meant. Keep a clear step '
            'between light and dark so the pieces stay separate.',
        0.88,
      );
    }
    return ColourRead(
      Harmony.oneColour,
      '${_cap(families.first.name)} does the talking',
      '${_cap(_list(quiet.map((c) => c.name)))} '
          '${quiet.map((c) => c.name).toSet().length == 1 ? 'stays' : 'stay'} '
          'out of its way. One colour on neutrals is the easiest fit to get '
          'right.',
      0.92,
    );
  }
  if (families.length > 2) {
    return ColourRead(
      Harmony.busy,
      '${_cap(names)} at once',
      'That many strong colours fight for attention. Swap one for black, '
          'white, denim or beige and the rest will land.',
      0.35,
    );
  }
  final gap = _hueGap(families[0].hue, families[1].hue);
  if (gap <= 62) {
    return ColourRead(
      Harmony.neighbours,
      '${_cap(names)} blend',
      "They sit next to each other on the colour wheel, so they're easy on "
          'the eye. ${quiet.isEmpty ? 'A neutral would ground them.' : 'The neutrals hold it together.'}',
      0.86,
    );
  }
  if (gap >= 142) {
    return ColourRead(
      Harmony.opposites,
      '${_cap(names)} pop',
      "They're opposites on the colour wheel, so each makes the other look "
          'brighter. Let one be the big piece and the other the small one.',
      quiet.isEmpty ? 0.72 : 0.84,
    );
  }
  return ColourRead(
    Harmony.clash,
    '${_cap(names)} pull apart',
    "Not close enough to blend, not far enough to pop. If it's on purpose, "
        'own it. If not, trade one for a neutral.',
    0.4,
  );
}

/// How well [c] would join [worn], 0–1.
double joins(Color c, List<Color> worn) =>
    worn.isEmpty ? 0.7 : readColours([...worn, c]).score;

(double, double, double) _lab(Color c) {
  double lin(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  double f(double t) =>
      t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
  final x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047);
  final y = f(0.2126 * r + 0.7152 * g + 0.0722 * b);
  final z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883);
  return (116 * y - 16, 500 * (x - y), 200 * (y - z));
}

/// How different two colours look (CIE76): under about 25 is "close".
double colourDistance(Color a, Color b) {
  final (l1, a1, b1) = _lab(a);
  final (l2, a2, b2) = _lab(b);
  return math.sqrt(
    math.pow(l1 - l2, 2) + math.pow(a1 - a2, 2) + math.pow(b1 - b2, 2),
  );
}

/// Whether [c] is one of the wearer's colours, or close to one.
bool suits(Color c, List<Color> mine) =>
    mine.any((m) => colourDistance(c, m) < 26);

/// How well [c] suits both the fit and the wearer, 0–1, for ordering pieces.
double fitness(
  Color c, {
  required List<Color> worn,
  List<Color> mine = const [],
}) {
  final j = joins(c, worn);
  if (mine.isEmpty) return j;
  final near = mine.map((m) => colourDistance(c, m)).reduce(math.min);
  return j * 0.6 + (1 - (near / 80).clamp(0.0, 1.0)) * 0.4;
}

/// Which of the wearer's colours to look for next: the ones that join
/// [worn], best first, no two alike.
List<Color> coloursToTry(
  List<Color> worn, {
  List<Color> mine = const [],
  int limit = 5,
}) {
  final pool = mine.isEmpty ? _safe : mine;
  final ranked = [...pool]
    ..sort((a, b) => joins(b, worn).compareTo(joins(a, worn)));
  final out = <Color>[];
  for (final c in ranked) {
    if (out.length == limit) break;
    if (joins(c, worn) < 0.6) continue;
    if (worn.any((w) => colourDistance(w, c) < 14)) continue;
    if (out.any((o) => colourDistance(o, c) < 18)) continue;
    out.add(c);
  }
  return out;
}

const _safe = [
  Color(0xFFF1ECE0),
  Color(0xFF1B2744),
  Color(0xFFB08B5E),
  Color(0xFF656B3A),
  Color(0xFF55708F),
  Color(0xFF6B1F2A),
  Color(0xFF15151A),
];

/// Which piece is holding the fit back: taking it off helps the most. Null
/// when nothing does.
int? weakest(List<Color> worn) {
  if (worn.length < 3) return null;
  final now = readColours(worn);
  if (now.works) return null;
  int? at;
  var best = now.score + 0.1;
  for (var i = 0; i < worn.length; i++) {
    final s = readColours([...worn]..removeAt(i)).score;
    if (s > best) {
      best = s;
      at = i;
    }
  }
  return at;
}
