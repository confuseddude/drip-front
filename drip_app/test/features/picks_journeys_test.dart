import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/data/models/account.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/features/home/home_screen.dart';
import 'package:drip/features/onboarding/onboarding_flow.dart';
import 'package:drip/features/session/session_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/onboarding.dart';
import '../test_fonts.dart';

/// The account can't be reached until [up].
class _FlakyAccount extends MockAccountRepository {
  _FlakyAccount({super.onboardingPrefs});
  bool up = false;

  @override
  Future<Account> me() async =>
      up ? await super.me() : throw Exception('offline');
}

const _saved = {
  'moods': ['minimal'],
  'colours': ['cream'],
  'brands': ['Zara'],
  'name': 'Sam',
  // Kept in the same prefs by the quiz and Colour Theory: must survive edits.
  'quiz': {'v': 1, 'spend': 'mid'},
  'colourSeason': 'soft-summer',
};

const _fresh =
    '{"gender":"female","moods":["y2k","streetwear"],"colours":["red"],'
    '"brands":["Nike"],"occasions":["concert"]}';

Future<void> _signIn(WidgetTester t) async {
  expect(find.byType(OnboardingFlow), findsOneWidget);
  await tapText(t, 'Continue with Google', 1500);
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => storeApps = FakePhone());
  tearDown(() => storeApps = const ChannelStoreApps());

  testWidgets('a new user’s first answers are on the account at sign-in', (
    t,
  ) async {
    final account = MockAccountRepository();
    await boot(
      t,
      account: account,
      prefs: {'onboarding.step': 'keep', 'onboarding.flow': _fresh},
    );
    await _signIn(t);
    final me = await account.me();
    expect(me.onboardingPrefs['moods'], ['y2k', 'streetwear']);
    expect(container.read(localStoreProvider).prefsPending, isFalse);
    // And the rest of the questions follow.
    expect(find.text('WHO DO YOU WEAR?'), findsOneWidget);
  });

  group('returning user answering the first questions again', () {
    // This run changed only the styles.
    Future<MockAccountRepository> signIn(WidgetTester t) async {
      final account = MockAccountRepository(onboardingPrefs: _saved);
      await boot(
        t,
        account: account,
        prefs: {
          'onboarding.step': 'keep',
          'onboarding.flow': _fresh,
          'onboarding.touched': ['moods'],
        },
      );
      await _signIn(t);
      // Nothing on the account has changed yet: they're asked first.
      expect((await account.me()).onboardingPrefs, _saved);
      expect(container.read(picksSyncProvider), PicksSync.conflict);
      expect(find.text('WE’VE MET'), findsOneWidget);
      return account;
    }

    testWidgets('new picks change only what they changed', (t) async {
      final account = await signIn(t);
      await tapText(t, 'Use my new picks', 1500);
      final me = await account.me();
      expect(me.onboardingPrefs['moods'], ['y2k', 'streetwear']);
      expect(me.onboardingPrefs['colours'], ['cream']);
      expect(me.onboardingPrefs['brands'], ['Zara']);
      expect(me.onboardingPrefs['colourSeason'], 'soft-summer');
      expect(me.onboardingPrefs['quiz'], _saved['quiz']);
      expect(container.read(onboardingProvider).moodIds, {'y2k', 'streetwear'});
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('keeping leaves the saved style exactly as it was', (t) async {
      final account = await signIn(t);
      await tapText(t, 'Keep what I had', 1500);
      expect((await account.me()).onboardingPrefs, _saved);
      expect(container.read(onboardingProvider).moodIds, {'minimal'});
      expect(container.read(onboardingProvider).brands, {'Zara'});
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  testWidgets('offline at sign-in: the picks wait, and go up at the next '
      'launch', (t) async {
    final account = _FlakyAccount();
    await boot(
      t,
      account: account,
      prefs: {'onboarding.step': 'keep', 'onboarding.flow': _fresh},
    );
    await _signIn(t);
    expect(container.read(localStoreProvider).prefsPending, isTrue);
    expect(find.text('WHO DO YOU WEAR?'), findsOneWidget);

    account.up = true;
    await boot(
      t,
      account: account,
      signedIn: true,
      prefs: {
        'session.onboarded': true,
        'onboarding.pending': true,
        'onboarding.firstRun': true,
        'onboarding.step': 'brands',
        'onboarding.flow': _fresh,
      },
    );
    expect((await account.me()).onboardingPrefs['colours'], ['red']);
    expect(find.text('WHO DO YOU WEAR?'), findsOneWidget);
  });

  testWidgets('offline at sign-in on an account that turns out to have a '
      'style: still asked, nothing overwritten', (t) async {
    final account = _FlakyAccount(onboardingPrefs: _saved);
    await boot(
      t,
      account: account,
      prefs: {'onboarding.step': 'keep', 'onboarding.flow': _fresh},
    );
    await _signIn(t);
    account.up = true;
    for (var i = 0; i < 5; i++) {
      final skip = find.text('Skip');
      await tapText(t, skip.evaluate().isEmpty ? 'Next' : 'Skip');
    }
    await tapText(t, 'Skip', 1500); // photos, then the save
    expect(find.text('WE’VE MET'), findsOneWidget);
    expect((await account.me()).onboardingPrefs, _saved);
  });

  testWidgets('a relaunch before answering still asks, still protected', (
    t,
  ) async {
    final account = MockAccountRepository(onboardingPrefs: _saved);
    await boot(
      t,
      account: account,
      signedIn: true,
      prefs: {
        'session.onboarded': true,
        'onboarding.pending': true,
        'onboarding.flow': _fresh,
      },
    );
    await settle(t, 800);
    expect((await account.me()).onboardingPrefs, _saved);
    expect(find.text('WE’VE MET'), findsOneWidget);
  });

  group('editing your style', () {
    Future<MockAccountRepository> open(WidgetTester t) async {
      final account = MockAccountRepository(
        onboardingPrefs: _saved,
        skinTone: 'monk-9',
      );
      await boot(
        t,
        account: account,
        signedIn: true,
        prefs: {
          'session.onboarded': true,
          'onboarding.flow':
              '{"moods":["minimal"],"colours":["cream"],"brands":["Zara"],'
              '"skinTone":"monk-9","colourSeason":"soft-summer"}',
        },
      );
      container.read(routerProvider).go('/settings');
      await settle(t, 900);
      await tapText(t, 'Your style', 900);
      expect(find.text('YOUR STYLE'), findsOneWidget);
      return account;
    }

    testWidgets('from Settings: change, save, seen everywhere', (t) async {
      final account = await open(t);
      await tapText(t, 'Brands', 900);
      // The same tiles as onboarding, with what's picked shown.
      expect(tapFor('Zara, picked'), findsOneWidget);
      await t.ensureVisible(tapFor('Snitch'));
      await t.tap(tapFor('Snitch'));
      await settle(t, 300);
      await tapText(t, 'Save', 900);

      final me = await account.me();
      expect(me.onboardingPrefs['brands'], unorderedEquals(['Zara', 'Snitch']));
      expect(me.onboardingPrefs['colourSeason'], 'soft-summer');
      expect(me.onboardingPrefs['quiz'], _saved['quiz']);
      expect(me.skinTone, 'monk-9');
      expect(container.read(onboardingProvider).brands, {'Zara', 'Snitch'});
      expect(find.text('YOUR STYLE'), findsOneWidget);
      expect(find.text('Zara and Snitch'), findsOneWidget);
    });

    testWidgets('sizes and shopping apps, straight from Settings', (t) async {
      final account = await open(t);
      container.read(routerProvider).go('/settings');
      await settle(t, 900);
      await tapText(t, 'Sizes', 900);
      await tapText(t, 'L', 300);
      await tapText(t, '34', 300);
      await tapText(t, 'Save', 900);
      expect((await account.me()).onboardingPrefs['sizes'], {
        'top': 'L',
        'bottom': '34',
        'waistIn': 34,
      });
      container.read(routerProvider).go('/settings');
      await settle(t, 900);
      expect(find.text('L, 34 in'), findsOneWidget);
      await tapText(t, 'Shopping apps', 900);
      await t.tap(tapFor('AJIO'));
      await settle(t, 300);
      await tapText(t, 'Save', 900);
      expect((await account.me()).onboardingPrefs['shoppingApps'], ['ajio']);
    });

    testWidgets('leaving with changes asks, and discarding restores', (
      t,
    ) async {
      final account = await open(t);
      await tapText(t, 'Style', 900);
      await t.tap(tapFor('Minimal, picked'));
      await settle(t, 300);
      // Nothing left picked: the button says what's needed.
      expect(find.text('Pick at least one'), findsOneWidget);
      await t.tap(tapFor('Back'));
      await settle(t, 600);
      expect(find.text('DISCARD CHANGES?'), findsOneWidget);
      await t.tap(find.text('DISCARD'));
      await settle(t, 900);
      expect(container.read(onboardingProvider).moodIds, {'minimal'});
      expect(container.read(onboardingProvider).skinTone, 'monk-9');
      expect((await account.me()).onboardingPrefs, _saved);
    });

    testWidgets('occasions and “dress me for” too', (t) async {
      final account = await open(t);
      container.read(routerProvider).go('/style/occasions');
      await settle(t, 900);
      await tapText(t, 'Clubs', 300);
      await tapText(t, 'Save', 900);
      expect((await account.me()).onboardingPrefs['occasions'], ['clubs']);
      container.read(routerProvider).go('/style/who');
      await settle(t, 900);
      await tapText(t, 'Show me both', 300);
      await tapText(t, 'Save', 900);
      expect((await account.me()).onboardingPrefs['gender'], 'unspecified');
    });

    testWidgets('the profile links to it too', (t) async {
      await boot(
        t,
        account: MockAccountRepository(onboardingPrefs: _saved),
        signedIn: true,
        prefs: {'session.onboarded': true},
      );
      container.read(routerProvider).go('/me');
      await settle(t, 1200);
      // The line that says how they dress is the way in.
      final style = tapFor('Say what you wear');
      await t.ensureVisible(style);
      await t.tap(style);
      await settle(t, 900);
      expect(find.text('YOUR STYLE'), findsOneWidget);
    });
  });

  const sizes = {
    '320x568': Size(320, 568),
    '375x667': Size(375, 667),
    '430x932': Size(430, 932),
    'tablet': Size(768, 1024),
    'desktop': Size(1280, 800),
  };
  for (final size in sizes.entries) {
    testWidgets('settings, plans and every editor fit on ${size.key}', (
      t,
    ) async {
      await boot(
        t,
        signedIn: true,
        size: size.value,
        prefs: {'session.onboarded': true, 'onboarding.flow': fullPicks},
      );
      for (final route in [
        '/me/style', '/settings', '/plans', '/me/model', '/privacy', //
        for (final p in ['who', 'style', 'colours', 'occasions', 'brands'])
          '/style/$p',
        for (final p in ['spend', 'apps', 'sizes', 'skin', 'closet'])
          '/style/$p',
      ]) {
        container.read(routerProvider).go(route);
        await settle(t, 1200);
        expect(t.takeException(), isNull, reason: '$route on ${size.key}');
        final clipped = [
          for (final p in t.allRenderObjects.whereType<RenderParagraph>())
            if (p.didExceedMaxLines) p.text.toPlainText(),
        ];
        // A settings row may shorten what's saved; the row opens it in full.
        if (route != '/settings' && route != '/me/style') {
          expect(clipped, isEmpty, reason: '$route on ${size.key}');
        }
      }
    });
  }
}
