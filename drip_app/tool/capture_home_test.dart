// ignore_for_file: invalid_use_of_visible_for_testing_member
// Dev tool: screenshots of Home, the Scroll and try-on, in every state, with
// real fonts and catalogue-shaped sample fits (test/support/pictures).
//
//   flutter test tool/capture_home_test.dart --dart-define=OUT=C:/some/dir
//       --dart-define=PEOPLE=C:/folder/of/fit-01.webp…  (stand-ins for try-ons)
//
// Everything in the pictures is sample data. Not part of the shipped app.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drip/app.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/core/widgets/drip_picture.dart';
import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/models/meta.dart';
import 'package:drip/data/models/notice.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/models/stylist.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/outfit_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/bag/bag_controller.dart';
import 'package:drip/features/home/home_screen.dart';
import 'package:drip/features/tryon/tryon_queue.dart';
import 'package:drip/features/tryon/tryon_setup_sheet.dart';
import 'package:drip/features/wardrobe/import/photo_check.dart';
import 'package:drip/routing/app_router.dart';
import 'package:drip/routing/main_shell.dart' show TabDirection;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fakes.dart';
import '../test/test_fonts.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/shots');
const _people = String.fromEnvironment('PEOPLE');
final _key = GlobalKey();
late String _base;

Future<void> _serve() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  _base = 'http://127.0.0.1:${server.port}';
  server.listen((req) async {
    final name = req.uri.pathSegments.last;
    final dir = req.uri.pathSegments.first == 'people'
        ? _people
        : 'test/support/pictures';
    final f = File('$dir/$name');
    if (f.existsSync()) {
      req.response.add(await f.readAsBytes());
    } else {
      req.response.statusCode = 404;
    }
    await req.response.close();
  });
}

const _lime = [
  ('Hibiscus Zip Hoodie', 'outer', 'Snitch', 2199, .3, .2),
  ('Tortoise Oval Shades', 'accessory', 'Snitch', 799, .75, .12),
  ('Green Trucker Cap', 'accessory', 'Bewakoof', 499, .8, .26),
  ('Tie-Dye Denim Jacket', 'top', 'Snitch', 1899, .3, .4),
  ('Cream Pleated Trousers', 'bottom', 'The Souled Store', 1599, .35, .7),
  ('Curb Chain', 'accessory', 'Bewakoof', 349, .7, .42),
  ('Pink Canvas Tote', 'accessory', 'Snitch', 899, .75, .58),
  ('Suede Chelsea Boots', 'shoes', 'Snitch', 2999, .3, .92),
];
const _mint = [
  ('Heavyweight Black Tee', 'top', 'The Souled Store', 899, .35, .25),
  ('Cream Dad Cap', 'accessory', 'Bewakoof', 449, .75, .12),
  ('Gold Cuff', 'accessory', 'Snitch', 399, .75, .3),
  ('Lilac Tote', 'accessory', 'Snitch', 799, .75, .5),
  ('Navy Bermuda Shorts', 'bottom', 'Bewakoof', 999, .35, .62),
  ('Black Slides', 'shoes', 'Bewakoof', 699, .35, .9),
];

