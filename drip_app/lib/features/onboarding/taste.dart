import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/drip_image.dart';
import '../../data/models/outfit.dart';
import '../home/occasions.dart';
import '../session/session_controller.dart';
import 'onboarding_data.dart';

/// "a", "a and b", "a, b and c" (and "a, b and 2 more").
String listed(List<String> items, {int max = 2}) {
  if (items.isEmpty) return '';
  if (items.length == 1) return items.single;
  if (items.length <= max) {
    return '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';
  }
  return '${items.take(max).join(', ')} and ${items.length - max} more';
}

/// [items] as they'd sit mid-sentence: "streetwear", but still "Y2K" and
/// "Desi fusion".
List<String> midSentence(Iterable<String> items) => [
  for (final i in items)
    if (i == 'Y2K' || i.startsWith('Desi')) i else i.toLowerCase(),
];

String capitalised(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// What the user has told us so far, as one line that grows with each answer:
/// "Streetwear and vintage, in black and olive, for concerts". Null before
/// there's anything to say.
String? tasteLine(OnboardingState p) {
  final styles = midSentence(OnboardingData.styleLabels(p.moodIds, p.genres));
  final colours = [
    for (final c in OnboardingData.colours)
      if (p.paletteIds.contains(c.id)) c.name.toLowerCase(),
    for (final c in p.customColours)
      if (p.paletteIds.contains(c.id)) c.name.toLowerCase(),
  ];
  final occasions = [
    for (final o in Occasions.all)
      if (p.occasions.contains(o.id)) o.label.toLowerCase(),
  ];
  final who = switch (p.gender) {
    'female' => 'Women’s fits',
    'male' => 'Men’s fits',
    'unspecified' => 'Every kind of fit',
    _ => null,
  };
  final parts = [
    if (styles.isNotEmpty) listed(styles) else ?who,
    if (colours.isNotEmpty) 'in ${listed(colours)}',
    if (occasions.isNotEmpty) 'for ${listed(occasions)}',
  ];
  if (parts.isEmpty) return null;
  return capitalised(parts.join(', '));
}

/// Why this fit came up, from what's true of both the fit and the user. Null
/// when nothing they said explains it: no made-up reasons.
String? whyThisFit(Outfit o, OnboardingState p) {
  final reasons = <String>[];
  final wanted = {for (final b in p.brands) b.toLowerCase()};
  for (final piece in o.pieces) {
    if (wanted.contains(piece.brand.toLowerCase())) {
      reasons.add('${piece.brand} is in it');
      break;
    }
  }
  final loved = [
    for (final c in OnboardingData.colours)
      if (p.paletteIds.contains(c.id)) c,
  ];
  for (final c in loved) {
    if (o.palette.any((f) => _near(f.hex, c.hex))) {
      reasons.add('in your ${c.name.toLowerCase()}');
      break;
    }
  }
  for (final occasion in Occasions.all) {
    if (p.occasions.contains(occasion.id) && occasion.suits(o)) {
      reasons.add('good for ${occasion.label.toLowerCase()}');
      break;
    }
  }
  if (p.budgetSet && o.budgetBand == 'in') reasons.add('inside your budget');
  if (reasons.isEmpty) return null;
  return capitalised(reasons.take(2).join(', '));
}

bool _near(int a, int b) {
  int d(int shift) => ((a >> shift) & 0xFF) - ((b >> shift) & 0xFF);
  final r = d(16), g = d(8), bl = d(0);
  return r * r + g * g + bl * bl < 60 * 60;
}

/// One of the bundled photos and who it's for.
class MoodPhoto {
  const MoodPhoto(
    this.name, {
    required this.woman,
    this.styles = const {},
    this.colours = const {},
  });
  final String name;

  /// Null when there's more than one person in it.
  final bool? woman;
  final Set<String> styles;
  final Set<String> colours;

  String get image => 'assets/onboarding/$name.webp';
}

abstract final class MoodPhotos {
  static const all = [
    MoodPhoto(
      'fit-01',
      woman: true,
      styles: {'y2k', 'streetwear', 'vintage'},
      colours: {'burnt', 'cyan', 'cream'},
    ),
    MoodPhoto(
      'fit-12',
      woman: false,
      styles: {'athleisure', 'streetwear'},
      colours: {'burnt', 'jet', 'cream'},
    ),
    MoodPhoto(
      'fit-08',
      woman: false,
      styles: {'streetwear', 'vintage', 'minimal'},
      colours: {'cream', 'cyan', 'sand'},
    ),
    MoodPhoto(
      'fit-07',
      woman: true,
      styles: {'vintage', 'grunge', 'indo-western'},
      colours: {'jet', 'sand', 'cream'},
    ),
    MoodPhoto(
      'fit-02',
      woman: false,
      styles: {'vintage', 'y2k', 'preppy'},
      colours: {'red', 'cobalt'},
    ),
    MoodPhoto(
      'fit-03',
      woman: true,
      styles: {'minimal', 'preppy'},
      colours: {'jet', 'cream'},
    ),
    MoodPhoto(
      'fit-04',
      woman: false,
      styles: {'indo-western', 'minimal'},
      colours: {'cream', 'sand', 'cobalt'},
    ),
    MoodPhoto(
      'fit-05',
      woman: true,
      styles: {'grunge', 'y2k'},
      colours: {'sand', 'forest', 'jet'},
    ),
    MoodPhoto(
      'fit-06',
      woman: false,
      styles: {'minimal', 'techwear', 'streetwear'},
      colours: {'jet', 'olive'},
    ),
    MoodPhoto(
      'fit-09',
      woman: true,
      styles: {'grunge', 'techwear', 'streetwear'},
      colours: {'jet', 'cyan', 'forest'},
    ),
    MoodPhoto(
      'fit-10',
      woman: false,
      styles: {'streetwear', 'techwear', 'grunge'},
      colours: {'jet'},
    ),
    MoodPhoto(
      'fit-11',
      woman: true,
      styles: {'preppy', 'vintage'},
      colours: {'sand', 'cobalt', 'cream'},
    ),
    MoodPhoto(
      'style-indo-western',
      woman: true,
      styles: {'indo-western'},
      colours: {'red', 'cream'},
    ),
    MoodPhoto(
      'style-athleisure',
      woman: true,
      styles: {'athleisure'},
      colours: {'lilac', 'plum'},
    ),
    MoodPhoto(
      'style-streetwear',
      woman: false,
      styles: {'streetwear', 'athleisure'},
      colours: {'burnt', 'jet'},
    ),
    MoodPhoto(
      'style-minimal',
      woman: true,
      styles: {'minimal'},
      colours: {'cream', 'sand'},
    ),
    MoodPhoto(
      'style-y2k',
      woman: true,
      styles: {'y2k'},
      colours: {'blush', 'cyan', 'red'},
    ),
  ];

  /// The [n] photos closest to what's been picked, closest first.
  static List<MoodPhoto> forPicks(OnboardingState p, {int n = 3}) {
    final styles = {
      ...p.moodIds,
      for (final s in OnboardingData.styles)
        if (s.genre != null && p.genres.contains(s.genre)) s.id,
    };
    int score(MoodPhoto m) {
      var s = 0;
      if (p.gender == 'female' && m.woman == true) s += 6;
      if (p.gender == 'male' && m.woman == false) s += 6;
      s += 3 * m.styles.intersection(styles).length.clamp(0, 2);
      s += 2 * m.colours.intersection(p.paletteIds).length.clamp(0, 2);
      s -= 4 * m.colours.intersection(p.avoidIds).length;
      return s;
    }

    final ranked = [...all.indexed]
      ..sort((a, b) {
        final d = score(b.$2) - score(a.$2);
        return d != 0 ? d : a.$1 - b.$1;
      });
    return [for (final (_, m) in ranked.take(n)) m];
  }
}

/// The running total: three photos that change as the user picks, and the
/// line that says what they've built. It sits above the button on every
/// question, so each answer is seen to do something.
class TasteStrip extends StatelessWidget {
  const TasteStrip({super.key, required this.picks});
  final OnboardingState picks;

  @override
  Widget build(BuildContext context) {
    final line = tasteLine(picks);
    final photos = MoodPhotos.forPicks(picks);
    final d = Motion.dur(context, Motion.content);
    // A reminder, not the question: it stays small so the answers have room.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: AnimatedSize(
        duration: d,
        curve: Motion.out,
        alignment: Alignment.bottomCenter,
        child: line == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      height: 50,
                      child: Stack(
                        children: [
                          for (final (i, m) in photos.indexed.toList().reversed)
                            Positioned(
                              left: i * 23.0,
                              child: AnimatedSwitcher(
                                duration: d,
                                child: _Mini(m, key: ValueKey(m.name)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: AnimatedSwitcher(
                          duration: d,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          child: Text(
                            line,
                            key: ValueKey(line),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.manrope(
                              14,
                              weight: FontWeight.w600,
                              lineHeight: 19,
                            ),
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

class _Mini extends StatelessWidget {
  const _Mini(this.photo, {super.key});
  final MoodPhoto photo;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 50,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: AppColors.base,
      borderRadius: BorderRadius.circular(9),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: DripImage(photo.image, logicalWidth: 60),
    ),
  );
}
