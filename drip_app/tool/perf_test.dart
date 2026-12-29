// ignore_for_file: invalid_use_of_visible_for_testing_member
// Dev tool: numbers for how quickly Home and the Scroll load.
//
//   flutter test tool/perf_test.dart
//
// A real local web server hands out the catalogue's pictures with
// `Cache-Control: no-cache`, as storage does today, and the fake API answers
// after a fixed delay. It runs in the test VM (debug, no GPU), so compare
// runs with each other, never with a phone.
import 'dart:io';

import 'package:drip/app.dart';
import 'package:drip/core/widgets/drip_image.dart';
import 'package:drip/core/widgets/drip_picture.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/features/home/home_screen.dart';
import 'package:drip/features/scroll/fashion_scroll_screen.dart';
import 'package:drip/routing/app_router.dart';
import 'package:drip/routing/main_shell.dart' show TabDirection;
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as w;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fakes.dart';
import '../test/test_fonts.dart';

const _apiDelay = Duration(milliseconds: 600);

late HttpServer _server;
int _requests = 0;
int _bytes = 0;

Future<void> _serve() async {
  _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  _server.listen((req) async {
    final name = req.uri.pathSegments.last;
    final bytes = await File('test/support/pictures/$name').readAsBytes();
    _requests++;
    _bytes += bytes.length;
    req.response.headers
      ..set('cache-control', 'no-cache')
      ..contentType = ContentType('image', 'webp');
    req.response.add(bytes);
    await req.response.close();
  });
}

Map<String, dynamic> _fit(int i) {
  final base = 'http://127.0.0.1:${_server.port}';
  final n = i.isEven ? 'lime' : 'mint';
  return {
    'id': 'fit_$i',
    'title': 'Fit $i',
    'kind': 'collage',
    'image': '$base/$i/fit_$n.webp',
    'imageSmall': '$base/$i/fit_${n}_small.webp',
    'imageLayer': '$base/$i/fit_${n}_layer.webp',
    'tint': i.isEven ? '#d9e382' : '#d4edd8',
    'price': {'amount': 4000 + i, 'currency': 'INR'},
    'dripRate': 90,
    'pieces': [
      for (var p = 1; p <= 4; p++)
        {
          'id': 'g$i$p',
          'name': 'Piece $p',
          'category': const ['top', 'bottom', 'shoes', 'accessory'][p - 1],
          'brand': 'Snitch',
          'price': {'amount': 1000, 'currency': 'INR'},
          'image': '$base/$i/${n}_$p.webp',
        },
    ],
  };
}

class _SlowFeed extends MockFeedRepository {
  _SlowFeed(List<Outfit> all) : super(outfits: all, pageSize: 10);
  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async {
    await Future<void>.delayed(_apiDelay);
    return FeedPage.fromJson({
      'items': [for (var i = 0; i < 10; i++) _fit(i)],
    });
  }
}

Future<ProviderContainer> _launch(WidgetTester t, SharedPreferences sp) async {
  t.view.physicalSize = const Size(390, 844) * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: testOverrides(sp, signedIn: true, feed: _SlowFeed(const [])),
      retry: (_, _) => null,
      child: const DripApp(),
    ),
  );
  return ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
}

Future<void> _real(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

String _mb(num b) => '${(b / 1e6).toStringAsFixed(2)} MB';
String _kb(num b) => '${(b / 1e3).round()} KB';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('numbers', (t) async {
    HttpOverrides.global = null;
    await t.runAsync(_serve);
    SharedPreferences.setMockInitialValues({'session.onboarded': true});
    final sp = await SharedPreferences.getInstance();
    final cache = PaintingBinding.instance.imageCache;
    // Where the phone would keep pictures between launches.
    final disk = (await t.runAsync(
      () => Directory.systemTemp.createTemp('drip_perf'),
    ))!;
    PictureStore.folder = Future.value(disk);

    Future<void> launch(String name) async {
      cache
        ..clear()
        ..clearLiveImages();
      DripPicture.forgetClient();
      _requests = 0;
      _bytes = 0;
      final c = await _launch(t, sp);
      TabDirection.value = 0;
      c.read(routerProvider).go('/home');
      var waited = 0;
      final shown = find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byWidgetPredicate(
          (x) => x is DripImage && x.source.contains('/fit_'),
        ),
      );
      while (shown.evaluate().isEmpty && waited < 5000) {
        await t.pump(const Duration(milliseconds: 20));
        waited += 20;
      }
      await _real(t);
      debugPrint(
        '$name: fit on Home after $waited ms (API answers in '
        '${_apiDelay.inMilliseconds} ms); $_requests pictures, '
        '${_kb(_bytes)} downloaded; ${_mb(cache.currentSizeBytes)} decoded',
      );
    }

    await launch('first launch ');
    await launch('second launch');

    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    c.read(routerProvider).go('/scroll');
    await _real(t);
    final frames = <int>[];
    for (var s = 0; s < 4; s++) {
      await t.fling(find.byType(PageView), const Offset(0, -500), 1800);
      for (var f = 0; f < 40; f++) {
        final sw = Stopwatch()..start();
        await t.pump(const Duration(milliseconds: 16));
        frames.add(sw.elapsedMicroseconds);
      }
      await _real(t, 6);
    }
    frames.sort();
    debugPrint(
      'reel, 4 swipes: median frame ${frames[frames.length ~/ 2]} us, '
      'p95 ${frames[(frames.length * .95).floor()]} us, '
      'worst ${frames.last} us; ${_mb(cache.currentSizeBytes)} decoded, '
      '${_mb(cache.currentSizeBytes / 10)} per fit seen; '
      '$_requests pictures, ${_kb(_bytes)} since launch',
    );

    var rebuilt = 0;
    w.debugOnRebuildDirtyWidget = (_, _) => rebuilt++;
    await t.tap(
      find
          .descendant(
            of: find.byType(FashionScrollScreen),
            matching: find.bySemanticsLabel('Like'),
          )
          .first,
      warnIfMissed: false,
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 16));
    w.debugOnRebuildDirtyWidget = null;
    debugPrint('like on the reel: $rebuilt widgets rebuilt');

    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    await t.pump(const Duration(seconds: 20));
    await t.runAsync(() async {
      await _server.close(force: true);
      await disk.delete(recursive: true);
    });
  });
}
