import 'dart:convert';

import 'package:drip/app.dart';
import 'package:drip/core/widgets/brand.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/features/home/feed_controller.dart';
import 'package:drip/features/outfits/outfit_controller.dart';
import 'package:drip/features/session/session_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'test_fonts.dart';
import 'support/home_scroll.dart';

/// Pumps in small steps: the app has looping animations, so `pumpAndSettle`
/// would never return.
Future<void> settle(WidgetTester t, [int ms = 700]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapText(WidgetTester t, String text, {bool warn = true}) async {
  final f = find.text(text);
  expect(f, findsWidgets, reason: 'expected to find "$text"');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first, warnIfMissed: warn);
  await settle(t);
}

void main() {
  late ProviderContainer container;

  setUpAll(loadAppFonts);

  Future<void> boot(
    WidgetTester t, {
    Map<String, Object> prefs = const {},
    bool signedIn = false,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: testOverrides(sp, signedIn: signedIn),
        retry: (_, _) => null,
        child: const DripApp(),
      ),
    );
    container = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  }

  testWidgets('back again, Home is the first thing: no logo to sit through', (
    t,
  ) async {
    final feed = jsonEncode({'items': <Object>[], 'nextCursor': null});
    await boot(t, prefs: {'feed.last': feed}, signedIn: true);
    String at() => container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    expect(at(), Routes.home);
    await settle(t, 1500);

    // Someone still in onboarding carries on there instead.
    await t.pumpWidget(const SizedBox());
    await boot(
      t,
      prefs: {'feed.last': feed, 'onboarding.firstRun': true},
      signedIn: true,
    );
    expect(at(), Routes.splash);
    await t.pumpWidget(const SizedBox());
    await settle(t, 1500);
  });

  testWidgets('onboarding → sign in → home → like → settings → logout', (
    t,
  ) async {
    await boot(t);

    // Splash runs its launch sequence, then lands on the welcome: the
    // brand's opening line, and the way in.
    expect(find.byType(DripWordmark), findsOneWidget);
    await settle(t, 3200);
    expect(find.text('Find my fits'), findsOneWidget);
    await tapText(t, 'Find my fits');

    // The questions themselves are covered in onboarding_flow_test.dart.
    await tapText(t, 'Women’s');
    await settle(t, 700);
    expect(container.read(onboardingProvider).gender, 'female');
    await tapText(t, 'Minimal');
    await tapText(t, 'Next');
    await tapText(t, 'Cream');
    await tapText(t, 'Next');
    await tapText(t, 'Skip');
    expect(container.read(sessionProvider).signedIn, isFalse);
    await tapText(t, 'Continue with Google');
    await settle(t, 1500);
    expect(container.read(sessionProvider).signedIn, isTrue);
    for (var i = 0; i < 6; i++) {
      await tapText(t, 'Skip');
    }
    await settle(t, 1500);
    final account = await container.read(accountRepositoryProvider).me();
    expect(account.onboardingPrefs['moods'], ['minimal']);
    expect(account.onboardingPrefs['colours'], ['cream']);
    expect(account.onboardingPrefs['gender'], 'female');
    expect(account.styleTags, ['minimal']);

    // First fits, then the feed; Home is a tab away.
    await tapText(t, 'Open my feed');
    await settle(t, 900);
    container.read(routerProvider).go('/home');
    await settle(t, 900);

    // Home feed.
    expect(find.text("Today's pick"), findsOneWidget);
    await scrollHomeTo(t, find.text('Shop by occasion'));
    expect(find.text('Shop by occasion'), findsOneWidget);

    // Like the first fit in the Fashion Scroll, then come back Home.
    final first = container.read(feedProvider).requireValue.items.first;
    final wasLiked = container.read(fitMarksProvider).isLiked(first.id);
    container.read(routerProvider).go('/scroll');
    await settle(t, 900);
    await t.tap(
      find
          .byWidgetPredicate(
            (w) =>
                w is Tap && w.semanticLabel == (wasLiked ? 'Unlike' : 'Like'),
          )
          .first,
    );
    await settle(t);
    expect(container.read(fitMarksProvider).isLiked(first.id), !wasLiked);
    container.read(routerProvider).go('/home');
    await settle(t, 900);

    // Settings, and logout returns to the welcome with nothing left behind.
    container.read(routerProvider).go('/settings');
    await settle(t, 1200);
    expect(find.text('SETTINGS'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Log out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(t, 'Log out');
    expect(find.text('LOG OUT?'), findsOneWidget);
    await tapText(t, 'LOG OUT');
    await settle(t, 1200);
    expect(container.read(sessionProvider).signedIn, isFalse);
    expect(find.text('Find my fits'), findsOneWidget);
    expect(container.read(sharedPreferencesProvider).getKeys(), isEmpty);
  });

  testWidgets('signed-in users skip onboarding; guards protect app routes', (
    t,
  ) async {
    await boot(t, signedIn: true, prefs: {'session.onboarded': true});
    await settle(t, 3200);
    expect(find.text("Today's pick"), findsOneWidget);
  });

  testWidgets(
    'signed-out users are redirected to welcome from protected routes',
    (t) async {
      await boot(t);
      await settle(t, 3200);
      container.read(routerProvider).go('/wardrobe');
      await settle(t, 800);
      expect(find.text('Find my fits'), findsOneWidget);
    },
  );
}
