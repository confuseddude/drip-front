import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/tryon/tryon_queue.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> containerWith(MockTryOnRepository repo) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: testOverrides(prefs, signedIn: true, tryOns: repo),
    );
    addTearDown(c.dispose);
    return c;
  }

  testWidgets('several fits queue while the user carries on, then finish', (
    tester,
  ) async {
    final c = await containerWith(MockTryOnRepository());
    await c.read(tryOnQueueProvider.future);
    final queue = c.read(tryOnQueueProvider.notifier);
    await queue.enqueue(const TryOnRequest.fit('a'));
    await queue.enqueue(const TryOnRequest.fit('b'));
    var now = c.read(tryOnQueueProvider).requireValue;
    expect(now.waiting.length, 2);
    expect(now.allowance!.remaining, 1);
    expect(now.wearing('a'), isNull);

    for (var i = 0; i < 4; i++) {
      await tester.pump(TryOnQueueController.pollEvery);
    }
    now = c.read(tryOnQueueProvider).requireValue;
    expect(now.waiting, isEmpty);
    expect(now.wearing('a')?.outputUrl, isNotNull);
    expect(now.wearing('b')?.outputUrl, isNotNull);
  });

  testWidgets('a refusal says why and leaves the queue alone', (tester) async {
    final c = await containerWith(MockTryOnRepository(photos: 0));
    await c.read(tryOnQueueProvider.future);
    await expectLater(
      c.read(tryOnQueueProvider.notifier).enqueue(const TryOnRequest.fit('a')),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'no_photo')),
    );
    expect(c.read(tryOnQueueProvider).requireValue.jobs, isEmpty);
  });

  test('new outfit fields parse, and an old backend still works', () {
    final o = Outfit.fromJson({
      'id': 'x',
      'title': 'Cobalt shirt, burnt-orange denim',
      'image': 'full.webp',
      'imageSmall': 'small.webp',
      'tint': '#d3e4f3',
      'palette': [
        {'hex': '#2f4bd6', 'name': 'cobalt'},
        {'hex': 'nope', 'name': 'bad'},
      ],
      'brands': ['snitch'],
      'pieces': [
        {'id': 'g1', 'category': 'top', 'merchant': 'myntra', 'hex': '#2f4bd6'},
      ],
    });
    expect(o.title, 'Cobalt shirt, burnt-orange denim');
    expect(o.thumb, 'small.webp');
    expect(o.tint, 0xFFD3E4F3);
    expect(o.palette.single.name, 'cobalt');
    expect(o.pieces.single.merchant, 'myntra');
    expect(o.copyWith(wornImage: 'me.webp').wornImage, 'me.webp');

    final old = Outfit.fromJson({'id': 'y', 'image': 'full.webp'});
    expect(old.thumb, 'full.webp');
    expect(old.palette, isEmpty);
    expect(old.wornImage, isNull);
  });

  test('a request names exactly one thing to wear', () {
    expect(const TryOnRequest.pieces(['g1', 'g2']).toJson(), {
      'garmentIds': ['g1', 'g2'],
      'kind': 'tryon',
    });
    expect(const TryOnRequest.restage('j1', sceneId: 'cafe').toJson(), {
      'genId': 'j1',
      'sceneId': 'cafe',
      'kind': 'photo',
    });
  });
}
