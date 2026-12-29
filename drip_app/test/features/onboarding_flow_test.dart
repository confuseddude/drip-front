import 'dart:convert';

import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/auth/sign_in_screen.dart';
import 'package:drip/features/home/home_screen.dart';
import 'package:drip/features/onboarding/first_fits.dart';
import 'package:drip/features/onboarding/onboarding_flow.dart';
import 'package:drip/features/onboarding/taste.dart';
import 'package:drip/features/scroll/fashion_scroll_screen.dart';
import 'package:drip/features/session/session_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/onboarding.dart';
import '../test_fonts.dart';

/// Google opened, but no session ever comes back.
class _StalledAuth extends FakeAuthRepository {
  @override
  Future<void> signInWithGoogle() async {}
}

class _BrokenAuth extends FakeAuthRepository {
  @override
  Future<void> signInWithGoogle() async => throw Exception('offline');
}

String? _savedStep() =>
    container.read(sharedPreferencesProvider).getString('onboarding.step');

OnboardingState _picks() => container.read(onboardingProvider);

void main() {
  setUpAll(loadAppFonts);
  late FakePhone phone;
  setUp(() => storeApps = phone = FakePhone(has: {'com.myntra.android'}));
  tearDown(() => storeApps = const ChannelStoreApps());

  testWidgets('a new user, start to first fits, and the account gets every '
      'answer in the contract’s shape', (t) async {
    final account = MockAccountRepository();
    final tryOns = MockTryOnRepository(consented: false, photos: 0);
    await boot(t, account: account, tryOns: tryOns);
    expect(find.text('Find my fits'), findsOneWidget);
    await tapText(t, 'Find my fits');

    // Whose clothes: one tap answers, and it moves on by itself. No Skip.
    expect(find.text('WHO ARE WE DRESSING?'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    await t.tap(tapFor('Women’s'));
    await settle(t, 1200);

    expect(find.text('HOW DO YOU DRESS?'), findsOneWidget);
    expect(find.text('Women’s fits'), findsOneWidget);
    await t.tap(tapFor('Streetwear'));
    await settle(t, 400);
    // The answer shows at once.
    expect(find.text('Streetwear'), findsNWidgets(2));
    await t.tap(tapFor('Desi fusion'));
    await settle(t, 400);
    expect(find.text('Streetwear and Desi fusion'), findsOneWidget);
    await tapText(t, 'Next');

    // Colours: once loves it, twice bans it, three times lets it go.
    expect(find.text('YOUR COLOURS'), findsOneWidget);
    await t.tap(tapFor('Black'));
    await settle(t, 300);
    await t.tap(tapFor('Blush'));
    await settle(t, 300);
    await t.tap(tapFor('Blush, loved'));
    await settle(t, 300);
    expect(find.text('No blush'), findsOneWidget);
    expect(_picks().paletteIds, {'jet'});
    expect(_picks().avoidIds, {'blush'});
    await tapText(t, 'Next');

    expect(find.text('WHERE TO?'), findsOneWidget);
    await t.tap(tapFor('Concerts'));
    await settle(t, 400);
    await tapText(t, 'That’s me');

    // The wall: only an account goes further.
    expect(find.text('KEEP THIS.'), findsOneWidget);
    expect(
      find.text('Streetwear and Desi fusion, in black, for concerts.'),
      findsOneWidget,
    );
    expect(find.textContaining('phone'), findsNothing);
    expect(find.textContaining('Apple'), findsNothing);
    await tapText(t, 'Continue with Google', 1500);

    // Signed in, with the first answers already on the account.
    expect(container.read(sessionProvider).signedIn, isTrue);
    expect((await account.me()).onboardingPrefs['colours'], ['jet']);

    expect(find.text('WHO DO YOU WEAR?'), findsOneWidget);
    await t.tap(tapFor('Snitch'));
    await settle(t, 300);
    await tapText(t, 'Next');

    expect(find.text('ONE PIECE, HOW MUCH?'), findsOneWidget);
    await t.tap(
      find.byWidgetPredicate(
        (w) => w is Tap && (w.semanticLabel ?? '').startsWith('₹2,500'),
      ),
    );
    await settle(t, 1200);

    // Myntra is on this phone, so it's ticked. They can say otherwise.
    expect(find.text('WHERE DO YOU SHOP?'), findsOneWidget);
    expect(phone.asked, contains('com.myntra.android'));
    expect(_picks().shoppingApps, {'myntra'});
    expect(find.text('On this phone'), findsOneWidget);
    await t.tap(tapFor('Amazon'));
    await settle(t, 300);
    await tapText(t, 'Next');

    expect(find.text('YOUR SIZE'), findsOneWidget);
    await tapText(t, 'Oversized', 300);
    await tapText(t, 'M', 300);
    await tapText(t, '30', 300);
    await tapText(t, 'Next');

    expect(find.text('YOUR SKIN TONE'), findsOneWidget);
    await t.tap(tapFor('Skin tone 8 of 10, from lightest to deepest'));
    await settle(t, 600);
    await tapText(t, 'Green', 600);
    expect(find.text('These should love you back.'), findsOneWidget);
    await tapText(t, 'Next');

    // Photos are optional, and nothing has been agreed to.
    expect(find.text('SEE IT ON YOU'), findsOneWidget);
    await tapText(t, 'Skip', 1800);
    expect(tryOns.consented, isFalse);
    expect(tryOns.photos, 0);

    // The payoff: real fits off their feed, and why.
    expect(find.byType(FirstFits), findsOneWidget);
    expect(find.text('YOUR FIRST FITS'), findsOneWidget);
    expect(
      find.textContaining('You said: Streetwear and Desi fusion'),
      findsOneWidget,
    );

    final me = await account.me();
    final p = me.onboardingPrefs;
    expect(p['gender'], 'female');
    expect(p['moods'], ['streetwear']);
    expect(p['styles'], me.styleTags);
    expect(me.styleTags, contains('streetwear'));
    expect(p['colours'], ['jet']);
    expect(p['avoidColours'], ['blush']);
    expect(p['occasions'], ['concert']);
    expect(p['brands'], ['Snitch']);
    expect(p['budget'], 2500);
    expect(p['shoppingApps'], unorderedEquals(['myntra', 'amazon']));
    expect(p['fit'], 'oversized');
    expect(p['sizes'], {'top': 'M', 'bottom': '30', 'waistIn': 30});
    expect(p['undertone'], 'warm');
    expect(p['colourSeason'], isA<String>());
    expect(me.skinTone, 'monk-8');

    await tapText(t, 'Open my feed', 1500);
    expect(find.byType(FashionScrollScreen), findsOneWidget);
    expect(container.read(localStoreProvider).firstRunPending, isFalse);
  });

  group('closed midway', () {
    const titles = {
      'who': 'WHO ARE WE DRESSING?',
      'style': 'HOW DO YOU DRESS?',
      'colours': 'YOUR COLOURS',
      'occasions': 'WHERE TO?',
      'keep': 'KEEP THIS.',
    };
    testWidgets('before sign-in it reopens where it was, answers intact', (
      t,
    ) async {
      for (final s in titles.entries) {
        await boot(
          t,
          prefs: {'onboarding.step': s.key, 'onboarding.flow': tastePicks},
        );
        expect(find.text(s.value), findsOneWidget, reason: s.key);
        expect(_picks().moodIds, {'minimal'});
        expect(_picks().paletteIds, {'cream'});
      }
    });

    testWidgets('after sign-in too', (t) async {
      const later = {
        'brands': 'WHO DO YOU WEAR?',
        'spend': 'ONE PIECE, HOW MUCH?',
        'apps': 'WHERE DO YOU SHOP?',
        'sizes': 'YOUR SIZE',
        'skin': 'YOUR SKIN TONE',
        'photos': 'SEE IT ON YOU',
        'fits': 'YOUR FIRST FITS',
      };
      for (final s in later.entries) {
        await boot(
          t,
          signedIn: true,
          prefs: {
            'session.onboarded': true,
            'onboarding.firstRun': true,
            'onboarding.step': s.key,
            'onboarding.flow': fullPicks,
          },
        );
        expect(find.text(s.value), findsOneWidget, reason: s.key);
        expect(_picks().sizes.top, 'M');
      }
    });

    testWidgets('a later step can’t be reached without signing in', (t) async {
      await boot(
        t,
        prefs: {'onboarding.step': 'sizes', 'onboarding.flow': tastePicks},
      );
      expect(find.text('KEEP THIS.'), findsOneWidget);
    });

    testWidgets('steps from older versions land somewhere sensible', (t) async {
      for (final (old, title) in [
        ('dressFor', 'WHO ARE WE DRESSING?'),
        ('eras', 'HOW DO YOU DRESS?'),
        ('ticket', 'KEEP THIS.'),
        ('name', 'KEEP THIS.'),
      ]) {
        await boot(
          t,
          prefs: {'onboarding.step': old, 'onboarding.flow': tastePicks},
        );
        expect(find.text(title), findsOneWidget, reason: old);
      }
      await boot(t, prefs: {'onboarding.step': 'nonsense'});
      expect(find.text('Find my fits'), findsOneWidget);
    });

    testWidgets('a step whose answers are missing goes back to the first', (
      t,
    ) async {
      await boot(t, prefs: {'onboarding.step': 'occasions'});
      expect(find.text('WHO ARE WE DRESSING?'), findsOneWidget);
    });
  });

  group('the sign-in wall', () {
    testWidgets('no app route opens without an account', (t) async {
      await boot(t);
      for (final r in [
        '/home', '/scroll', '/wardrobe', '/me', '/settings', '/plans', //
        '/me/model', '/start', '/style/sizes', '/quiz',
      ]) {
        container.read(routerProvider).go(r);
        await settle(t, 500);
        expect(find.byType(OnboardingFlow), findsOneWidget, reason: r);
        expect(find.text('Find my fits'), findsOneWidget, reason: r);
      }
    });

    testWidgets('the privacy policy can be read before signing in', (t) async {
      await boot(
        t,
        prefs: {'onboarding.step': 'keep', 'onboarding.flow': tastePicks},
      );
      await tapText(t, 'What Drip does with your data');
      expect(find.text('Photos of you'), findsOneWidget);
      await t.tap(tapFor('Back'));
      await settle(t);
      expect(find.text('KEEP THIS.'), findsOneWidget);
    });

    testWidgets('a returning user goes straight in, never onboarded again', (
      t,
    ) async {
      final account = MockAccountRepository(
        onboardingPrefs: const {
          'gender': 'male',
          'moods': ['grunge'],
        },
      );
      await boot(t, account: account);
      await tapText(t, 'I already have an account');
      expect(find.byType(SignInScreen), findsOneWidget);
      await tapText(t, 'Continue with Google', 2000);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OnboardingFlow), findsNothing);
      // Their saved style came down to this phone.
      expect(_picks().moodIds, {'grunge'});
      expect((await account.me()).onboardingPrefs['moods'], ['grunge']);
    });

    testWidgets('“I already have an account” with a new account: asked now', (
      t,
    ) async {
      await boot(t);
      await tapText(t, 'I already have an account');
      await tapText(t, 'Continue with Google', 2000);
      expect(find.text('WHO ARE WE DRESSING?'), findsOneWidget);
    });

    testWidgets('Google never comes back: Back still works, no stuck spinner', (
      t,
    ) async {
      await boot(
        t,
        auth: _StalledAuth(),
        prefs: {'onboarding.step': 'keep', 'onboarding.flow': tastePicks},
      );
      await t.tap(find.text('Continue with Google'));
      await settle(t, 300);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.tap(tapFor('Back'));
      await settle(t);
      expect(find.text('WHERE TO?'), findsOneWidget);
      await tapText(t, 'That’s me');
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Google won’t open: says so, keeps the picks, can retry', (
      t,
    ) async {
      await boot(
        t,
        auth: _BrokenAuth(),
        prefs: {'onboarding.step': 'occasions', 'onboarding.flow': tastePicks},
      );
      await tapText(t, 'That’s me');
      await t.tap(find.text('Continue with Google'));
      await settle(t, 300);
      expect(
        find.text('Couldn’t open Google sign-in. Try again.'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(container.read(localStoreProvider).prefsPending, isTrue);
      await settle(t, 4000);
    });
  });

  testWidgets('back walks every question to the welcome', (t) async {
    await boot(
      t,
      prefs: {'onboarding.step': 'keep', 'onboarding.flow': tastePicks},
    );
    for (final title in [
      'WHERE TO?',
      'YOUR COLOURS',
      'HOW DO YOU DRESS?',
      'WHO ARE WE DRESSING?',
    ]) {
      await t.tap(tapFor('Back'));
      await settle(t);
      expect(find.text(title), findsOneWidget);
    }
    // Android's own back does the same.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Find my fits'), findsOneWidget);
  });

  testWidgets('a double tap moves on once', (t) async {
    await boot(t, prefs: {'onboarding.step': 'who'});
    final at = t.getCenter(tapFor('Men’s'));
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 50));
    await t.tapAt(at);
    await settle(t, 1200);
    expect(find.text('HOW DO YOU DRESS?'), findsOneWidget);
    expect(_savedStep(), 'style');
  });

  testWidgets('skipping answers nothing on their behalf', (t) async {
    final account = MockAccountRepository();
    await boot(
      t,
      account: account,
      prefs: {
        'onboarding.step': 'style',
        'onboarding.flow': '{"gender":"male"}',
      },
    );
    for (var i = 0; i < 3; i++) {
      await tapText(t, 'Skip');
    }
    expect(find.text('KEEP THIS.'), findsOneWidget);
    await tapText(t, 'Continue with Google', 1500);
    storeApps = FakePhone();
    for (final title in ['WHO DO YOU WEAR?', 'ONE PIECE, HOW MUCH?']) {
      expect(find.text(title), findsOneWidget);
      await tapText(t, 'Skip');
    }
    final p = (await account.me()).onboardingPrefs;
    expect(p['moods'], isEmpty);
    expect(p.containsKey('budget'), isFalse);
    expect(p['sizes'], isEmpty);
    expect((await account.me()).skinTone, isNull);
  });

  testWidgets('photos go up only after a yes, front photo last so it leads', (
    t,
  ) async {
    final tryOns = MockTryOnRepository(consented: false, photos: 0);
    await boot(
      t,
      signedIn: true,
      tryOns: tryOns,
      picker: (_) async => testPhoto(),
      prefs: {
        'onboarding.firstRun': true,
        'onboarding.step': 'photos',
        'onboarding.flow': fullPicks,
      },
    );
    await tapText(t, 'Front');
    await tapText(t, 'Choose from my photos');
    // A photo alone isn't enough.
    await tapText(t, 'Use these photos');
    expect(tryOns.photos, 0);
    expect(tryOns.consented, isFalse);
    expect(find.text('SEE IT ON YOU'), findsOneWidget);

    await t.tap(find.textContaining('I’m 18 or older'));
    await settle(t, 300);
    await tapText(t, 'Use these photos', 1800);
    expect(tryOns.consented, isTrue);
    expect(tryOns.photos, 1);
    expect(find.byType(FirstFits), findsOneWidget);
  });

  test('a fit says why it’s there only when that’s true', () {
    final picks = OnboardingState.fromPrefs(
      (jsonDecode(fullPicks) as Map).cast<String, dynamic>(),
    );
    String? why(int i) => whyThisFit(ReasonedFeed.fits[i], picks);
    expect(why(0), 'In your black, good for concerts');
    expect(why(1), 'Urban Monkey is in it, inside your budget');
    expect(why(2), 'In your black');
    // Nothing they asked for: no made-up reason.
    expect(why(3), isNull);
  });

  testWidgets('first fits show their reasons, and one opens on that fit', (
    t,
  ) async {
    await boot(
      t,
      signedIn: true,
      feed: ReasonedFeed(),
      prefs: {
        'onboarding.firstRun': true,
        'onboarding.step': 'fits',
        'onboarding.flow': fullPicks,
      },
    );
    expect(find.text('In your black, good for concerts'), findsOneWidget);
    expect(find.text('Urban Monkey is in it, inside your budget'), findsOne);
    await t.tap(find.text('Urban Monkey is in it, inside your budget'));
    await settle(t, 1200);
    expect(find.byType(FashionScrollScreen), findsOneWidget);
    expect(
      container.read(routerProvider).state.uri.queryParameters['id'],
      'f2',
    );
  });

  testWidgets('first fits can’t load: says so, and still lets them in', (
    t,
  ) async {
    await boot(
      t,
      signedIn: true,
      feed: _NoFeed(),
      prefs: {
        'onboarding.firstRun': true,
        'onboarding.step': 'fits',
        'onboarding.flow': fullPicks,
      },
    );
    expect(find.text('ALMOST THERE'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tapText(t, 'Go in anyway', 1200);
    expect(find.byType(FashionScrollScreen), findsOneWidget);
  });

  testWidgets('reduced motion: steps fade, they do not slide', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await boot(t);
    await t.tap(find.text('Find my fits'));
    await t.pump(const Duration(milliseconds: 50));
    expect(
      find.descendant(
        of: find.byType(OnboardingFlow),
        matching: find.byType(SlideTransition),
      ),
      findsNothing,
    );
    await settle(t);
    expect(find.text('WHO ARE WE DRESSING?'), findsOneWidget);
  });

  testWidgets('screen readers get names, state and the running line', (
    t,
  ) async {
    final sem = t.ensureSemantics();
    await boot(
      t,
      prefs: {
        'onboarding.step': 'style',
        'onboarding.flow': '{"gender":"male","moods":["y2k"]}',
      },
    );
    expect(find.bySemanticsLabel('Y2K, picked'), findsOneWidget);
    expect(find.bySemanticsLabel('Minimal'), findsOneWidget);
    expect(find.bySemanticsLabel('Question 2 of 10'), findsOneWidget);
    expect(
      t.getSemantics(find.text('HOW DO YOU DRESS?')),
      matchesSemantics(label: 'HOW DO YOU DRESS?', isHeader: true),
    );
    await t.tap(find.text('Minimal'));
    await settle(t, 500);
    expect(find.bySemanticsLabel('Minimal, picked'), findsOneWidget);
    expect(find.bySemanticsLabel('Y2K and minimal'), findsOneWidget);
    sem.dispose();
  });

  // Every step at the widths we design for, a tablet, a desktop window and
  // large text: nothing overflows, nothing is cut, and what you tap to go on
  // is on screen.
  const sizes = <String, (Size, double)>{
    '320x568': (Size(320, 568), 1),
    '375x667': (Size(375, 667), 1),
    '430x932': (Size(430, 932), 1),
    'tablet': (Size(768, 1024), 1),
    'desktop': (Size(1280, 800), 1),
    '360x740 at 1.3x text': (Size(360, 740), 1.3),
    '360x800 at 2x text': (Size(360, 800), 2),
  };
  for (final s in sizes.entries) {
    testWidgets('every step fits on ${s.key}', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = s.value.$2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final cut = <String>[];
      for (final step in OnboardStep.values) {
        final after = step.index > OnboardStep.keep.index;
        await boot(
          t,
          size: s.value.$1,
          signedIn: after,
          ms: 2600,
          prefs: {
            'onboarding.step': step.name,
            'onboarding.flow': fullPicks,
            if (after) 'onboarding.firstRun': true,
          },
        );
        if (step == OnboardStep.fits) await settle(t, 1200);
        expect(t.takeException(), isNull, reason: '${step.name} on ${s.key}');
        for (final p in t.allRenderObjects.whereType<RenderParagraph>()) {
          if (p.didExceedMaxLines) {
            cut.add('${step.name}: ${p.text.toPlainText()}');
          }
        }
        final go = switch (step) {
          OnboardStep.welcome => 'Find my fits',
          OnboardStep.keep => 'Continue with Google',
          OnboardStep.fits => 'Open my feed',
          OnboardStep.photos => 'Use these photos',
          OnboardStep.occasions => 'That’s me',
          _ => 'Next',
        };
        final r = t.getRect(find.text(go));
        if (s.value.$2 < 2) {
          expect(
            r.bottom,
            lessThanOrEqualTo(s.value.$1.height),
            reason: '${step.name} on ${s.key}',
          );
        }
      }
      expect(cut, isEmpty, reason: cut.join('\n'));
    });
  }
}

class _NoFeed extends MockFeedRepository {
  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async => throw Exception('offline');
}
