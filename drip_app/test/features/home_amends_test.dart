import 'dart:convert';

import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/models/notice.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/wishlist_repository.dart';
import 'package:drip/features/home/feed_controller.dart';
import 'package:drip/features/home/piece_shelf.dart';
import 'package:drip/features/scroll/fashion_scroll_screen.dart';
import 'package:drip/features/scroll/piece_scroll_screen.dart';
import 'package:drip/features/studio/studio_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';
import '../support/home_scroll.dart';
import '../test_fonts.dart';

/// Home after the 2026-27 amends: today's pick leads, tools live under the
/// bell, creators only when they're real.
void main() {
  setUpAll(loadAppFonts);

  Finder tapNamed(Pattern name) => find.byWidgetPredicate(
    (w) => w is Tap && (w.semanticLabel?.contains(name) ?? false),
  );

  final creatorFit = apiFit('made', {
    'source': 'creator',
    'caption': 'Wore this twice in one day.',
    'creator': {'id': 'u9', 'username': 'maker', 'displayName': 'Maker'},
  });

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('no date line, no board, no tools row, no invented people', (
    t,
  ) async {
    await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one'), apiFit('two')]),
    );
    expect(find.text("Today's pick"), findsOneWidget);
    expect(find.text('Your tools'), findsNothing);
    for (var i = 0; i < 14; i++) {
      for (final gone in [
        'The board',
        'Your tools',
        'New from your people',
        'New on Drip',
      ]) {
        expect(find.textContaining(gone), findsNothing, reason: gone);
      }
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -300));
      await t.pump(const Duration(milliseconds: 200));
    }
    await end(t);
  });

  testWidgets("today's pick opens the reel on it, the rest follow", (t) async {
    await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one'), apiFit('two')]),
    );
    await t.tap(tapNamed('Fit one').first);
    await settle(t, 1200);
    expect(find.byType(FashionScrollScreen), findsOneWidget);
    expect(find.text('Fit one'), findsWidgets);
    await t.fling(find.byType(PageView).first, const Offset(0, -400), 1800);
    await settle(t);
    expect(find.text('Fit two'), findsWidgets);
    await end(t);
  });

  testWidgets('a real creator takes over the frame, and their fit is yours '
      'to remake', (t) async {
    final c = await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one'), creatorFit]),
    );
    await scrollHomeTo(t, find.text('Make your own'), at: 0.6);
    // Not followed by them, so it doesn't claim to be from their people.
    expect(find.text('New on Drip'), findsOneWidget);
    expect(find.text('Maker made this'), findsOneWidget);
    expect(find.text('Shop this fit'), findsOneWidget);
    await t.tap(find.text('Make your own'));
    await settle(t);
    expect(c.read(studioProvider).worn.values.map((p) => p.id), ['g_made']);
    await end(t);
  });

  testWidgets('the bell holds notifications and every tool', (t) async {
    final feed = MockFeedRepository(
      outfits: [apiFit('one')],
      notes: [
        Notice.fromJson({
          'id': '1',
          'type': 'followed',
          'createdAt': '2026-12-28T12:30:00Z',
          'read': false,
          'actor': {'username': 'maker', 'displayName': 'Maker'},
        })!,
      ],
    );
    final c = await bootApp(t, feed: feed);
    await t.tap(find.bySemanticsLabel(RegExp('Notifications and tools')));
    await settle(t);
    expect(find.text('Maker follows you now'), findsOneWidget);
    for (final tool in [
      'Try-ons',
      'Photo studio',
      'Taylor, your stylist',
      'Selfie coordinator',
      'Colour theory',
      'Shop list',
      'Style quiz',
    ]) {
      expect(find.text(tool), findsOneWidget, reason: tool);
    }
    expect(feed.notesRead, isTrue);
    await t.tap(find.text('Try-ons'));
    await settle(t);
    expect(c.read(routerProvider).state.uri.path, '/tryons');
    await end(t);
  });

  testWidgets('a kind of clothes fills the page; tapping it scrolls that kind '
      'only, and a piece can be wished for there', (t) async {
    final wishlist = MockWishlistRepository();
    final c = await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one')]),
      wishlist: wishlist,
    );
    await scrollHomeTo(t, find.byType(KindStage));
    expect(find.text('Tops'), findsOneWidget);
    final stage = t.getSize(find.byType(KindStage).first);
    final screen = t.view.physicalSize / t.view.devicePixelRatio;
    expect(stage.width, screen.width);
    expect(stage.height, greaterThan(screen.height * 0.6));
    await t.tap(tapNamed('See all tops').first, warnIfMissed: false);
    await settle(t, 1200);
    expect(find.byType(PieceScrollScreen), findsOneWidget);
    expect(c.read(routerProvider).state.uri.path, '/pieces/tops');
    await t.tap(tapNamed('to your wishlist').first);
    await settle(t, 400);
    expect(wishlist.items, hasLength(1));
    expect(c.read(wishedPiecesProvider), hasLength(1));
    await t.tap(tapNamed('off your wishlist').first);
    await settle(t, 400);
    expect(wishlist.items, isEmpty);
    await end(t);
  });

  testWidgets('between two kinds of clothes it always ends on a whole one', (
    t,
  ) async {
    await bootApp(t, feed: MockFeedRepository(outfits: [apiFit('one')]));
    Finder stage(PieceKind kind) =>
        find.byWidgetPredicate((w) => w is KindStage && w.kind == kind);
    final list = find.byType(CustomScrollView).first;
    double off(PieceKind kind) =>
        t.getTopLeft(stage(kind)).dy - t.getTopLeft(list).dy;
    Future<void> drag(double by) async {
      await t.drag(list, Offset(0, by));
      await settle(t, 1500);
    }

    bool on(PieceKind kind) =>
        stage(kind).evaluate().isNotEmpty && off(kind).abs() < 1;
    for (var i = 0; i < 12 && !on(PieceKind.tops); i++) {
      await drag(-260);
    }
    expect(off(PieceKind.tops), closeTo(0, 1));
    // (The sample clothes have no bottoms, so shoes are next.) A push on from
    // here takes it to the next one.
    await drag(-260);
    expect(off(PieceKind.shoes), closeTo(0, 1));
    // A nudge isn't a push: back to the same one.
    await drag(-60);
    expect(off(PieceKind.shoes), closeTo(0, 1));
    await drag(60);
    expect(off(PieceKind.shoes), closeTo(0, 1));
    // And the other way.
    await drag(260);
    expect(off(PieceKind.tops), closeTo(0, 1));
    await end(t);
  });

  testWidgets('brand and occasion narrow the feed together', (t) async {
    Map<String, dynamic> by(String brand, String tag) => {
      'brands': [brand],
      'occasions': [tag],
      'tags': [tag],
    };
    final c = await bootApp(
      t,
      feed: MockFeedRepository(
        pageSize: 10,
        outfits: [
          apiFit('a', by('snitch', 'party')),
          apiFit('b', by('zudio', 'party')),
          apiFit('c', by('snitch', 'gym')),
        ],
      ),
    );
    Future<List<String>> ids(FeedFilter f) async {
      c.listen(scrollFeedProvider(f), (_, _) {});
      await settle(t, 600);
      return [
        for (final o in c.read(scrollFeedProvider(f)).requireValue.items) o.id,
      ];
    }

    expect(await ids((occasion: null, brand: 'snitch')), ['a', 'c']);
    final both = await ids((occasion: 'party', brand: 'snitch'));
    expect(both, contains('a'));
    expect(both, isNot(contains('b')));
    await end(t);
  });

  testWidgets("last time's feed shows at once, then the new one takes over", (
    t,
  ) async {
    // The first launch keeps its feed on the phone, without private pictures.
    final feed = _ServerFeed(['old']);
    final first = await bootApp(t, feed: feed);
    final prefs = first.read(sharedPreferencesProvider);
    final kept = prefs.getString('feed.last')!;
    expect(kept, contains('Fit old'));
    expect(kept, isNot(contains('token=')));
    await end(t);

    final slow = _ServerFeed(['new'], wait: const Duration(seconds: 5));
    await bootApp(t, feed: slow, prefs: {'feed.last': kept});
    expect(find.text('Fit old'), findsOneWidget);
    await settle(t, 5000);
    expect(find.text('Fit new'), findsOneWidget);
    expect(find.text('Fit old'), findsNothing);
    await end(t);
  });

  testWidgets('offline, the kept feed stays instead of an error', (t) async {
    final kept = jsonEncode({
      'items': [_ServerFeed.json('old')],
    });
    await bootApp(
      t,
      feed: _ServerFeed(const [], offline: true),
      prefs: {'feed.last': kept},
    );
    await settle(t, 1000);
    expect(find.text('Fit old'), findsOneWidget);
    await end(t);
  });
}

class _ServerFeed extends MockFeedRepository {
  _ServerFeed(
    this.ids, {
    this.wait = const Duration(milliseconds: 100),
    this.offline = false,
  });
  final List<String> ids;
  final Duration wait;
  final bool offline;

  static Map<String, dynamic> json(String id) => {
    'id': id,
    'title': 'Fit $id',
    'image': 'assets/images/builder_model.jpg',
    'wornImage': 'https://x/me.webp?token=secret',
  };

  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async {
    await Future<void>.delayed(wait);
    if (offline) throw const ApiException(0, 'offline');
    return FeedPage.fromJson({
      'items': [for (final id in ids) json(id)],
    });
  }
}
