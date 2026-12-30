import 'package:drip/core/theme/app_colors.dart';
import 'package:drip/core/theme/app_theme.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/core/widgets/controls.dart';
import 'package:drip/data/models/stylist.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/studio_repository.dart';
import 'package:drip/features/home/piece_shelf.dart';
import 'package:drip/features/session/session_controller.dart';
import 'package:drip/features/studio/studio_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Loose pieces come from the side of the shop the user picked in onboarding.
void main() {
  Future<(ProviderContainer, _Feed, _Studio)> open(String? gender) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final feed = _Feed(), studio = _Studio();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        feedRepositoryProvider.overrideWithValue(feed),
        studioRepositoryProvider.overrideWithValue(studio),
        onboardingProvider.overrideWith(() => _Picks(gender)),
      ],
    );
    addTearDown(c.dispose);
    return (c, feed, studio);
  }

  for (final (picked, asked) in [
    ('male', 'men'),
    ('female', 'women'),
    ('unspecified', null),
    (null, null),
  ]) {
    test('$picked: the shelves and the catalogue ask for $asked', () async {
      final (c, feed, studio) = await open(picked);
      await c.read(shelfProvider(PieceKind.tops).future);
      await c.read(studioPiecesProvider(('TOPS', false)).future);
      expect(feed.asked, [asked]);
      expect(studio.asked, [asked]);
    });
  }

  test("someone's own clothes are never filtered", () async {
    final (c, _, studio) = await open('male');
    await c.read(studioPiecesProvider(('TOPS', true)).future);
    expect(studio.asked, [null]);
  });

  testWidgets('a switch that is on shows its knob on a pale accent', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(DripSkin.vaultCream),
        home: Center(child: DripSwitch(value: true, onChanged: (_) {})),
      ),
    );
    final knob = t.widget<Container>(
      find.descendant(
        of: find.byType(DripSwitch),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              (w.decoration as BoxDecoration?)?.shape == BoxShape.circle,
        ),
      ),
    );
    expect((knob.decoration! as BoxDecoration).color, isNot(AppColors.cream));
  });
}

class _Picks extends OnboardingController {
  _Picks(this.gender);
  final String? gender;
  @override
  OnboardingState build() => OnboardingState(gender: gender);
}

class _Feed extends MockFeedRepository {
  final asked = <String?>[];
  @override
  Future<PiecePage> pieces(
    String slot, {
    String? cursor,
    String? brand,
    String? gender,
  }) {
    asked.add(gender);
    return super.pieces(slot);
  }
}

class _Studio extends MockStudioRepository {
  final asked = <String?>[];
  @override
  Future<List<StudioPiece>> pieces(
    String category, {
    bool fromWardrobe = false,
    String? subcategory,
    String? gender,
  }) {
    asked.add(gender);
    return super.pieces(category);
  }
}
