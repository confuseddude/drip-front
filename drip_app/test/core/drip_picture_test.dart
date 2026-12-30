import 'dart:io';
import 'dart:typed_data';

import 'package:drip/core/widgets/drip_picture.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pictures are kept on the phone, so none is downloaded twice.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late HttpServer server;
  late int asked;
  final picture = File('assets/images/taylor.webp').readAsBytesSync();

  Future<void> show(WidgetTester t, String url) async {
    imageCache
      ..clear()
      ..clearLiveImages();
    await t.runAsync(() async {
      await precacheImage(DripPicture(url), t.element(find.byType(SizedBox)));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  Future<void> start(WidgetTester t) async {
    HttpOverrides.global = null;
    asked = 0;
    await t.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('drip_pictures');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        asked++;
        r.response.headers.set('cache-control', 'no-cache');
        r.response.add(picture);
        await r.response.close();
      });
      // Made on the real clock: one made on the test's would wait for a pump.
      PictureStore.folder = Future.value(dir);
    });
    DripPicture.forgetClient();
    await t.pumpWidget(const SizedBox());
  }

  Future<void> stop(WidgetTester t) async {
    await t.runAsync(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });
    PictureStore.folder = Future.value();
    DripPicture.forgetClient();
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('a picture is downloaded once, then read from the phone', (
    t,
  ) async {
    await start(t);
    final url = 'http://127.0.0.1:${server.port}/fit.webp';
    await show(t, url);
    await show(t, url);
    expect(asked, 1);
    expect(dir.listSync(), hasLength(1));
    await stop(t);
  });

  testWidgets('a private picture never touches the disk', (t) async {
    await start(t);
    await show(t, 'http://127.0.0.1:${server.port}/me.webp?token=abc');
    expect(asked, 1);
    expect(dir.listSync(), isEmpty);
    await stop(t);
  });

  testWidgets('brought ahead of time, it opens without asking', (t) async {
    await start(t);
    final url = 'http://127.0.0.1:${server.port}/next.webp';
    await t.runAsync(() async {
      // Wanted by two places at once, and again later: one download.
      await [PictureStore.keep(url), PictureStore.keep(url)].wait;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await PictureStore.keep(url);
    });
    await show(t, url);
    expect(asked, 1);
    await stop(t);
  });

  testWidgets('a picture that cannot be had is let go quietly', (t) async {
    await start(t);
    await t.runAsync(() => PictureStore.keep('http://127.0.0.1:1/gone.webp'));
    await PictureStore.keep('assets/images/taylor.webp');
    expect(dir.listSync(), isEmpty);
    await stop(t);
  });

  test("Drip's own pictures are never checked again", () {
    expect(
      PictureStore.neverChanges(
        'https://storage.googleapis.com/drip-media-x/fits/a.webp',
      ),
      isTrue,
    );
    expect(PictureStore.neverChanges('https://cdn.shop.com/a.jpg'), isFalse);
  });

  test('a new token is still the same private picture', () {
    expect(
      DripPicture('https://x/me.webp?token=a'),
      DripPicture('https://x/me.webp?token=b'),
    );
    expect(
      DripPicture('https://x/fit.webp?w=1'),
      isNot(DripPicture('https://x/fit.webp?w=2')),
    );
  });

  test('over the limit, the oldest go first', () async {
    final d = await Directory.systemTemp.createTemp('drip_trim');
    PictureStore.folder = Future.value(d);
    for (var i = 0; i < 4; i++) {
      final f = File('${d.path}/$i');
      await f.writeAsBytes(Uint8List(100));
      await f.setLastModified(DateTime(2026, 1, i + 1));
    }
    await PictureStore.trim(limit: 300);
    final left = [for (final f in d.listSync()) f.uri.pathSegments.last]
      ..sort();
    expect(left, ['2', '3']);
    await d.delete(recursive: true);
    PictureStore.folder = Future.value();
  });
}