Outfit _fit(int i, {bool layer = true, Map<String, dynamic>? more}) {
  final n = i.isEven ? 'lime' : 'mint';
  final pieces = i.isEven ? _lime : _mint;
  return Outfit.fromJson({
    'id': 'fit_$i',
    'title': i.isEven ? 'Hibiscus and Cream' : 'Off-Duty Black Tee',
    'kind': 'collage',
    'image': '$_base/$i/fit_$n.webp',
    'imageSmall': '$_base/$i/fit_${n}_small.webp',
    if (layer) 'imageLayer': '$_base/$i/fit_${n}_layer.webp',
    'tint': i.isEven ? '#d9e382' : '#d4edd8',
    'description': i.isEven
        ? 'Cream trousers calm a loud hibiscus hoodie, and the rose pink tote '
              'picks up its petals. Wear it to a gig, or anywhere with fairy '
              'lights.'
        : 'A black tee and navy shorts, with lilac on the arm so it is not '
              'all shadow. Made for chai runs that turn into dinner.',
    'palette': i.isEven
        ? [
            {'hex': '#efe6cf', 'name': 'Cream'},
            {'hex': '#d9637f', 'name': 'Rose pink'},
            {'hex': '#3c7a45', 'name': 'Green'},
            {'hex': '#4a5f8a', 'name': 'Denim blue'},
            {'hex': '#8a5a34', 'name': 'Tan'},
          ]
        : [
            {'hex': '#17171a', 'name': 'Black'},
            {'hex': '#1f2a4d', 'name': 'Navy'},
            {'hex': '#b9a3e3', 'name': 'Lilac'},
            {'hex': '#efe6cf', 'name': 'Cream'},
          ],
    'price': {
      'amount': pieces.fold<int>(0, (s, p) => s + p.$4),
      'currency': 'INR',
    },
    'budgetBand': 'in',
    'dripRate': 91,
    'formality': 2,
    'season': ['summer'],
    'brands': ['snitch', 'bewakoof'],
    'hotspots': [
      for (final p in pieces) {'label': p.$1, 'x': p.$5, 'y': p.$6},
    ],
    'pieces': [
      for (final (j, p) in pieces.indexed)
        {
          'id': 'g$n$j',
          'name': p.$1,
          'category': p.$2,
          'brand': p.$3,
          'price': {'amount': p.$4, 'currency': 'INR'},
          'image': '$_base/x/${n}_${j + 1}.webp',
          'buyUrl': 'https://example.com/$j',
        },
    ],
    ...?more,
  });
}

Map<String, dynamic> get _creator => {
  'source': 'creator',
  'creator': {
    'username': 'sample.maker',
    'displayName': 'Sample Maker',
    'isFollowing': true,
  },
  'title': 'Library to Late Show',
  'caption': 'Wore this to a 9am lecture and a 9pm gig. Survived both.',
};

class _Feed extends MockFeedRepository {
  _Feed(this.all, {this.error, this.never = false, super.notes})
    : super(outfits: all, pageSize: 10);
  final List<Outfit> all;
  final Object? error;
  final bool never;

  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async {
    if (never) return Completer<FeedPage>().future;
    if (error != null) throw error!;
    return FeedPage(items: all);
  }

  @override
  Future<PiecePage> pieces(
    String slot, {
    String? cursor,
    String? brand,
    String? gender,
  }) async {
    if (never) return Completer<PiecePage>().future;
    return PiecePage(
      items: [
        for (var r = 0; r < 2; r++)
          for (final (n, list) in [('lime', _lime), ('mint', _mint)])
            for (final (j, p) in list.indexed)
              if (p.$2 == slot)
                StudioPiece(
                  id: 'g$n$j$r',
                  name: p.$1,
                  category: StudioSlots.label(slot),
                  image: '$_base/x/${n}_${j + 1}.webp',
                  price: p.$4,
                  brand: p.$3,
                  buyUrl: 'https://example.com/$j',
                ),
      ],
    );
  }
}

class _Outfits extends MockOutfitRepository {
  @override
  Future<Outfit?> byId(String id) async =>
      _fit(int.tryParse(id.split('_').last) ?? 0);
}

class _Account extends MockAccountRepository {
  @override
  Future<AppMeta> meta() async {
    final m = await super.meta();
    return AppMeta(
      occasions: m.occasions,
      vibes: m.vibes,
      moods: m.moods,
      discoverCategories: m.discoverCategories,
      slots: m.slots,
      colourFamilies: m.colourFamilies,
      seasons: m.seasons,
      scenes: m.scenes,
      currency: m.currency,
      genCreditsPerUser: m.genCreditsPerUser,
      plans: m.plans,
      shoppingApps: m.shoppingApps,
      brands: [
        for (final (id, label, n) in [
          ('snitch', 'Snitch', 24),
          ('bewakoof', 'Bewakoof', 18),
          ('souled', 'The Souled Store', 16),
          ('hm', 'H&M', 12),
          ('zudio', 'Zudio', 9),
          ('bonkers', 'Bonkers Corner', 7),
        ])
          BrandOption(id: id, label: label, fitCount: n),
      ],
    );
  }
}

