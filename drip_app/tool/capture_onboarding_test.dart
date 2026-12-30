// Dev tool: renders every onboarding, sign-in, plans, settings and photo
// screen to PNG (real fonts and assets), without a device.
//
//   flutter test tool/capture_onboarding_test.dart --dart-define=OUT=C:/dir
//
// Not part of the shipped app or the regular test run.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drip/app.dart';
import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/onboarding/model_photos.dart';
import 'package:drip/features/session/session_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fakes.dart';
import '../test/support/onboarding.dart' show ReasonedFeed;
import '../test/test_fonts.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/shots');

final _key = GlobalKey();

Future<void> _settle(WidgetTester t, {int ms = 900}) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await _settle(t);
  await t.runAsync(() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$_out/$name.png');
    await f.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

const _picks =
    '{"gender":"female","moods":["streetwear","vintage"],'
    '"colours":["jet","olive"],"avoidColours":["blush"],'
    '"occasions":["concert","university"],"brands":["Snitch","Urban Monkey"],'
    '"budget":2500,"shoppingApps":["myntra","snitch"],"fit":"oversized",'
    '"sizes":{"top":"M","bottom":"30","waistIn":30,"shoe":"UK 7","heightCm":168},'
    '"undertone":"warm","skinTone":"monk-6"}';

class _Phone implements StoreApps {
  @override
  Future<Set<String>> installed(Iterable<String> packages) async => {
    for (final p in packages)
      if (p.contains('myntra') || p.contains('snitch')) p,
  };

  @override
  Future<bool> openIn(String package, Uri url) async => true;
}

late ProviderContainer _c;

Future<void> _boot(
  WidgetTester t, {
  Map<String, Object> prefs = const {},
  bool signedIn = false,
  Size size = const Size(390, 844),
  DripSkin skin = DripSkin.retroCyber,
  double text = 1,
  AccountRepository? account,
  TryOnRepository? tryOns,
}) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({'settings.skin': skin.id, ...prefs});
  final sp = await SharedPreferences.getInstance();
  storeApps = _Phone();
  final photo = File('assets/onboarding/fit-03.webp').readAsBytesSync();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = text;
  // A clean start, even when a test boots twice.
  await t.pumpWidget(const SizedBox());
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: ProviderScope(
        overrides: [
          ...testOverrides(
            sp,
            signedIn: signedIn,
            account: account,
            tryOns: tryOns,
            feed: ReasonedFeed(),
          ),
          modelPhotoPickerProvider.overrideWithValue(
            (_) async => XFile.fromData(photo, name: 'me.webp'),
          ),
        ],
        retry: (_, _) => null,
        child: const DripApp(),
      ),
    ),
  );
  _c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  await _settle(t, ms: 2200);
}

Map<String, Object> _at(String step, {bool rest = false}) => {
  'onboarding.step': step,
  'onboarding.flow': _picks,
  if (rest) 'onboarding.firstRun': true,
};

const _after = ['brands', 'spend', 'apps', 'sizes', 'skin', 'photos', 'fits'];

/// A test with real, soft shadows (flutter_test draws them solid).
void _test(
  String name,
  Future<void> Function(WidgetTester t) body, {
  Timeout? timeout,
}) => testWidgets(name, (t) async {
  debugDisableShadows = false;
  try {
    await body(t);
  } finally {
    debugDisableShadows = true;
  }
}, timeout: timeout);

