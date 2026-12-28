import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/contrast.dart';
import '../../data/models/outfit.dart';
import '../../data/models/tryon.dart';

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

  /// [plain] on [ground]: each colour the text names is set in that colour,
  /// lightened only as far as it takes to read (4.5:1).
  TextSpan painted(Color ground, TextStyle base) {
    final text = plain;
    final names = {
      for (final c in fit.palette)
        if (c.name.trim().isNotEmpty) c.name.trim().toLowerCase(): c,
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
              Color(names[m[0]!.toLowerCase()]!.hex),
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
