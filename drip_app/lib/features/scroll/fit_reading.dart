import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import '../studio/colour_theory.dart';

/// Why a fit works, read from its own pieces: the shapes, the colours, and
/// the piece of colour theory behind them.
///
/// Worked out on the phone from what each piece is and its measured colour,
/// so it's the same every time and never claims a fabric or a cut nobody
/// told us about (a cut is only named when the piece's own name has it).
class FitReading {
  const FitReading({
    required this.theory,
    required this.shape,
    required this.colours,
    required this.rule,
    required this.names,
    this.place,
  });

  /// The name of the idea: "Complementary", "Neutrals"…
  final String theory;

  /// Why the pieces work together.
  final String shape;

  /// Why these colours do.
  final String colours;

  /// What [theory] means, in a sentence.
  final String rule;

  /// Every colour the words name, to paint them in.
  final Map<String, Color> names;

  /// Where to wear it, in the server's words.
  final String? place;

  /// Null when there's too little to go on: fewer than two pieces of clothing
  /// with a known colour.
  static FitReading? of(Outfit fit) {
    final pieces = [for (final p in fit.pieces) ?_Piece.of(p, fit.palette)]
      ..sort((a, b) => a.rank.compareTo(b.rank));
    final clothes = [
      for (final p in pieces)
        if (!p.extra) p,
    ];
    if (clothes.length < 2) return null;
    final c = _colours(clothes, [
      for (final p in pieces)
        if (p.extra) p,
    ], fit.id);
    return FitReading(
      theory: c.theory,
      shape: _shape(fit, pieces),
      colours: c.why,
      rule: c.rule,
      names: {for (final p in pieces) p.colour: p.color},
      place: _place(fit.description),
    );
  }
}

/// "Good for a chai run.", from the end of the server's description.
String? _place(String? description) {
  final m = RegExp(
    r"((?:Good for|Made for|It'll do nicely for|We'd pick it for|Wear it to|"
    r'Save it for) .+)$',
  ).firstMatch(description?.trim() ?? '');
  return m?.group(1);
}

// ────────────────────────────────────────────────────────────────── pieces

class _Piece {
  const _Piece(
    this.slot,
    this.noun,
    this.many,
    this.colour,
    this.color,
    this.kind,
    this.cut,
    this.neutral,
  );
  final String slot;
  final String noun;

  /// "jeans are", "shirt is".
  final bool many;
  final String colour;
  final Color color;

  /// The server's subcategory ("jeans"), or empty.
  final String kind;

  /// 1 roomy, -1 close, 0 not said.
  final int cut;
  final bool neutral;

  bool get extra => slot == 'accessory';
  int get rank => const [
    'dress', 'top', 'bottom', 'outer', 'shoes', 'accessory', //
  ].indexOf(slot);

  double get hue => HSLColor.fromColor(color).hue;
  double get light => color.computeLuminance();

  String get full => '$colour $noun';
  String verb(String one, String several) => many ? several : one;

  static _Piece? of(OutfitPiece p, List<FitColour> palette) {
    final hex = p.hex;
    if (hex == null) return null;
    final slot = switch (p.slot.toLowerCase()) {
      'outerwear' => 'outer',
      'footwear' => 'shoes',
      final s => s,
    };
    final kind = p.subcategory ?? '';
    final noun = _nouns[kind] ?? _plain[slot];
    if (noun == null || !_ranked.contains(slot)) return null;
    final color = Color(0xFF000000 | hex);
    final named = NamedColour.of(color);
    // Denim goes with everything, whatever blue it measures.
    final denim = kind == 'jeans' && (named.hue > 195 && named.hue < 255);
    final colour = _name(color, named, palette);
    return _Piece(
      slot,
      noun.$1,
      noun.$2,
      colour,
      color,
      kind,
      _cut(p.name),
      denim || _calm.hasMatch(colour),
    );
  }

  /// The server's word for it when it has one ("burnt orange"), so the words
  /// and the swatches agree.
  static String _name(Color c, NamedColour named, List<FitColour> palette) {
    String? best;
    var near = 9.0;
    for (final e in palette) {
      final d = colourDistance(c, Color(e.hex));
      if (e.name.trim().isNotEmpty && d < near) {
        near = d;
        best = e.name.trim().toLowerCase();
      }
    }
    return best ?? named.name;
  }

