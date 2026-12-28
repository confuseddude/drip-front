import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/settings/privacy_policy_screen.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/onboarding.dart';
import '../test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => storeApps = FakePhone());
  tearDown(() => storeApps = const ChannelStoreApps());

  Future<void> open(
    WidgetTester t,
    String route, {
    MockAccountRepository? account,
    MockTryOnRepository? tryOns,
  }) async {
    await boot(
      t,
      signedIn: true,
      account: account,
      tryOns: tryOns,
      picker: (_) async => testPhoto(),
      prefs: {'session.onboarded': true, 'onboarding.flow': fullPicks},
    );
    container.read(routerProvider).go(route);
    await settle(t, 1200);
  }

  group('plans', () {
    testWidgets('the server’s names and limits, no price and nothing to buy', (
      t,
    ) async {
      final tryOns = MockTryOnRepository();
      await open(t, '/plans', tryOns: tryOns);
      expect(find.text('2 TRY-ONS LEFT'), findsOneWidget);
      final plans = (await container.read(metaProvider.future)).plans;
      expect(plans, hasLength(3));
      final list = find.byType(Scrollable).first;
      for (final p in plans) {
        await t.scrollUntilVisible(
          find.text(p.name.toUpperCase()),
          200,
          scrollable: list,
        );
      }
      await t.drag(list, const Offset(0, 3000));
      await settle(t, 300);
      expect(find.text('Your plan'), findsOneWidget);
      expect(find.text('Price soon'), findsWidgets);
      expect(find.textContaining('₹'), findsNothing);
      for (final word in ['Buy', 'Upgrade', 'Subscribe', 'Pay']) {
        expect(find.textContaining(word), findsNothing);
      }

      await tapText(t, 'Tell me when');
      expect(tryOns.interest, ['pro']);
      expect(find.text('You’re on the list. We’ll tell you.'), findsOneWidget);
      // Remembered on this phone.
      expect(container.read(localStoreProvider).planInterest, {'pro'});
    });

    testWidgets('out of try-ons: says so, and when they come back', (t) async {
      await open(
        t,
        '/plans',
        account: MockAccountRepository(
          tryOns: TryOnAllowance(
            used: 3,
            limit: 3,
            resetsAt: DateTime(2027, 1, 1),
          ),
        ),
      );
      expect(find.text('THAT’S ALL YOUR TRY-ONS'), findsOneWidget);
      expect(find.textContaining('refill on 1 January'), findsOneWidget);
    });

    testWidgets('Settings leads to it', (t) async {
      await open(t, '/settings');
      await tapText(t, '2 try-ons left', 900);
      expect(find.text('PLANS'), findsOneWidget);
    });
  });

  group('my photos and model', () {
    testWidgets('seen from Settings, and deleted for good', (t) async {
      final tryOns = MockTryOnRepository();
      await open(t, '/settings', tryOns: tryOns);
      await tapText(t, 'My photos and model', 900);
      expect(find.text('THIS IS YOUR MODEL'), findsOneWidget);

      await tapText(t, 'Delete my photos and model');
      expect(find.text('DELETE YOUR PHOTOS?'), findsOneWidget);
      // Backing out deletes nothing.
      await tapText(t, 'CANCEL');
      expect(tryOns.photos, 1);

      await tapText(t, 'Delete my photos and model');
      await tapText(t, 'DELETE', 1200);
      expect(tryOns.photos, 0);
      expect(tryOns.consented, isFalse);
      expect(find.text('SEE IT ON YOU'), findsOneWidget);
      await settle(t, 3000);
    });

    testWidgets('making a new one asks for the yes again', (t) async {
      final tryOns = MockTryOnRepository(
        consented: false,
        photos: 0,
        model: const UserModel(),
      );
      await open(t, '/me/model', tryOns: tryOns);
      await tapText(t, 'Front');
      await tapText(t, 'Choose from your photos');
      await tapText(t, 'Use these photos');
      expect(tryOns.photos, 0);
      await t.tap(find.textContaining('I’m 18 or older'));
      await settle(t, 300);
      await tapText(t, 'Use these photos', 1200);
      expect(tryOns.photos, 1);
      expect(find.text('THIS IS YOUR MODEL'), findsOneWidget);
    });
  });

  testWidgets('who sees the wishlist, and a private account', (t) async {
    final account = MockAccountRepository();
    await open(t, '/settings', account: account);
    await tapText(t, 'My wishlist');
    await tapText(t, 'Only me', 900);
    expect((await account.me()).wishlistVisibility, 'private');
    await settle(t, 3000);
    await tapText(t, 'Private account', 900);
    expect((await account.me()).isPrivate, isTrue);
    await settle(t, 3000);
  });

  test('the privacy policy says what really happens to photos', () {
    final all = [
      PrivacyPolicy.intro,
      for (final s in PrivacyPolicy.sections) ...[
        s.title,
        ?s.body,
        for (final (a, b) in s.points) '$a $b',
      ],
    ].join('\n');
    for (final must in [
      'Try-on photos are uploaded',
      'private storage',
      'Vertex AI',
      'visible to you and nobody else',
      'until you delete them',
      '18 or older',
      'Selfie Coordinator shots stay on your phone',
      'skin tone',
      'Cuelinks',
      'wishlist',
    ]) {
      expect(all, contains(must));
    }
    // The old promise, true only of the Selfie Coordinator now.
    expect(all.toLowerCase(), isNot(contains('selfies never leave')));
  });
}
