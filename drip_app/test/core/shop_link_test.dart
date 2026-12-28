import 'dart:io';

import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/features/outfits/shop_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/onboarding.dart' show FakePhone;

const _browser = MethodChannel('plugins.flutter.io/url_launcher');
const _apps = MethodChannel('drip/store_apps');

/// A Cuelinks link as the backend builds it (`cuelinks/links.ts`).
const _tracked =
    'https://linksredirect.com/?cid=1&source=linkkit&subid=feed'
    '&url=https%3A%2F%2Fwww.myntra.com%2Fshirts%2F1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Map<Object?, Object?>> launched;
  late bool browserWorks;

  setUp(() {
    launched = [];
    browserWorks = true;
    messenger.setMockMethodCallHandler(_browser, (call) async {
      if (call.method == 'launch') {
        launched.add(call.arguments as Map);
        return browserWorks;
      }
      return true;
    });
  });
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(_browser, null)
      ..setMockMethodCallHandler(_apps, null);
    storeApps = const ChannelStoreApps();
    debugDefaultTargetPlatformOverride = null;
  });

  /// Went to the browser, not an in-app web view.
  void expectBrowser(String url) {
    expect(launched, hasLength(1));
    expect(launched.single['url'], url);
    expect(launched.single['useWebView'], isFalse);
    expect(launched.single['useSafariVC'], isFalse);
  }

  test('a store page opens in that store’s app when it’s installed', () async {
    final phone = FakePhone(has: {'com.myntra.android'});
    storeApps = phone;
    expect(await openShopLink('https://www.myntra.com/shirts/1'), isTrue);
    expect(phone.opened.single.$1, 'com.myntra.android');
    expect(
      phone.opened.single.$2.toString(),
      'https://www.myntra.com/shirts/1',
    );
    expect(launched, isEmpty);
  });

  test('without the app it opens in the browser', () async {
    storeApps = FakePhone();
    expect(await openShopLink('https://www.myntra.com/shirts/1'), isTrue);
    expectBrowser('https://www.myntra.com/shirts/1');
  });

  test(
    'a page the installed app won’t take falls back to the browser',
    () async {
      final phone = FakePhone(has: {'co.shopney.snitch'}, takes: false);
      storeApps = phone;
      expect(await openShopLink('https://www.snitch.com/pages/size'), isTrue);
      expect(phone.opened, isEmpty);
      expectBrowser('https://www.snitch.com/pages/size');
    },
  );

  test('a tracking link is never unwrapped or pushed at the app: the browser '
      'loads it, so the commission counts', () async {
    final phone = FakePhone(has: {'com.myntra.android'});
    storeApps = phone;
    expect(await openShopLink(_tracked, merchant: 'myntra'), isTrue);
    expect(phone.opened, isEmpty);
    expectBrowser(_tracked);
  });

  test('a look-alike domain isn’t the store', () async {
    final phone = FakePhone(has: {'com.myntra.android'});
    storeApps = phone;
    await openShopLink('https://notmyntra.com/x');
    await openShopLink('https://myntra.com.evil.example/x');
    expect(phone.opened, isEmpty);
    expect(launched, hasLength(2));
  });

  test('only web links open, and a failure is reported', () async {
    expect(await openShopLink('intent://x#Intent;end'), isFalse);
    expect(await openShopLink('javascript:alert(1)'), isFalse);
    expect(await openShopLink('not a link'), isFalse);
    expect(launched, isEmpty);
    browserWorks = false;
    expect(await openShopLink('https://example.com'), isFalse);
  });

  group('the Android side', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    test('no activity for the page (setPackage finds none): browser', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(_apps, (call) async {
        calls.add(call);
        return false; // what MainActivity answers on ActivityNotFoundException
      });
      expect(await openShopLink('https://www.ajio.com/help'), isTrue);
      expect(calls.single.method, 'open');
      expect(calls.single.arguments, {
        'package': 'com.ril.ajio',
        'url': 'https://www.ajio.com/help',
      });
      expectBrowser('https://www.ajio.com/help');
    });

    test('a channel error is not a dead end either', () async {
      messenger.setMockMethodCallHandler(
        _apps,
        (_) async => throw PlatformException(code: 'boom'),
      );
      expect(await openShopLink('https://www.ajio.com/p/1'), isTrue);
      expectBrowser('https://www.ajio.com/p/1');
      expect(await const ChannelStoreApps().installed(['x']), isEmpty);
    });

    test('an app that takes the page keeps it', () async {
      messenger.setMockMethodCallHandler(_apps, (_) async => true);
      expect(await openShopLink('https://www.ajio.com/p/1'), isTrue);
      expect(launched, isEmpty);
    });
  });

  testWidgets('the shop buttons go through it', (t) async {
    final phone = FakePhone(has: {'com.myntra.android'});
    storeApps = phone;
    late BuildContext context;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    await openStoreLink(context, 'https://www.myntra.com/shirts/1');
    expect(phone.opened, hasLength(1));
    await openStoreLink(context, _tracked);
    expectBrowser(_tracked);
  });

  test('the manifest names every store app we look for, and nothing asks to '
      'see all of them', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final named = RegExp(r'<package android:name="([^"]+)"')
        .allMatches(manifest)
        .map((m) => m[1])
        .toSet();
    expect(named, {for (final a in knownStoreApps) a.androidPackage});
    expect(
      manifest,
      isNot(
        contains(
          '<uses-permission android:name="android.permission.QUERY_ALL_PACKAGES"',
        ),
      ),
    );
  });
}