  static int _cut(String name) {
    final n = name.toLowerCase();
    if (RegExp(
      r'\b(oversized?|baggy|wide[- ]?leg|wide|loose|boxy|relaxed|flared?|'
      r'slouchy|parachute|balloon)\b',
    ).hasMatch(n)) {
      return 1;
    }
    if (RegExp(r'\b(slim|skinny|fitted|tapered|bodycon)\b').hasMatch(n)) {
      return -1;
    }
    return 0;
  }
}

/// Colours people dress with as neutrals, by name: what the words call it is
/// what the reader sees.
final _calm = RegExp(
  r'\b(black|charcoal|gr[ae]y|white|off-white|ivory|cream|ecru|beige|sand|'
  r'stone|taupe|khaki|tan|camel|brown|chocolate|coffee|navy|silver)\b',
);

/// The brown half of them.
final _earth = RegExp(
  r'\b(cream|ecru|beige|sand|stone|taupe|khaki|tan|camel|brown|chocolate|'
  r'coffee)\b',
);

const _ranked = {'dress', 'top', 'bottom', 'outer', 'shoes', 'accessory'};

/// Subcategory → what people call it, and whether that's plural.
const _nouns = <String, (String, bool)>{
  'hoodie': ('hoodie', false),
  'sweatshirt': ('sweatshirt', false),
  'cardigan': ('cardigan', false),
  'sweater': ('knit', false),
  'polo': ('polo', false),
  'kurta': ('kurta', false),
  'jersey': ('jersey', false),
  'crop-top': ('crop top', false),
  'blouse': ('blouse', false),
  'tank': ('tank', false),
  'tee': ('tee', false),
  'shirt': ('shirt', false),
  'shorts': ('shorts', true),
  'skirt': ('skirt', false),
  'cargos': ('cargos', true),
  'joggers': ('joggers', true),
  'jeans': ('jeans', true),
  'chinos': ('chinos', true),
  'trousers': ('trousers', true),
  'bomber': ('bomber', false),
  'puffer': ('puffer', false),
  'varsity': ('varsity jacket', false),
  'blazer': ('blazer', false),
  'windbreaker': ('windbreaker', false),
  'gilet': ('gilet', false),
  'coat': ('coat', false),
  'overshirt': ('overshirt', false),
  'jacket': ('jacket', false),
  'jumpsuit': ('jumpsuit', false),
  'co-ord': ('co-ord set', false),
  'dress': ('dress', false),
  'heels': ('heels', true),
  'slides': ('slides', true),
  'clogs': ('clogs', true),
  'sandals': ('sandals', true),
  'flats': ('flats', true),
  'loafers': ('loafers', true),
  'formal-shoes': ('formal shoes', true),
  'boots': ('boots', true),
  'sneakers': ('sneakers', true),
  'bag': ('bag', false),
  'watch': ('watch', false),
  'headwear': ('cap', false),
  'belt': ('belt', false),
  'eyewear': ('shades', true),
};
const _plain = <String, (String, bool)>{
  'top': ('top', false),
  'bottom': ('bottoms', true),
  'outer': ('jacket', false),
  'dress': ('dress', false),
  'shoes': ('shoes', true),
  'accessory': ('extras', true),
};

const _smart = {
  'shirt', 'polo', 'blouse', 'blazer', 'coat', 'trousers', 'chinos', //
  'loafers', 'formal-shoes', 'heels', 'kurta',
};
const _easy = {
  'tee', 'hoodie', 'sweatshirt', 'jersey', 'tank', 'crop-top', 'jeans', //
  'cargos', 'joggers', 'shorts', 'sneakers', 'slides', 'clogs', 'varsity',
  'sweater', 'cardigan', 'sandals',
  'bomber', 'puffer', 'windbreaker',
};

