import 'package:drip/core/config/env.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';
import '../test_fonts.dart';

/// Share, from the rail: the link is right, and it never does nothing.
void main() {
  setUpAll(loadAppFonts);
  const id = '0f8fad5b-d9cb-469f-a165-70867728950e';
  const link = '/f/0TMXp8QPR6yGvKuV2GZQ10';
  late List<String> copied;

  Future<void> open(WidgetTester t) async {
    copied = [];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    // A phone with nothing to open either of them.
    for (final plugin in [
      'plugins.flutter.io/url_launcher',
      'dev.fluttercommunity.plus/share',
    ]) {
      t.binding.defaultBinaryMessenger.setMockMessageHandler(
        plugin,
        (_) async => null,
      );
    }
    final c = await bootApp(t, feed: MockFeedRepository(outfits: [apiFit(id)]));
    c.read(routerProvider).go('/scroll');
    await settle(t, 1200);
    await t.tap(
      find.byWidgetPredicate((w) => w is Tap && w.semanticLabel == 'Share'),
    );
    await settle(t);
    expect(find.text('Send this fit'), findsOneWidget);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  test('links go to the web, which has the page, not to the API', () {
    expect(Env.shareBaseUrl, contains('drip-web'));
  });

  testWidgets('Copy link copies the public page', (t) async {
    await open(t);
    await t.tap(find.text('Copy link'));
    await settle(t);
    expect(copied.single, endsWith(link));
    expect(copied.single, startsWith('https://drip-web.'));
    expect(find.text('Link copied.'), findsOneWidget);
    await end(t);
  });

  testWidgets('no WhatsApp and no share sheet: the link is copied and it says '
      'so', (t) async {
    await open(t);
    await t.tap(find.text('WhatsApp'));
    await settle(t);
    expect(copied.single, endsWith(link));
    expect(find.textContaining('the link is copied instead'), findsOneWidget);
    await end(t);
  });
}
