import 'package:drip/core/theme/app_theme.dart';
import 'package:drip/core/theme/contrast.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/core/widgets/fit_stage.dart';
import 'package:drip/features/scroll/fit_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';

void main() {
  final fit = apiFit('x', {
    'description': 'Navy blue trousers, a black tee and a navy cap.',
    'palette': [
      {'hex': '#101c3d', 'name': 'navy'},
      {'hex': '#0f1b4c', 'name': 'navy blue'},
      {'hex': '#050505', 'name': 'black'},
    ],
  });

  test('colours the text names are painted, longest name first', () {
    final span = FitWords(fit)
        .painted(const Color(0xFF101418), const TextStyle());
    final painted = [
      for (final s in span.children!.cast<TextSpan>())
        if (s.style?.color != null) s.text,
    ];
    expect(painted, ['Navy blue', 'black', 'navy']);
    expect(span.toPlainText(), fit.description);
  });

  test('painted words read at 4.5:1 on every theme', () {
    for (final skin in DripSkin.values) {
      final ground = StageTone.of(
        AppTheme.build(skin).extension<DripPalette>()!,
        night: true,
      ).ground;
      final span = FitWords(fit).painted(ground, const TextStyle());
      for (final s in span.children!.cast<TextSpan>()) {
        final c = s.style?.color;
        if (c == null) continue;
        expect(
          contrastRatio(c, ground),
          greaterThanOrEqualTo(4.5),
          reason: '${s.text} on ${skin.id}',
        );
      }
    }
  });

  test("a creator's own words come first on their fit", () {
    final theirs = apiFit('y', {
      'source': 'creator',
      'caption': 'My words.',
      'description': 'Ours.',
      'creator': {'id': 'u', 'username': 'm', 'displayName': 'M'},
    });
    expect(FitWords(theirs).plain, 'My words.');
  });
}
