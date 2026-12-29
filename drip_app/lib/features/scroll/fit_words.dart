import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/contrast.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';
import 'fit_reading.dart';

/// A fit in words: the server's sentence or two, with the fit's own colours
/// painted into it wherever it names them.
class FitWords {
  const FitWords(this.fit);
  final Outfit fit;

  /// The creator's own line on theirs, else the description, else what an
  /// older server knew about the colours.
  String get plain {
    for (final s in [
      if (fit.creator != null) fit.caption,
      fit.description,
      fit.colourStory,
    ]) {
      final t = s?.trim() ?? '';
      if (t.isNotEmpty && t != fit.title) return t;
    }
    return '';
  }

  bool get hasWords => plain.isNotEmpty;

  /// "Casual, summer. Drip rate 92."
  String get facts {
    final tags = fit.tags.take(3).join(', ');
    return [
      if (tags.isNotEmpty)
        '${tags[0].toUpperCase()}${tags.substring(1).toLowerCase()}.',
      if (fit.rate > 0) 'Drip rate ${fit.rate}.',
    ].join(' ');
  }

  /// [plain] on [ground], its colour words painted.
  TextSpan painted(Color ground, TextStyle base) => paint(plain, ground, base);

  /// [text] on [ground]: each of the fit's colours it names (and any in
  /// [also]) is set in that colour, lightened only as far as it takes to read
  /// (4.5:1).
  TextSpan paint(
    String text,
    Color ground,
    TextStyle base, {
    Map<String, Color> also = const {},
  }) {
    final names = {
      ...also,
      for (final c in fit.palette)
        if (c.name.trim().isNotEmpty) c.name.trim().toLowerCase(): Color(c.hex),
    };
    if (names.isEmpty) return TextSpan(text: text, style: base);
    // Longest first, so "navy blue" isn't read as "navy".
    final ordered = names.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final find = RegExp(
      r'\b(' + ordered.map(RegExp.escape).join('|') + r')\b',
      caseSensitive: false,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final m in find.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(
        TextSpan(
          text: m[0],
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: ensureContrast(
              names[m[0]!.toLowerCase()]!,
              ground,
              minRatio: 4.5,
            ),
          ),
        ),
      );
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: base, children: spans);
  }
}

/// Why a fit works, spelled out: the pieces, the colours, and the colour
/// theory by name. Colours are painted as the words name them.
class FitWhy extends StatelessWidget {
  const FitWhy(this.fit, this.reading, {super.key, required this.ground});
  final Outfit fit;
  final FitReading reading;

  /// What it's read on.
  final Color ground;

  @override
  Widget build(BuildContext context) {
    final words = FitWords(fit);
    final body = AppText.manrope(
      14.5,
      lineHeight: 21,
      color: AppColors.cream.withValues(alpha: 0.9),
    );
    Widget part(String title, String text) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.manrope(15, weight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text.rich(words.paint(text, ground, body, also: reading.names)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        part('Why the fit works', [reading.shape, ?reading.place].join(' ')),
        part('Why the colours work', reading.colours),
        part('The colour theory: ${reading.theory}', reading.rule),
      ],
    );
  }
}

/// The fit's colours as cloth swatches, with their names when [named].
class FitSwatches extends StatelessWidget {
  const FitSwatches(this.palette, {super.key, this.named = false});
  final List<FitColour> palette;
  final bool named;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: named ? 16 : 5,
      runSpacing: 8,
      children: [
        for (final c in palette)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: named ? 22 : 30,
                height: named ? 22 : 12,
                decoration: BoxDecoration(
                  color: Color(c.hex),
                  borderRadius: BorderRadius.circular(named ? 7 : 4),
                  border: Border.all(
                    color: AppColors.cream.withValues(alpha: 0.28),
                    width: 0.8,
                  ),
                ),
              ),
              if (named && c.name.isNotEmpty) ...[
                const SizedBox(width: 7),
                Text(c.name, style: AppText.manrope(13)),
              ],
            ],
          ),
      ],
    );
  }
}