TryOnJob _job(int i, TryOnStatus s) => TryOnJob(
  id: 'gen_$i',
  status: s,
  fitId: 'fit_$i',
  title: i.isEven ? 'Hibiscus and Cream' : 'Off-Duty Black Tee',
  outfitImage: '$_base/$i/fit_${i.isEven ? 'lime' : 'mint'}_small.webp',
  outputUrl: s == TryOnStatus.done
      ? '$_base/people/fit-${'${i % 12 + 1}'.padLeft(2, '0')}.webp'
      : null,
  createdAt: DateTime(2026, 12, 28, 18 - i),
);

/// Jobs stay as they are.
class _TryOns extends MockTryOnRepository {
  _TryOns({super.consented, super.photos, super.limit, super.model});
  @override
  Future<TryOnJob> job(String id) async => jobs.firstWhere((j) => j.id == id);
}

final _notes = [
  for (final j in [
    {
      'id': '1',
      'type': 'liked',
      'createdAt': '2026-12-28T17:30:00Z',
      'read': false,
      'actor': {'username': 'sample.one', 'displayName': 'Sample One'},
      'fit': {'id': 'fit_1'},
    },
    {
      'id': '2',
      'type': 'followed',
      'createdAt': '2026-12-28T12:30:00Z',
      'read': true,
      'actor': {'username': 'sample.two', 'displayName': 'Sample Two'},
    },
  ])
    Notice.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>)!,
];

Future<void> _settle(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 35)),
    );
    await t.pump(const Duration(milliseconds: 90));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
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

const _phone = Size(390, 844);

class _App {
  _App(this.t, this.c);
  final WidgetTester t;
  final ProviderContainer c;