void main() {
  setUpAll(() async {
    await loadAppFonts();
    final f = File(
      'C:/Users/Vighnesh/flutter/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    await (FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.sublistView(await f.readAsBytes()))))
        .load();
  });

  _test('first questions, empty', (t) async {
    await _boot(t);
    await _shot(t, '01_welcome');
    await t.tap(find.text('Find my fits'));
    await _shot(t, '02_who');
    await _boot(
      t,
      prefs: {
        'onboarding.step': 'style',
        'onboarding.flow': '{"gender":"male"}',
      },
    );
    await _shot(t, '03_style_empty');
  });

  _test('first questions, answered', (t) async {
    for (final (i, s) in ['style', 'colours', 'occasions', 'keep'].indexed) {
      await _boot(t, prefs: _at(s));
      await _shot(t, '0${i + 4}_$s');
      await t.pumpWidget(const SizedBox());
    }
  });

  _test('after sign-in', (t) async {
    for (final (i, s) in _after.indexed) {
      await _boot(t, signedIn: true, prefs: _at(s, rest: true));
      if (s == 'fits') await _settle(t, ms: 1500);
      await _shot(t, '${(i + 8).toString().padLeft(2, '0')}_$s');
      if (s == 'photos') {
        await _c.read(modelPhotosProvider.notifier).add(ImageSource.gallery);
        _c.read(modelPhotosProvider.notifier).agree(true);
        await _shot(t, '13_photos_ready');
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  _test('returning and sign-in', (t) async {
    await _boot(t);
    _c.read(routerProvider).go('/signin');
    await _shot(t, '20_signin');
    await _boot(
      t,
      prefs: {..._at('keep'), 'onboarding.pending': true},
      signedIn: true,
      account: MockAccountRepository(
        onboardingPrefs: const {
          'gender': 'female',
          'moods': ['minimal'],
        },
      ),
    );
    _c.read(picksSyncProvider);
    await _shot(t, '21_saved_picks');
  });

  _test('settings', (t) async {
    await _boot(
      t,
      signedIn: true,
      prefs: {'session.onboarded': true, 'onboarding.flow': _picks},
    );
    final router = _c.read(routerProvider);
    router.go('/settings');
    await _shot(t, '30_settings');
    final list = find.byType(Scrollable).first;
    await t.drag(list, const Offset(0, -620));
    await _shot(t, '31_settings_mid');
    await t.drag(list, const Offset(0, -900));
    await _shot(t, '32_settings_end');
    router.go('/plans');
    await _shot(t, '33_plans');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -560));
    await _shot(t, '34_plans_more');
    router.go('/me/style');
    await _shot(t, '35_your_style');
    router.go('/style/sizes');
    await _shot(t, '36_edit_sizes');
    router.go('/style/closet');
    await _shot(t, '37_edit_closet');
    router.go('/me/model');
    await _shot(t, '38_model');
    router.go('/privacy');
    await _shot(t, '39_privacy');
    router.go('/quiz');
    await _shot(t, '40_quiz');
  });

  _test('no model yet, out of try-ons', (t) async {
    await _boot(
      t,
      signedIn: true,
      prefs: {'session.onboarded': true, 'onboarding.flow': _picks},
      account: MockAccountRepository(
        tryOns: TryOnAllowance(
          used: 3,
          limit: 3,
          resetsAt: DateTime(2027, 1, 1),
        ),
      ),
      tryOns: MockTryOnRepository(model: const UserModel()),
    );
    _c.read(routerProvider).go('/plans');
    await _shot(t, '41_plans_out');
    _c.read(routerProvider).go('/me/model');
    await _shot(t, '42_model_none');
  });

  // The awkward sizes: the smallest phone, big text, a tablet, other themes.
  _test('small, large text, tablet, themes', (t) async {
    const all = [
      'welcome', 'who', 'style', 'colours', 'occasions', 'keep', //
    ];
    for (final (name, size, text, skin) in [
      ('w320', const Size(320, 568), 1.0, DripSkin.retroCyber),
      ('text2', const Size(360, 800), 2.0, DripSkin.retroCyber),
      ('tablet', const Size(820, 1180), 1.0, DripSkin.retroCyber),
      ('cream', const Size(390, 844), 1.0, DripSkin.vaultCream),
      ('lime', const Size(390, 844), 1.0, DripSkin.acidLime),
    ]) {
      for (final s in all) {
        await _boot(t, prefs: _at(s), size: size, text: text, skin: skin);
        await _shot(t, 'sizes/${name}_$s');
        await t.pumpWidget(const SizedBox());
      }
      for (final s in _after) {
        await _boot(
          t,
          signedIn: true,
          prefs: _at(s, rest: true),
          size: size,
          text: text,
          skin: skin,
        );
        await _shot(t, 'sizes/${name}_$s');
        await t.pumpWidget(const SizedBox());
      }
      await _boot(
        t,
        signedIn: true,
        prefs: {'session.onboarded': true, 'onboarding.flow': _picks},
        size: size,
        text: text,
        skin: skin,
      );
      for (final r in ['settings', 'plans', 'me/model', 'me/style']) {
        _c.read(routerProvider).go('/$r');
        await _shot(t, 'sizes/${name}_${r.replaceAll('/', '_')}');
      }
      await t.pumpWidget(const SizedBox());
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
