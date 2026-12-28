import 'package:drip/app.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/models/account.dart';
import 'package:drip/data/models/meta.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/models/worn.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/social_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/data/repositories/wardrobe_repository.dart';
import 'package:drip/data/repositories/wishlist_repository.dart';
import 'package:drip/features/wardrobe/calendar_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../test_fonts.dart';

/// Profile, wishlist, wardrobe and calendar as someone uses them.
void main() {
  setUpAll(loadAppFonts);
  late ProviderContainer c;

  Future<void> settle(WidgetTester t, [int ms = 1200]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester t,
    String path, {
    MockWardrobeRepository? wardrobe,
    WishlistRepository? wishlist,
    SocialRepository? social,
    TryOnRepository? tryOns,
    AccountRepository? account,
  }) async {
    SharedPreferences.setMockInitialValues({'session.onboarded': true});
    final sp = await SharedPreferences.getInstance();
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(
            sp,
            signedIn: true,
            wardrobe: wardrobe,
            wishlist: wishlist,
            social: social,
            tryOns: tryOns,
            account: account,
          ),
          todayProvider.overrideWithValue(DateTime(2026, 12, 28)),
        ],
        retry: (_, _) => null,
        child: const DripApp(),
      ),
    );
    c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    await settle(t, 3400);
    c.read(routerProvider).go(path);
    await settle(t);
  }

  Finder labelled(String text) => find.byWidgetPredicate(
    (w) => w is Tap && (w.semanticLabel?.startsWith(text) ?? false),
  );

  testWidgets('calendar: plan tomorrow, see it, take it off', (t) async {
    final repo = MockWardrobeRepository();
    await open(t, '/wardrobe', wardrobe: repo);
    await t.tap(labelled('Calendar'));
    await settle(t);
    expect(find.text('December'), findsOneWidget);
    expect(find.text('Tap a day to add a fit'), findsOneWidget);

    await t.tap(labelled('Tomorrow'));
    await settle(t);
    expect(find.text('What are you wearing?'), findsOneWidget);
    await t.ensureVisible(find.text('Pieces'));
    await settle(t, 300);
    await t.tap(find.text('Pieces'));
    await settle(t, 600);
    final tiles = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Tap),
    );
    await t.tap(tiles.at(0));
    await t.tap(tiles.at(1));
    await settle(t, 400);
    await t.tap(find.text('Add these 2 pieces'));
    await settle(t);

    expect(repo.wornLog.single.planned, isTrue);
    expect(repo.wornLog.single.day, DateTime(2026, 12, 29));
    expect(repo.wornLog.single.itemIds, hasLength(2));
    expect(find.text('1 planned'), findsOneWidget);

    await t.tap(labelled('Tomorrow, planned'));
    await settle(t);
    await t.tap(find.text('Take it off'));
    await settle(t);
    expect(repo.wornLog, isEmpty);
  });

  testWidgets('a past day is logged as worn', (t) async {
    final repo = MockWardrobeRepository();
    await open(t, '/wardrobe/calendar/2026-12-20', wardrobe: repo);
    expect(find.text('What did you wear?'), findsOneWidget);
    await t.tap(find.text('Saved'));
    await settle(t, 600);
    await t.tap(
      find
          .descendant(of: find.byType(GridView), matching: find.byType(Tap))
          .first,
    );
    await settle(t);
    expect(repo.wornLog.single.planned, isFalse);
    expect(repo.wornLog.single.fitId, isNotNull);
  });

  testWidgets("yesterday's plan is asked about once, on the wardrobe", (
    t,
  ) async {
    final repo = MockWardrobeRepository()
      ..wornLog.add(
        WearEntry(
          id: 'p',
          day: DateTime(2026, 12, 27),
          planned: true,
          itemIds: const ['w_biker'],
        ),
      );
    await open(t, '/wardrobe', wardrobe: repo);
    expect(find.text('Did you wear it yesterday?'), findsOneWidget);
    await t.tap(find.text('I did'));
    await settle(t);
    expect(repo.wornLog.single.planned, isFalse);
    expect(find.text('Did you wear it yesterday?'), findsNothing);
  });

  testWidgets('You: no pictures yet says how to get one, and never says 3D', (
    t,
  ) async {
    await open(
      t,
      '/wardrobe?show=you',
      tryOns: MockTryOnRepository(photos: 0, model: const UserModel()),
    );
    expect(find.text('See yourself in it'), findsOneWidget);
    expect(find.text('Add my photos'), findsOneWidget);
    expect(find.textContaining('3D'), findsNothing);
  });

  testWidgets('You: a model with three sides shows front, side and back', (
    t,
  ) async {
    const img = 'assets/images/builder_model.jpg';
    await open(
      t,
      '/wardrobe?show=you',
      tryOns: MockTryOnRepository(
        model: const UserModel(
          status: 'ready',
          imageUrl: img,
          views: [img, img, img],
        ),
      ),
    );
    expect(find.text('Front'), findsOneWidget);
    await t.tap(labelled('Back').last);
    await settle(t);
    expect(find.text('Back'), findsOneWidget);
    expect(find.textContaining('3D'), findsNothing);
  });

  testWidgets('wishlist: add by hand, with a link that is checked', (t) async {
    final list = MockWishlistRepository();
    await open(t, '/wishlist', wishlist: list);
    await t.tap(find.text('Add something').first);
    await settle(t);
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'Suede trainers');
    await t.enterText(fields.at(1), 'shop.in/trainers');
    await settle(t, 300);
    await t.tap(find.text('Add it'));
    await settle(t);
    expect(list.items.single.title, 'Suede trainers');
    expect(list.items.single.buyUrl, 'https://shop.in/trainers');
    expect(find.text('Suede trainers'), findsOneWidget);
  });

  testWidgets("a private wishlist says so on someone else's profile", (
    t,
  ) async {
    await open(
      t,
      '/u/sofiamae/wishlist',
      wishlist: MockWishlistRepository()..visibility = 'private',
    );
    expect(t.takeException(), isNull);
    expect(find.text('Kept to themselves'), findsOneWidget);
  });

  testWidgets('photo studio: a free plan is told before the tap', (t) async {
    final tryOns = MockTryOnRepository();
    await open(t, '/photoshoot', account: _Plans('free'), tryOns: tryOns);
    // The plain backdrop is an ordinary try-on, so it's open to everyone.
    expect(find.text('Take the picture'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-320, 0));
    await settle(t);
    expect(find.textContaining('come with Main Look'), findsOneWidget);
    expect(find.text('See Main Look'), findsOneWidget);
    expect(find.text('Take the picture'), findsNothing);
    expect(tryOns.jobs, isEmpty);
  });

  testWidgets('photo studio: the plan that has it just takes the picture', (
    t,
  ) async {
    await open(t, '/photoshoot', account: _Plans('pro'));
    await t.drag(find.byType(PageView), const Offset(-320, 0));
    await settle(t);
    expect(find.text('Take the picture'), findsOneWidget);
    expect(find.text('See Main Look'), findsNothing);
  });

  testWidgets('a new profile invents nothing', (t) async {
    await open(t, '/me', account: _Fresh(), social: MockSocialRepository());
    expect(t.takeException(), isNull);
    // No sample people or made-up counts.
    expect(find.textContaining('12.4K'), findsNothing);
    expect(find.text('0'), findsWidgets);
  });
}

class _Fresh extends MockAccountRepository {
  @override
  Future<Account> me() async =>
      const Account(id: 'me', genCreditsRemaining: 3, username: 'newbie');
}

class _Plans extends MockAccountRepository {
  _Plans(this.plan);
  final String plan;

  @override
  Future<Account> me() async =>
      Account(id: 'me', genCreditsRemaining: 3, planId: plan);

  @override
  Future<AppMeta> meta() async => AppMeta.fromJson({
    'occasions': const [],
    'scenes': const [
      {'id': 'studio', 'label': 'Studio'},
      {'id': 'cafe', 'label': 'Cafe'},
    ],
    'plans': const [
      {'id': 'free', 'name': 'Drip'},
      {'id': 'pro', 'name': 'Main Look'},
    ],
  });
}
