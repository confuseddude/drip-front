import 'package:drip/app.dart';
import 'package:drip/core/theme/app_colors.dart';
import 'package:drip/core/theme/app_theme.dart';
import 'package:drip/core/theme/contrast.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/core/widgets/drip_image.dart';
import 'package:drip/core/widgets/fit_stage.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/mock/mock_content.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/features/home/home_screen.dart';
import 'package:drip/features/outfits/outfit_controller.dart';
import 'package:drip/features/outfits/outfit_detail_screen.dart';
import 'package:drip/features/scroll/fashion_scroll_screen.dart';
import 'package:drip/features/selfie/selfie_screen.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../test_fonts.dart';

/// The feed's collapsed/expanded post, the collage framing, Home without
/// a clock and the tools under the bell.

Future<void> settle(WidgetTester t, [int ms = 700]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

final collageImage = find
    .descendant(
      of: find.byType(FashionScrollScreen),
      matching: find.byType(DripImage),
    )
    .first;

Finder tapLabelled(String label) =>
    find.byWidgetPredicate((w) => w is Tap && w.semanticLabel == label);

const _sizes = <String, Size>{
  'small android 320x568': Size(320, 568),
  'android 360x740': Size(360, 740),
  'iPhone 390x844': Size(390, 844),
  'tall phone 412x915': Size(412, 915),
  'large phone 430x932': Size(430, 932),
};

Outfit _collage() {
  final base = MockContent.outfits.firstWhere((o) => o.id == 'o_gray');
  return Outfit(
    id: 'o_collage',
    title: 'Gray Overcoat Flat-lay',
    image: base.image,
    price: base.price,
    rate: base.rate,
    creatorHandle: 'drip',
    kind: 'collage',
    tags: base.tags,
    pieces: base.pieces,
  );
}

void main() {
  late ProviderContainer container;

  setUpAll(loadAppFonts);
  tearDown(() => homeClock = DateTime.now);

  Future<void> boot(
    WidgetTester t, {
    Size size = const Size(390, 844),
    DripSkin? skin,
    FeedRepository? feed,
  }) async {
    SharedPreferences.setMockInitialValues({
      'session.onboarded': true,
      if (skin != null) 'settings.skin': skin.id,
    });
    final sp = await SharedPreferences.getInstance();
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: testOverrides(sp, signedIn: true, feed: feed),
        retry: (_, _) => null,
        child: const DripApp(),
      ),
    );
    container = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    await settle(t, 1600);
  }

  Future<void> openScroll(WidgetTester t, String id, {Outfit? decode}) async {
    // Asset decoding needs real async: warm the cache so the collage's real
    // aspect ratio is known (as it is on a device) when it lays out.
    if (decode != null) {
      await t.runAsync(
        () => precacheImage(
          dripImageProvider(decode.image),
          t.element(find.byType(MaterialApp)),
        ),
      );
    }
    container.read(routerProvider).go('/scroll?id=$id');
    await settle(t, 1000);
  }

  group('feed post: collapsed → expanded → collapsed', () {
    testWidgets('rests clean, opens in place, closes again', (t) async {
      await boot(t);
      await openScroll(t, 'o_gray');
      final fit = MockContent.outfits.firstWhere((o) => o.id == 'o_gray');
      final facts = find.textContaining('Drip rate 95.');
      final words = find.bySemanticsLabel(RegExp('^${fit.title}'));

      // Collapsed: the title, the pieces and the rail. No made-up account
      // posting Drip's own fits, and the score waits until it's asked for.
      expect(find.text(fit.title), findsOneWidget);
      expect(find.text('@drip'), findsNothing);
      expect(find.text('Follow'), findsNothing);
      expect(find.textContaining('Shop all'), findsOneWidget);
      expect(facts, findsNothing);
      expect(find.textContaining('✦'), findsNothing);
      expect(tapLabelled('Comments'), findsNothing);
      for (final l in ['Try this fit on', 'Like', 'Save', 'Share']) {
        expect(tapLabelled(l), findsOneWidget, reason: '$l is on the rail');
      }

      // Tap the words: the rest opens in place, still on the reel.
      await t.tap(words);
      await settle(t, 500);
      expect(facts, findsOneWidget);
      expect(find.textContaining('Shop all'), findsOneWidget);
      expect(find.textContaining(r'₹'), findsWidgets, reason: 'price shown');
      expect(find.byType(FashionScrollScreen), findsOneWidget);
      expect(find.byType(OutfitDetailScreen), findsNothing);
      await t.tap(words);
      await settle(t, 500);
      expect(facts, findsNothing);

      // Open, then close by tapping the picture.
      await t.tap(words);
      await settle(t, 500);
      await t.tapAt(const Offset(195, 250));
      await settle(t, 500);
      expect(facts, findsNothing);
    });

    testWidgets('swiping to the next fit leaves its details closed', (t) async {
      await boot(t);
      await openScroll(t, 'o_gray');
      await t.tap(find.bySemanticsLabel(RegExp('Show more')));
      await settle(t, 500);
      expect(find.textContaining('Drip rate'), findsOneWidget);
      await t.fling(find.byType(PageView), const Offset(0, -500), 1800);
      await settle(t, 900);
      expect(find.textContaining('Drip rate'), findsNothing);
    });

    testWidgets('actions still work from the collapsed rail', (t) async {
      await boot(t);
      await openScroll(t, 'o_gray');
      await t.tap(tapLabelled('Like'));
      await settle(t, 400);
      expect(container.read(fitMarksProvider).isLiked('o_gray'), isTrue);
      await settle(t, 3000);
      await t.tap(tapLabelled('Save'));
      await settle(t, 400);
      expect(container.read(fitMarksProvider).isSaved('o_gray'), isTrue);
      await settle(t, 3000);
      await t.tap(tapLabelled('Share'));
      await settle(t, 600);
      expect(find.text('Send this fit'), findsOneWidget);
    });

    testWidgets('the shop strip opens the pieces over the feed', (t) async {
      await boot(t);
      await openScroll(t, 'o_gray');
      await t.tap(find.textContaining('Shop all'));
      await settle(t, 900);
      // The sheet's own title, over the Scroll.
      expect(find.text('Shop this fit'), findsOneWidget);
      expect(find.byType(FashionScrollScreen), findsOneWidget);
    });
  });

  group('collage framing', () {
    for (final entry in _sizes.entries) {
      testWidgets('whole, unboxed and as big as it goes on ${entry.key}', (
        t,
      ) async {
        final fit = _collage();
        final feed = MockFeedRepository(outfits: [fit]);
        await boot(t, size: entry.value, feed: feed);
        await openScroll(t, 'o_collage', decode: fit);

        final screen = entry.value;
        final collage = t.getRect(collageImage);
        final name = t.getRect(find.text(fit.title));
        final like = t.getRect(tapLabelled('Like'));

        // Whole, and as big as the screen lets it be: edge to edge on a tall
        // phone, with only its last margin behind the words.
        expect(collage.left, greaterThanOrEqualTo(0));
        expect(collage.right, lessThanOrEqualTo(screen.width));
        expect(collage.top, greaterThanOrEqualTo(0));
        expect(collage.bottom - name.top, lessThan(40));
        expect(screen.width - collage.right, closeTo(collage.left, 0.5));
        expect(
          collage.width,
          greaterThan(screen.width * (screen.height > 800 ? 0.88 : 0.55)),
        );
        // No card round it.
        expect(
          find.ancestor(of: collageImage, matching: find.byType(ClipRRect)),
          isNot(
            predicate<Finder>(
              (f) => t
                  .widgetList<ClipRRect>(f)
                  .any(
                    (c) =>
                        c.borderRadius != BorderRadius.zero &&
                        t.getSize(find.byWidget(c)).width < screen.width,
                  ),
            ),
          ),
        );
        expect(like.right, greaterThan(screen.width - 12));

        // Opening the words lays them over it: the clothes don't move.
        await t.tap(find.bySemanticsLabel(RegExp('Show more')));
        await settle(t, 600);
        expect(t.getRect(collageImage), collage);
        expect(find.textContaining('Shop all'), findsOneWidget);
      });
    }

    testWidgets('the stage behind it is dark on every theme, never black', (
      t,
    ) async {
      for (final skin in DripSkin.values) {
        final p = AppTheme.build(skin).extension<DripPalette>()!;
        final tone = StageTone.of(p, night: true);
        final light = tone.ground.computeLuminance();
        expect(light, lessThan(0.05), reason: skin.label);
        expect(light, greaterThan(0.001), reason: skin.label);
        expect(
          contrastRatio(tone.ink, tone.ground),
          greaterThanOrEqualTo(4.5),
          reason: skin.label,
        );
      }
    });
  });

  group('home without a clock', () {
    testWidgets('greets, and says nothing about the date or the weather', (
      t,
    ) async {
      homeClock = () => DateTime(2026, 10, 2, 2, 58); // a Friday
      await boot(t);
      expect(find.textContaining('OCT'), findsNothing);
      expect(find.text('2:58'), findsNothing);
      for (final gone in ['AM', 'PM', 'NIGHT', 'DAY']) {
        expect(find.text(gone), findsNothing);
      }
      expect(find.textContaining('°'), findsNothing);
      expect(find.text("Today's pick"), findsOneWidget);
    });

    for (final entry in _sizes.entries) {
      testWidgets('lays out on ${entry.key}', (t) async {
        await boot(t, size: entry.value);
        expect(find.text("Today's pick"), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('the selfie coordinator opens from under the bell', (t) async {
      await boot(t);
      await t.tap(find.bySemanticsLabel(RegExp('Notifications and tools')));
      await settle(t);
      await t.tap(find.text('Selfie coordinator'));
      await settle(t, 900);
      expect(find.byType(SelfieScreen), findsOneWidget);
    });
  });

  group('contrast', () {
    DripPalette palette(Color accent, Color ground) => DripPalette(
      accent: accent,
      secondary: accent,
      wash: ground,
      ground: ground,
      clarity: 0.5,
      roundness: 1,
    );

    test('outline, icon and text hold their contrast on every skin', () {
      for (final skin in DripSkin.values) {
        final p = AppTheme.build(skin).extension<DripPalette>()!;
        final bg = featureTileBackdrop(p);
        final edge = selfieCoordinatorBorderColor(p);
        expect(
          contrastRatio(edge, bg),
          greaterThanOrEqualTo(3),
          reason: '${skin.label} outline',
        );
        final chip = Color.alphaBlend(p.accent.withValues(alpha: 0.16), bg);
        expect(
          contrastRatio(ensureContrast(p.accent, chip), chip),
          greaterThanOrEqualTo(3),
          reason: '${skin.label} icon',
        );
        expect(
          contrastRatio(ensureContrast(AppColors.cream, bg, minRatio: 4.5), bg),
          greaterThanOrEqualTo(4.5),
          reason: '${skin.label} label',
        );
      }
    });

    test('and on a light ground, where a fixed light accent would vanish', () {
      const light = Color(0xFFF4F1EA);
      for (final accent in [
        AppColors.red,
        AppColors.cream,
        const Color(0xFFF3C98B),
        const Color(0xFFB9F03C),
      ]) {
        final p = palette(accent, light);
        final bg = featureTileBackdrop(p);
        expect(
          contrastRatio(selfieCoordinatorBorderColor(p), bg),
          greaterThanOrEqualTo(3),
          reason: 'accent $accent on light',
        );
        final chip = Color.alphaBlend(accent.withValues(alpha: 0.16), bg);
        expect(
          contrastRatio(ensureContrast(accent, chip), chip),
          greaterThanOrEqualTo(3),
        );
        expect(
          contrastRatio(ensureContrast(AppColors.cream, bg, minRatio: 4.5), bg),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('a colour that already passes is left alone', () {
      const bg = Color(0xFF0E1018);
      expect(ensureContrast(AppColors.cream, bg), AppColors.cream);
    });

    test('dark red keeps its identity (hue is preserved)', () {
      final p = palette(AppColors.red, AppColors.base);
      final edge = selfieCoordinatorBorderColor(p);
      final hsl = HSLColor.fromColor(edge);
      final hue = HSLColor.fromColor(AppColors.red).hue;
      final gap = (hsl.hue - hue).abs();
      expect(gap > 180 ? 360 - gap : gap, lessThan(4));
    });
  });
}