  static Future<_App> boot(
    WidgetTester t, {
    Size size = _phone,
    DripSkin skin = DripSkin.retroCyber,
    double text = 1,
    bool still = false,
    FeedRepository? feed,
    TryOnRepository? tryOns,
    AccountRepository? account,
    String at = '/home',
    List<Override> more = const [],
  }) async {
    HttpOverrides.global = null;
    // A connection opened by the last test died with its clock.
    DripPicture.forgetClient();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    SharedPreferences.setMockInitialValues({
      'session.onboarded': true,
      'settings.skin': skin.id,
    });
    final sp = await SharedPreferences.getInstance();
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 24 * 2);
    t.view.viewPadding = const FakeViewPadding(top: 47 * 2, bottom: 24 * 2);
    t.platformDispatcher.textScaleFactorTestValue = text;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: still);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    homeClock = () => DateTime(2026, 12, 28, 19);
    await t.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: ProviderScope(
          overrides: [
            ...testOverrides(
              sp,
              signedIn: true,
              feed:
                  feed ??
                  _Feed([
                    for (var i = 0; i < 6; i++)
                      _fit(i, more: i == 3 ? _creator : null),
                  ], notes: _notes),
              tryOns: tryOns ?? _TryOns(limit: 30),
              account: account ?? _Account(),
              outfits: _Outfits(),
            ),
            ...more,
          ],
          retry: (_, _) => null,
          child: const DripApp(),
        ),
      ),
    );
    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    TabDirection.value = 0;
    c.read(routerProvider).go(at);
    final app = _App(t, c);
    await _settle(t);
    return app;
  }

  Future<void> go(String path, {bool push = false}) async {
    final r = c.read(routerProvider);
    push ? unawaited(r.push(path)) : r.go(path);
    await _settle(t);
  }

  Future<void> scroll(double by) async {
    await t.drag(
      find.byType(CustomScrollView).first,
      Offset(0, -by),
      warnIfMissed: false,
    );
    await _settle(t, 10);
  }

  Future<void> tap(Finder f, [int n = 12]) async {
    await t.tap(f, warnIfMissed: false);
    await _settle(t, n);
  }

  Future<void> shot(String name) => _shot(t, name);

  /// Lets timers finish so the test can end.
  Future<void> end() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    await t.pump(const Duration(seconds: 20));
  }
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    final icons = File(
      '${File(Platform.resolvedExecutable).parent.parent.parent.parent.path}'
      '/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    final fallback = File(
      'C:/Users/Vighnesh/flutter/flutter/bin/cache/artifacts/material_fonts/'
      'MaterialIcons-Regular.otf',
    );
    final f = icons.existsSync() ? icons : fallback;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())));
    await loader.load();
    PictureStore.folder = Future.value(null);
    HttpOverrides.global = null;
    await _serve();
  });

  void shots(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, body);

  for (final skin in [
    DripSkin.retroCyber,
    DripSkin.vaultCream,
    DripSkin.acidLime,
  ]) {
    shots('home ${skin.id}', (t) async {
      final a = await _App.boot(t, skin: skin);
      await a.shot('home_${skin.id}_1');
      await a.scroll(700);
      await a.shot('home_${skin.id}_2');
      await a.scroll(700);
      await a.shot('home_${skin.id}_3');
      await a.scroll(640);
      await a.shot('home_${skin.id}_4');
      await a.scroll(700);
      await a.shot('home_${skin.id}_5');
      await a.scroll(700);
      await a.shot('home_${skin.id}_6');
      await a.scroll(900);
      await a.shot('home_${skin.id}_7');
      await a.end();
    });
  }

  shots('home states', (t) async {
    var a = await _App.boot(t, feed: _Feed(const [], never: true));
    await a.shot('home_state_loading');
    await a.end();
    a = await _App.boot(
      t,
      feed: _Feed(const [], error: const ApiException(0, 'offline')),
    );
    await a.shot('home_state_offline');
    await a.end();
    a = await _App.boot(t, feed: _Feed(const []));
    await a.shot('home_state_empty');
    await a.end();
    a = await _App.boot(
      t,
      feed: _Feed([for (var i = 0; i < 3; i++) _fit(i, layer: false)]),
    );
    await a.shot('home_state_old_collage');
    await a.end();
  });

  shots('home sizes', (t) async {
    var a = await _App.boot(t, size: const Size(320, 640));
    await a.shot('home_320_1');
    await a.scroll(560);
    await a.shot('home_320_2');
    await a.scroll(900);
    await a.shot('home_320_3');
    await a.scroll(1100);
    await a.shot('home_320_4');
    await a.end();
    a = await _App.boot(t, text: 1.8);
    await a.shot('home_bigtext_1');
    await a.scroll(700);
    await a.shot('home_bigtext_2');
    await a.scroll(800);
    await a.shot('home_bigtext_3');
    await a.scroll(1500);
    await a.shot('home_bigtext_4');
    await a.end();
    a = await _App.boot(t, size: const Size(834, 1112));
    await a.shot('home_tablet_1');
    await a.scroll(800);
    await a.shot('home_tablet_2');
    await a.scroll(1500);
    await a.shot('home_tablet_3');
    await a.end();
  });

  shots('bell', (t) async {
    final tryOns = _TryOns(limit: 30);
    var a = await _App.boot(t, tryOns: tryOns);
    await a.tap(find.bySemanticsLabel(RegExp('Notifications and tools')));
    await a.shot('bell_open');
    await a.end();
    a = await _App.boot(
      t,
      skin: DripSkin.vaultCream,
      feed: _Feed([_fit(0)]),
      size: const Size(320, 640),
    );
    await a.tap(find.bySemanticsLabel(RegExp('Notifications and tools')));
    await a.shot('bell_quiet_320_vault');
    await a.end();
  });

  for (final skin in [
    DripSkin.retroCyber,
    DripSkin.vaultCream,
    DripSkin.acidLime,
  ]) {
    shots('scroll ${skin.id}', (t) async {
      final a = await _App.boot(t, skin: skin, at: '/scroll');
      await a.shot('scroll_${skin.id}_1');
      await a.tap(find.bySemanticsLabel(RegExp('Show more')).first);
      await a.shot('scroll_${skin.id}_open');
      await a.go('/scroll?id=fit_1&brand=snitch');
      await a.shot('scroll_${skin.id}_brand');
      await a.end();
    });
  }

  shots('scroll states', (t) async {
    var a = await _App.boot(
      t,
      at: '/scroll',
      feed: _Feed(const [], never: true),
    );
    await a.shot('scroll_state_loading');
    await a.end();
    a = await _App.boot(
      t,
      at: '/scroll?occasion=wedding&brand=hm',
      feed: _Feed(const []),
    );
    await a.shot('scroll_state_nothing');
    await a.end();
    a = await _App.boot(
      t,
      at: '/scroll?id=fit_1',
      feed: _Feed([_fit(0, layer: false), _fit(1, layer: false)]),
    );
    await a.shot('scroll_state_old_collage');
    await a.tap(find.bySemanticsLabel(RegExp('Change the brand')));
    await a.shot('scroll_brand_picker');
    await a.end();
    a = await _App.boot(t, at: '/scroll?id=fit_3');
    await a.shot('scroll_creator');
    await a.end();
    a = await _App.boot(t, at: '/scroll', size: const Size(320, 640));
    await a.shot('scroll_320');
    await a.end();
    a = await _App.boot(t, at: '/scroll', text: 1.8);
    await a.shot('scroll_bigtext');
    await a.end();
    a = await _App.boot(t, at: '/scroll', size: const Size(834, 1112));
    await a.shot('scroll_tablet');
    await a.end();
  });

  shots('scroll try-on', (t) async {
    final tryOns = _TryOns(limit: 30)
      ..jobs.addAll([_job(0, TryOnStatus.running), _job(4, TryOnStatus.queued)])
      ..used = 9;
    final a = await _App.boot(t, at: '/scroll', tryOns: tryOns);
    await a.shot('tryon_1_waiting');
    tryOns.jobs[0] = _job(0, TryOnStatus.done);
    await t.pump(const Duration(seconds: 3));
    await _settle(t, 16);
    await a.shot('tryon_2_ready_flipped');
    await a.end();
  });

  shots('share and shop', (t) async {
    var a = await _App.boot(t, at: '/scroll');
    await a.tap(find.bySemanticsLabel('Share').first);
    await a.shot('share_link');
    await a.tap(find.text('Story card'));
    await a.shot('share_story');
    await a.end();
    a = await _App.boot(t, at: '/scroll');
    await a.tap(find.bySemanticsLabel(RegExp('^Shop Hib')).first);
    await a.shot('shop_sheet');
    await t.ensureVisible(find.text('Add all to your shop list'));
    await _settle(t, 4);
    await a.tap(find.text('Add all to your shop list'));
    await _settle(t, 30);
    await t.tapAt(const Offset(180, 30)); // Closes the sheet.
    await _settle(t);
    await a.go('/home');
    await a.tap(find.bySemanticsLabel(RegExp('Notifications and tools')));
    await a.tap(find.text('Shop list'));
    await a.shot('shop_list');
    expect(a.c.read(bagProvider), isNotEmpty);
    await a.end();
  });

  shots('breakdown taylor search', (t) async {
    final a = await _App.boot(t);
    await a.go('/outfit/fit_0');
    await a.shot('breakdown_1');
    await t.drag(find.byType(ListView).first, const Offset(0, -560));
    await _settle(t);
    await a.shot('breakdown_2');
    await a.go('/stylist');
    await a.shot('taylor');
    await a.tap(find.text('Style me'), 24);
    await a.shot('taylor_pick');
    await a.go('/search');
    await a.shot('search');
    await a.end();
  });

  shots('setup', (t) async {
    final photo = File(
      _people.isEmpty
          ? 'test/support/pictures/fit_mint_small.webp'
          : '$_people/fit-05.webp',
    ).readAsBytesSync();
    final tryOns = _TryOns(
      consented: false,
      photos: 0,
      model: const UserModel(),
    );
    final a = await _App.boot(
      t,
      at: '/scroll',
      tryOns: tryOns,
      more: [
        tryOnPhotoPickerProvider.overrideWithValue(
          (_) async => (path: 'me.webp', bytes: photo, type: 'image/webp'),
        ),
        tryOnPhotoCheckProvider.overrideWithValue((_) async => PhotoVerdict.ok),
      ],
    );
    await a.tap(find.bySemanticsLabel('Try this fit on').first, 18);
    await a.shot('setup_1_first');
    expect(find.byType(TryOnSetupSheet), findsOneWidget);
    await a.tap(find.text('Choose a photo'), 18);
    await a.shot('setup_2_photo');
    await a.tap(find.text("I'm 18 or over"));
    await a.tap(find.text('This is a photo of me'));
    await a.shot('setup_3_agreed');
    await a.tap(find.text('Make my model'), 20);
    await a.shot('setup_4_queued');
    await a.end();
  });

  shots('refusals', (t) async {
    for (final (code, status) in [
      ('quota', 429),
      ('queue_full', 429),
      ('plan_required', 403),
      ('model_failed', 409),
      ('gen_unavailable', 503),
    ]) {
      final tryOns = _TryOns(limit: 3)
        ..used = 3
        ..nextError = ApiException(status, 'no', code: code);
      final a = await _App.boot(
        t,
        at: '/scroll',
        tryOns: tryOns,
        more: [
          metaProvider.overrideWith(
            (ref) async =>
                _withPlans(await ref.watch(accountRepositoryProvider).meta()),
          ),
        ],
      );
      a.c.read(metaProvider);
      await _settle(t, 4);
      await a.tap(find.bySemanticsLabel('Try this fit on').first, 18);
      await a.shot('refusal_$code');
      await a.end();
    }
  });

  shots('gallery', (t) async {
    var a = await _App.boot(t, at: '/tryons');
    await a.shot('gallery_empty');
    await a.end();
    final tryOns = _TryOns(limit: 30)
      ..jobs.addAll([
        _job(8, TryOnStatus.running),
        _job(5, TryOnStatus.done),
        _job(4, TryOnStatus.done),
        _job(3, TryOnStatus.failed),
        _job(2, TryOnStatus.done),
        _job(1, TryOnStatus.done),
      ])
      ..used = 12;
    a = await _App.boot(t, at: '/tryons', tryOns: tryOns);
    await a.shot('gallery');
    await a.go('/tryons/gen_5', push: true);
    await a.shot('gallery_view');
    expect(a.c.read(tryOnQueueProvider).value?.ready, isNotEmpty);
    await a.end();
    a = await _App.boot(
      t,
      at: '/tryons',
      tryOns: tryOns,
      size: const Size(320, 640),
      skin: DripSkin.vaultCream,
      text: 1.4,
    );
    await a.shot('gallery_320_vault');
    await a.end();
  });
}

/// The plans as the server lists them (`Backend_app/src/domain/plans.ts`).
AppMeta _withPlans(AppMeta m) => AppMeta(
  occasions: m.occasions,
  vibes: m.vibes,
  moods: m.moods,
  discoverCategories: m.discoverCategories,
  slots: m.slots,
  colourFamilies: m.colourFamilies,
  seasons: m.seasons,
  scenes: m.scenes,
  currency: m.currency,
  genCreditsPerUser: m.genCreditsPerUser,
  brands: m.brands,
  plans: const [
    DripPlan.free,
    DripPlan(
      id: 'pro',
      name: 'Fitted',
      tagline: 'See it on you before you buy it.',
      tryOnsPerMonth: 40,
    ),
  ],
);
