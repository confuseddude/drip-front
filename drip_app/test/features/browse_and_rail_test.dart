import 'dart:io';

import 'package:drip/core/widgets/auto_pager.dart';
import 'package:drip/core/widgets/line_icon.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/features/brands/brand_logo.dart';
import 'package:drip/features/home/feed_filters.dart';
import 'package:drip/features/scroll/fashion_scroll_screen.dart';
import 'package:drip/features/scroll/reel_parts.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';
import '../test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('every button beside a fit is the same size, in one line', (
    t,
  ) async {
    final c = await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one')]),
    );
    c.read(routerProvider).go('/scroll');
    await settle(t, 1200);
    final rail = find.descendant(
      of: find.byType(FashionScrollScreen),
      matching: find.byType(RailButton),
    );
    expect(rail, findsNWidgets(5));
    final boxes = [for (var i = 0; i < 5; i++) t.getRect(rail.at(i))];
    expect(boxes.map((b) => b.size).toSet(), hasLength(1));
    expect(boxes.map((b) => b.center.dx).toSet(), hasLength(1));
    final icons = t.widgetList<DripIcon>(
      find.descendant(of: rail, matching: find.byType(DripIcon)),
    );
    expect(icons.map((i) => i.size).toSet(), {RailButton.iconSize});
    // None is switched on, so none stands out.
    expect(icons.map((i) => i.color).toSet(), hasLength(1));
    expect(icons.map((i) => i.icon), contains(LineIcon.share));
    await end(t);
  });

  testWidgets('one control browses occasions and brands, and they combine', (
    t,
  ) async {
    final c = await bootApp(
      t,
      feed: MockFeedRepository(outfits: [apiFit('one')]),
    );
    c.read(routerProvider).go('/scroll');
    await settle(t, 1200);
    expect(find.text('Any occasion'), findsNothing);
    expect(find.text('Any brand'), findsNothing);
    await t.tap(find.text('Browse'));
    await settle(t);
    expect(find.text('Occasions'), findsOneWidget);
    await t.tap(find.text('Date night'));
    await settle(t, 1200);
    expect(c.read(routerProvider).state.uri.queryParameters, {
      'occasion': 'date-night',
    });

    final brands = c.read(fitBrandsProvider);
    if (brands.isNotEmpty) {
      await t.tap(find.text('Date night').first);
      await settle(t);
      await t.tap(find.text('Brands'));
      await settle(t);
      await t.tap(find.byType(BrandTile).first);
      await settle(t, 1200);
      expect(c.read(routerProvider).state.uri.queryParameters, {
        'occasion': 'date-night',
        'brand': brands.first.id,
      });
    }
    await end(t);
  });

  test('every logo we say we have is in the app', () {
    final files = Directory('assets/brands/logos')
        .listSync()
        .map((f) => f.uri.pathSegments.last.replaceAll('.webp', ''))
        .toSet();
    expect(files, isNotEmpty);
    for (final id in files) {
      expect(hasBrandLogo(id), isTrue, reason: id);
    }
    expect(brandIdOf('Jack & Jones'), 'jack-jones');
    expect(brandIdOf('Ray-Ban'), 'ray-ban');
    expect(brandIdOf('The Bear House'), 'the-bear-house');
  });

  group('pages that turn by themselves', () {
    Future<int Function()> pager(WidgetTester t, {bool still = false}) async {
      var at = 0;
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            disableAnimations: still,
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AutoPager(
              count: 3,
              every: const Duration(seconds: 2),
              onPage: (i) => at = i,
              itemBuilder: (_, i) => Text('page $i'),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 800));
      return () => at;
    }

    Future<void> turn(WidgetTester t) async {
      // Two seconds, with the page turn (at 1.2) finished inside them.
      await t.pump(const Duration(milliseconds: 1200));
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 100));
    }

    testWidgets('go round and round', (t) async {
      final at = await pager(t);
      final seen = <int>[];
      for (var i = 0; i < 4; i++) {
        await turn(t);
        seen.add(at());
      }
      expect(seen, [1, 2, 0, 1]);
    });

    testWidgets('stay put under a finger', (t) async {
      final at = await pager(t);
      final finger = await t.startGesture(const Offset(400, 300));
      await turn(t);
      await turn(t);
      expect(at(), 0);
      await finger.up();
      await t.pump(const Duration(milliseconds: 800));
      await turn(t);
      expect(at(), 1);
    });

    testWidgets('stay put with reduced motion on', (t) async {
      final at = await pager(t, still: true);
      await turn(t);
      await turn(t);
      expect(at(), 0);
    });
  });
}