String _cap(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String _and(Iterable<String> all) {
  final n = all.toSet().toList();
  if (n.length < 2) return n.join();
  return '${n.sublist(0, n.length - 1).join(', ')} and ${n.last}';
}

/// The same choice every time for the same fit.
T _pick<T>(List<T> list, String seed) {
  var h = 2166136261;
  for (final c in seed.codeUnits) {
    h = ((h ^ c) * 16777619) & 0x7fffffff;
  }
  return list[h % list.length];
}

// ─────────────────────────────────────────────────────────────────── shape

String _shape(Outfit fit, List<_Piece> all) {
  _Piece? find(String slot) {
    for (final p in all) {
      if (p.slot == slot) return p;
    }
    return null;
  }

  final top = find('top'),
      bottom = find('bottom'),
      outer = find('outer'),
      dress = find('dress'),
      shoes = find('shoes');
  final out = <String>[];

  // Proportion, only where a piece's own name says how it's cut.
  if (top != null && bottom != null && (top.cut != 0 || bottom.cut != 0)) {
    final t = top.noun, b = bottom.noun;
    out.add(switch ((top.cut, bottom.cut)) {
      (1, 1) =>
        'The $t and the $b are both cut roomy, so the volume looks meant '
            'instead of accidental.',
      (1, -1) =>
        'A roomy $t over slim $b keeps the weight up top and the leg clean.',
      (-1, 1) =>
        'A close-fitting $t over roomy $b: one side fitted, one side loose, '
            "which is the easiest way to get proportions right.",
      (-1, -1) =>
        'The $t and the $b both sit close, so the whole fit reads as one '
            'clean line.',
      (1, _) => 'The roomy $t brings the shape, and the $b let it.',
      (-1, _) => 'The slim $t keeps the top half neat, so the $b can relax.',
      (_, 1) => 'The room is in the leg, so the $t can stay simple.',
      _ => 'Slim $b keep the bottom half sharp, whatever the $t is doing.',
    });
  } else if (dress != null) {
    out.add(
      'The ${dress.noun} is the whole outfit, so everything else only has to '
      'stay out of its way.',
    );
  }

  if (outer != null) {
    final under = top ?? dress;
    out.add(
      under == null
          ? 'The ${outer.noun} gives it shape.'
          : 'The ${outer.noun} over the ${under.noun} adds a layer, and that '
                'depth is what makes it look put together.',
    );
  }

  // Dressed up against dressed down.
  final wear = [?top, ?dress, ?bottom, ?outer, ?shoes];
  List<_Piece> of(Set<String> kinds) => [
    for (final p in wear)
      if (kinds.contains(p.kind)) p,
  ];
  final smart = of(_smart), easy = of(_easy);
  String the(List<_Piece> l) => _and(l.map((p) => p.noun));
  bool several(List<_Piece> l) => l.length > 1 || l.first.many;
  if (out.length < 2 && smart.isNotEmpty && easy.isNotEmpty) {
    final up = several(smart) ? 'dress' : 'dresses';
    final down = several(easy) ? 'bring' : 'brings';
    out.add(
      _pick([
        'The ${the(smart)} $up it up and the ${the(easy)} $down it back '
            'down, so it never looks like you tried too hard.',
        "It's part smart (${the(smart)}) and part easy (${the(easy)}), which "
            'is why it can go almost anywhere.',
        'The ${the(easy)} ${several(easy) ? 'keep' : 'keeps'} the '
            '${the(smart)} from feeling like office wear.',
      ], fit.id),
    );
  } else if (out.length < 2 && easy.length > 1 && smart.isEmpty) {
    final all = easy.length == 2 ? 'both' : 'all';
    out.add(
      _pick([
        'The ${the(easy)} are $all at the same relaxed level, so nothing '
            'looks like it came from another outfit.',
        'The ${the(easy)} speak the same language: comfortable, and not '
            'trying to be anything else.',
        "There's nothing dressy fighting with the ${the(easy)}, so it stays "
            'easy from top to bottom.',
      ], fit.id),
    );
  } else if (out.length < 2 && smart.length > 1) {
    out.add(
      'The ${the(smart)} are dressed to the same level, so it holds together '
      'as one look.',
    );
  }
  if (out.isEmpty) {
    out.add('Every piece has one job here, and none of them doubles up.');
  }
  return out.join(' ');
}

// ───────────────────────────────────────────────────────────────── colours

/// The contrast at which light and dark read as two things.
const _clear = 2.6;

typedef _Read = ({String theory, String why, String rule});

double _gap(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

_Read _colours(List<_Piece> clothes, List<_Piece> extras, String id) {
  final loud = [
    for (final p in clothes)
      if (!p.neutral) p,
  ];
  final quiet = [
    for (final p in clothes)
      if (p.neutral) p,
  ];
  final byLight = [...clothes]..sort((a, b) => a.light.compareTo(b.light));
  // Light against dark, as a contrast ratio: what the eye reads first. The
  // clothes before the shoes, when they have it between them.
  double ratio(_Piece a, _Piece b) => (b.light + 0.05) / (a.light + 0.05);
  var dark = byLight.first, pale = byLight.last;
  final worn = [
    for (final p in byLight)
      if (p.slot != 'shoes') p,
  ];
  if (worn.length > 1 && ratio(worn.first, worn.last) >= _clear) {
    (dark, pale) = (worn.first, worn.last);
  }
  final contrast = ratio(dark, pale);
  final quietNames = _and(quiet.map((p) => p.colour));
  final stay = quiet.map((p) => p.colour).toSet().length > 1 ? 'stay' : 'stays';

  // One loud extra on an otherwise quiet fit.
  _Piece? pop;
  for (final e in extras) {
    if (!e.neutral && e.kind != 'eyewear') {
      pop = e;
      break;
    }
  }

  if (loud.isEmpty) {
    final names = {for (final p in clothes) p.colour};
    if (pop != null) {
      return (
        theory: 'One accent on neutrals',
        why:
            '${_cap(_and(names))} ${names.length == 1 ? 'has' : 'have'} no '
            'strong colour to argue with, so the ${pop.full} can be the one '
            'bright thing and still look planned.',
        rule:
            'Keep most of a fit neutral and spend the colour in one small '
            'place. The eye goes straight to it.',
      );
    }
    if (names.length == 1) {
      return (
        theory: 'Monochrome',
        why:
            "It's ${names.first} from top to bottom. With no colour change to "
            'stop at, the eye runs straight down, which makes the whole fit '
            'look longer and cleaner.',
        rule:
            'One colour head to toe. The interest comes from the shapes and '
            'the textures.',
      );
    }
    final all = _and(names);
    final step = contrast >= _clear;
    if (names.every(_earth.hasMatch)) {
      return (
        theory: 'Earth tones',
        why:
            '${_cap(all)} all come from the same warm, brown side of the '
            'wheel, the way sand, wood and leather do. '
            '${step ? 'The ${pale.full} next to the ${dark.full} gives it '
                      'enough light and dark to have shape.' : 'They sit '
                      'close together, so the fit reads as one piece.'}',
        rule:
            'Browns, creams and tans share a warm base, so they mix without '
            'thinking about it.',
      );
    }
    if (step) {
      return (
        theory: 'Light on dark',
        why: _pick([
          '${_cap(all)} are all neutrals, so nothing can clash. The '
              '${pale.full} against the ${dark.full} is what gives it shape.',
          'The contrast here is light and dark, not colour: the ${pale.full} '
              'stands out against the ${dark.full}, and the rest of it stays '
              'neutral.',
          "The ${pale.full} catches the eye first because it's next to the "
              '${dark.full}. ${_cap(all)} are neutrals, so they never '
              'argue.',
        ], id),
        rule:
            "Neutrals don't pull towards any side of the colour wheel, so they "
            'go together. The difference in lightness does the work a bright '
            'colour would.',
      );
    }
    return (
      theory: 'Tonal neutrals',
      why:
          '${_cap(all)} are close in depth and none of them is a strong '
          'colour, so they melt into each other and the fit reads as one '
          'piece.',
      rule:
          'Neutrals a step or two apart in depth. Quiet, and hard to get '
          'wrong.',
    );
  }

  // Colours of one family count once.
  final families = <_Piece>[];
  for (final p in loud) {
    if (families.every((f) => _gap(f.hue, p.hue) > 24)) families.add(p);
  }

  if (families.length == 1) {
    final star = families.first;
    // Blue denim counts when the colour is a blue too.
    final other = [
      for (final p in [...loud, ...quiet])
        if (p != star &&
            !_calm.hasMatch(p.colour) &&
            _gap(p.hue, star.hue) <= 35)
          p,
    ].firstOrNull;
    if (other != null) {
      final rest = [
        for (final p in quiet)
          if (p != other) p.colour,
      ];
      final restNames = _and(rest);
      final hold = rest.toSet().length > 1 ? 'stay' : 'stays';
      return (
        theory: 'Monochromatic',
        why:
            'The ${star.full} and the ${other.full} are the same colour '
            'family, so one picks up the other and it looks matched on '
            'purpose.'
            '${rest.isEmpty ? '' : ' ${_cap(restNames)} $hold quiet '
                      'around them.'}',
        rule:
            'One colour family in different depths. It always looks meant, '
            'because every piece belongs to the same hue.',
      );
    }
    return (
      theory: 'One colour on neutrals',
      why: _pick([
        'The ${star.full} ${star.verb('is', 'are')} the only real colour '
            'here. ${_cap(quietNames)} $stay quiet beside '
            '${star.many ? 'them' : 'it'}, so the colour lands without the '
            'fit getting loud.',
        'Your eye goes to the ${star.full} first, because '
            '$quietNames ${stay == 'stay' ? 'give' : 'gives'} it nothing '
            'else to look at.',
        '${_cap(quietNames)} ${stay == 'stay' ? 'are' : 'is'} the calm '
            'background, and the ${star.full} '
            '${star.verb('gets', 'get')} to be the point of the fit.',
        'Take away the ${star.full} and this is a plain $quietNames outfit. '
            'One piece of colour is all it took.',
      ], id),
      rule:
          'A strong colour needs somewhere calm to sit. One of it, neutrals '
          'for the rest.',
    );
  }

  if (families.length == 2) {
    final a = families[0], b = families[1];
    final gap = _gap(a.hue, b.hue);
    final held = quiet.isEmpty
        ? ''
        : ' ${_cap(quietNames)} $stay between them and '
              '${stay == 'stay' ? 'keep' : 'keeps'} it calm.';
    if (gap <= 62) {
      return (
        theory: 'Analogous',
        why:
            'The ${a.full} and the ${b.full} sit side by side on the colour '
            'wheel, so one slides into the other with no hard edge.$held',
        rule:
            'Colours next to each other on the wheel share a bit of the same '
            'hue, which is why they always get along.',
      );
    }
    if (gap >= 142) {
      return (
        theory: 'Complementary',
        why:
            'The ${a.full} and the ${b.full} come from opposite sides of the '
            'colour wheel, so each one makes the other look richer.$held',
        rule:
            'Opposite colours give the strongest contrast there is. It works '
            'best when one leads and the other supports.',
      );
    }
    final soft = [a, b].where((p) => _soft(p.color)).firstOrNull;
    return (
      theory: 'Contrasting hues',
      why:
          'The ${a.full} and the ${b.full} are well apart on the colour wheel, '
          'so you see two clear colours.'
          '${soft != null ? ' The ${soft.noun} '
                    '${soft.verb('is', 'are')} muted, which stops them '
                    'fighting.' : ''}$held',
      rule:
          'Two colours that neither match nor oppose each other. They work '
          'when one is softer, or a neutral sits between them.',
    );
  }

  final lead = families.take(3).toList();
  final gaps = [
    _gap(lead[0].hue, lead[1].hue),
    _gap(lead[1].hue, lead[2].hue),
    _gap(lead[0].hue, lead[2].hue),
  ];
  final list = _and(lead.map((p) => p.full));
  if (gaps.reduce(math.min) >= 85) {
    return (
      theory: 'Triadic',
      why:
          'The $list are spread evenly round the colour wheel, so the fit is '
          'colourful but no single piece takes over.',
      rule:
          'Three colours about a third of the wheel apart. Lively, and still '
          'balanced.',
    );
  }
  return (
    theory: 'Colour blocking',
    why:
        'The $list are each one clear block of colour. Nothing is half and '
        'half, so it looks like a decision.',
    rule:
        'Solid colours placed next to each other on purpose, each keeping to '
        'its own piece.',
  );
}

/// Greyed, dusty or very pale: a colour that won't shout.
bool _soft(Color c) {
  final h = HSLColor.fromColor(c);
  return h.saturation * (1 - (2 * h.lightness - 1).abs()) < 0.3;
}
