// Dev tool: screenshots of the Studio, photo studio, profile, wishlist,
// wardrobe, calendar and activity, in every state.
//
//   flutter test tool/capture_spaces_test.dart --dart-define=OUT=C:/dir
//     --dart-define=FX=C:/fixtures   (index.json: real cut-outs and collages)
//     --dart-define=ONLY=profile     (one group)
//
// Without FX it uses the sample pictures bundled for tests.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drip/app.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/mock/mock_content.dart';
import 'package:drip/data/mock/mock_users.dart';
import 'package:drip/data/models/account.dart';
import 'package:drip/data/models/meta.dart';
import 'package:drip/data/models/notification.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/models/studio.dart';
import 'package:drip/data/models/stylist.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/models/user.dart';
import 'package:drip/data/models/wardrobe.dart';
import 'package:drip/data/models/worn.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/activity_repository.dart';
import 'package:drip/data/repositories/outfit_repository.dart';
import 'package:drip/data/repositories/social_repository.dart';
import 'package:drip/data/repositories/studio_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/data/repositories/wardrobe_repository.dart';
import 'package:drip/data/repositories/wishlist_repository.dart';
import 'package:drip/features/settings/settings_controller.dart';
import 'package:drip/features/studio/reference_picture.dart';
import 'package:drip/features/studio/studio_controller.dart';
import 'package:drip/features/wardrobe/calendar_controller.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fakes.dart';
import '../test/test_fonts.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/shots');
const _fx = String.fromEnvironment('FX');
const _only = String.fromEnvironment('ONLY');
final _key = GlobalKey();
final _today = DateTime(2026, 12, 28);

const _people = [
  'assets/images/outfit_cyber_flare_hero.jpg',
  'assets/images/ootd_moto_night_flare.jpg',
  'assets/images/sofia_fit_1.jpg',
  'assets/images/profile_fit_1.jpg',
];

String _slot(String c) => switch (c) {
  'accessory' => 'accessory',
  _ => c,
};

List<StudioPiece> _loadPieces() {
  if (_fx.isEmpty) return MockContent.studioPieces;
  final json = jsonDecode(File('$_fx/index.json').readAsStringSync()) as Map;
  return [
    for (final p in json['pieces'] as List)
      StudioPiece(
        id: p['id'] as String,
        name: p['title'] as String,
        category: StudioSlots.label(_slot(p['category'] as String)),
        image: p['image'] as String,
        price: (p['price'] as num?)?.toInt() ?? 0,
        brand: p['brand'] as String,
        buyUrl: 'https://example.com',
        hex: FitColour.parseHex(p['hex']),
      ),
  ];
}

final _pieces = _loadPieces();
StudioPiece _p(String category, int i) {
  final list = _pieces.where((p) => p.category == category).toList();
  return list[i % list.length];
}

List<Outfit> _loadFits() {
  if (_fx.isEmpty) return MockContent.outfits;
  final json = jsonDecode(File('$_fx/index.json').readAsStringSync()) as Map;
  final names = [
    'Mustard knit, easy trousers',
    'Orange carpenter',
    'Sage shirt dress',
    'Navy on navy',
    'Peach evening',
    'Slip dress and red kicks',
  ];
  return [
    for (final (i, c) in (json['collages'] as List).indexed)
      Outfit(
        id: 'f$i',
        title: names[i % names.length],
        image: c['image'] as String,
        price: 5600 + i * 310,
        rate: 80,
        creatorHandle: 'sofiamae',
        kind: 'collage',
        tint: FitColour.parseHex(c['tint']),
        pieces: [
          for (final (s, k) in [
            ('TOP', 'TOPS'),
            ('BOTTOM', 'BOTTOMS'),
            ('SHOES', 'FOOTWEAR'),
          ])
            OutfitPiece(
              slot: s,
              name: _p(k, i).name,
              brand: _p(k, i).brand ?? '',
              price: _p(k, i).price,
              image: _p(k, i).image,
              id: _p(k, i).id,
              hex: _p(k, i).hex,
            ),
        ],
      ),
  ];
}

final _fits = _loadFits();

UserFit _mine(int i, {bool live = false}) => UserFit(
  id: 'm$i',
  name: ['Sunday cargo', 'Office, barely', 'Goa airport', 'Fit #4'][i % 4],
  pieces: {
    'TOPS': _p('TOPS', i + 1),
    'BOTTOMS': _p('BOTTOMS', i),
    'FOOTWEAR': _p('FOOTWEAR', i + 2),
    if (i.isEven) 'ACCESSORIES': _p('ACCESSORIES', i),
    if (i == 1) 'OUTERWEAR': _p('OUTERWEAR', 0),
  },
  dripRate: 82,
  published: live,
);

class _Outfits extends MockOutfitRepository {
  _Outfits(this.lib, {this.fail = false});
  final StudioLibrary lib;
  final bool fail;
  @override
  Future<StudioLibrary> library() async =>
      fail ? throw const ApiException(500, 'x') : lib;
  @override
  Future<Outfit?> byId(String id) async =>
      _fits.where((f) => f.id == id).firstOrNull;
}

class _Studio extends MockStudioRepository {
  @override
  Future<List<StudioPiece>> pieces(
    String category, {
    bool fromWardrobe = false,
    String? subcategory,
    String? gender,
  }) async => _pieces.where((p) => p.category == category).toList();
}

class _Me extends MockAccountRepository {
  _Me(this.me_);
  final Account me_;
  @override
  Future<Account> me() async => me_;
  @override
  Future<AppMeta> meta() async => AppMeta(
    occasions: const [
      MetaOption('clubs', 'Clubs'),
      MetaOption('date-night', 'Date night'),
      MetaOption('university', 'University'),
      MetaOption('wedding', 'Wedding'),
      MetaOption('concert', 'Concert'),
      MetaOption('late-night-dinner', 'Late night dinner'),
    ],
    vibes: const [],
    moods: const [],
    discoverCategories: const [],
    slots: const ['top'],
    colourFamilies: const [],
    seasons: const [],
    scenes: const [
      MetaOption('neon-street', 'Neon street', blurb: 'Wet road, late signs'),
      MetaOption('golden-hour', 'Golden hour', blurb: 'The last good light'),
      MetaOption('cafe', 'Cafe', blurb: 'Corner table, slow afternoon'),
      MetaOption('studio', 'Studio', blurb: 'Seamless paper, one good light'),
      MetaOption('monsoon', 'Monsoon', blurb: 'Grey sky, green everything'),
    ],
    plans: const [
      DripPlan.free,
      DripPlan(id: 'pro', name: 'Main Look', tryOnsPerMonth: 40),
    ],
    currency: 'INR',
    genCreditsPerUser: 3,
  );
}

class _TryOns extends MockTryOnRepository {
  _TryOns(this.list_, {super.model});
  final List<TryOnJob> list_;
  @override
  Future<TryOnPage> list({String? cursor, int limit = 30}) async => (
    items: list_,
    nextCursor: null,
    allowance: const TryOnAllowance(used: 11, limit: 40),
  );
  @override
  Future<TryOnJob> job(String id) async => list_.firstWhere((j) => j.id == id);
}

class _Wardrobe extends MockWardrobeRepository {
  _Wardrobe(this.items_, List<WearEntry> log) {
    wornLog.addAll(log);
  }
  final List<WardrobeItem> items_;
  @override
  Future<List<WardrobeItem>> items() async => items_;
}

class _Social extends MockSocialRepository {
  _Social({super.waiting});
  @override
  Future<FitPage> fits(String handle, {String? cursor}) async =>
      FitPage(fits: handle == 'sofiamae' ? _fits : const []);
}

WardrobeItem _item(StudioPiece p, int i) => WardrobeItem(
  id: 'w${p.id}',
  name: p.name,
  category: switch (p.category) {
    'TOPS' => 'Tops',
    'BOTTOMS' => 'Bottoms',
    'FOOTWEAR' => 'Shoes',
    'OUTERWEAR' => 'Outerwear',
    'DRESSES' => 'Dresses',
    _ => 'Accessories',
  },
  image: p.image,
  status: '',
  slot: StudioSlots.slot(p.category),
  origin: 'import',
  wearCount: i % 5 + 1,
  lastWornAt: i == 3
      ? DateTime(2026, 2, 4)
      : _today.subtract(Duration(days: 3 + i)),
  wornOn: [
    _today.subtract(Duration(days: 3 + i % 4)),
    _today.subtract(Duration(days: 20 + i % 3)),
  ],
);

Account _account(String plan) => Account(
  id: 'me',
  planId: plan,
  genCreditsRemaining: 3,
  username: 'vigsa',
  displayName: 'Vigsa',
  bio: 'Thrift first, then the good shoes.',
  onboardingPrefs: const {'colourSeason': 'autumn-warm'},
  score: 214,
  rank: 38,
  followers: 312,
  following: 97,
  fitsCount: 2,
  wishlistCount: 3,
  aesthetics: const [
    StyleShare('streetwear', 'Streetwear', 0.58),
    StyleShare('vintage', 'Vintage', 0.27),
  ],
  palette: const [
    Color(0xFF53412F),
    Color(0xFFB3823E),
    Color(0xFF243048),
    Color(0xFFE8DFCB),
    Color(0xFF8C3B2A),
  ],
);

List<TryOnJob> get _jobs => [
  const TryOnJob(
    id: 'j0',
    status: TryOnStatus.running,
    kind: 'photo',
    sceneId: 'cafe',
    title: 'Navy on navy',
  ),
  for (final (i, p) in _people.indexed)
    TryOnJob(
      id: 'j${i + 1}',
      status: TryOnStatus.done,
      kind: i.isEven ? 'tryon' : 'photo',
      sceneId: i.isEven ? null : 'neon-street',
      title: _fits[i].title,
      outputUrl: p,
    ),
  const TryOnJob(
    id: 'j9',
    status: TryOnStatus.failed,
    kind: 'photo',
    sceneId: 'golden-hour',
    title: 'Peach evening',
  ),
];

List<WishlistItem> get _wishes => [
  WishlistItem(
    id: 'w1',
    title: _p('FOOTWEAR', 2).name,
    brand: _p('FOOTWEAR', 2).brand,
    image: _p('FOOTWEAR', 2).image,
    price: 6999,
    size: 'UK 9',
    buyUrl: 'https://example.com/a',
  ),
  WishlistItem(
    id: 'w2',
    title: _p('OUTERWEAR', 0).name,
    brand: _p('OUTERWEAR', 0).brand,
    image: _p('OUTERWEAR', 0).image,
    price: 3499,
    size: 'M',
    note: 'The olive one, not the black. Birthday is in March, just saying.',
    buyUrl: 'https://example.com/b',
  ),
  const WishlistItem(
    id: 'w3',
    title: 'Silver hoops from the Bandra stall',
    note: 'Small ones',
  ),
];

List<ActivityItem> get _activity => [
  ActivityItem(
    id: 'a1',
    type: ActivityType.followRequest,
    actor: MockUsers.zayid,
    requestPending: true,
    createdAt: DateTime.now().subtract(const Duration(minutes: 12)),
  ),
  ActivityItem(
    id: 'a2',
    type: ActivityType.liked,
    actor: MockUsers.luna,
    fitId: 'f1',
    fitImage: _fits[1].image,
    createdAt: DateTime.now().subtract(const Duration(hours: 3)),
  ),
  ActivityItem(
    id: 'a3',
    type: ActivityType.newFit,
    actor: MockUsers.sofia,
    fitId: 'f2',
    fitImage: _fits[2].image,
    isRead: true,
    createdAt: DateTime.now().subtract(const Duration(days: 1)),
  ),
  ActivityItem(
    id: 'a4',
    type: ActivityType.followed,
    actor: MockUsers.kenji,
    isRead: true,
    createdAt: DateTime.now().subtract(const Duration(days: 4)),
  ),
];

DateTime _d(int day) => DateTime(2026, 12, day);
List<WearEntry> get _log => [
  for (final (i, day) in const [2, 3, 5, 8, 9, 12, 15, 18, 19, 23].indexed)
    WearEntry(id: 'e$day', day: _d(day), fitId: 'f$i', image: _fits[i].image),
  WearEntry(id: 'e25', day: _d(25), genId: 'j1'),
  WearEntry(id: 'e26', day: _d(26), userFitId: 'm0'),
  WearEntry(id: 'e27', day: _d(27), userFitId: 'm1', planned: true),
  WearEntry(id: 'e30', day: _d(30), fitId: 'f2', planned: true),
  WearEntry(id: 'e31', day: _d(31), fitId: 'f5', planned: true),
];

Future<void> _settle(WidgetTester t, [int ms = 1300]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$_out/$name.png');
    await f.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

enum _State { full, empty, broken }

Future<ProviderContainer> _open(
  WidgetTester t, {
  _State state = _State.full,
  Size size = const Size(390, 844),
  double text = 1,
  DripSkin? skin,
  String plan = 'pro',
}) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'session.onboarded': true,
    if (skin != null) 'settings.skin': skin.id,
  });
  final sp = await SharedPreferences.getInstance();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final full = state == _State.full;
  await t.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...testOverrides(
            sp,
            signedIn: true,
            account: _Me(
              full
                  ? _account(plan)
                  : const Account(id: 'me', genCreditsRemaining: 3),
            ),
            outfits: _Outfits(
              full
                  ? StudioLibrary(
                      saved: _fits.take(8).toList(),
                      mine: [
                        _mine(0, live: true),
                        _mine(1, live: true),
                        _mine(2),
                        _mine(3),
                      ],
                    )
                  : const StudioLibrary(),
              fail: state == _State.broken,
            ),
            studio: _Studio(),
            tryOns: _TryOns(
              full ? _jobs : const [],
              model: full
                  ? const UserModel(
                      status: 'ready',
                      imageUrl: 'assets/images/builder_model.jpg',
                      views: [
                        'assets/images/builder_model.jpg',
                        'assets/images/sofia_fit_2.jpg',
                        'assets/images/profile_fit_2.jpg',
                      ],
                    )
                  : const UserModel(),
            ),
            wardrobe: _Wardrobe(
              full
                  ? [
                      for (final (i, p) in [
                        for (var i = 0; i < 4; i++) ...[
                          _p('TOPS', i),
                          _p('BOTTOMS', i),
                          _p('FOOTWEAR', i),
                          _p('ACCESSORIES', i),
                        ],
                      ].indexed)
                        _item(p, i),
                    ]
                  : const [],
              full ? _log : const [],
            ),
            wishlist: MockWishlistRepository(full ? _wishes : const []),
            social: _Social(waiting: full ? [MockUsers.zayid] : const []),
            activity: MockActivityRepository(full ? _activity : const []),
          ),
          todayProvider.overrideWithValue(_today),
        ],
        retry: (_, _) => null,
        child: const DripApp(),
      ),
    ),
  );
  final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  await _settle(t, 3200);
  return c;
}

Future<void> _go(
  WidgetTester t,
  ProviderContainer c,
  String path,
  String name,
) async {
  c.read(routerProvider).go(path);
  await _settle(t);
  await _shot(t, name);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.first, warnIfMissed: false);
  await _settle(t, 900);
}

Future<void> _scroll(WidgetTester t, double by) async {
  await t.drag(
    find.byType(CustomScrollView).first,
    Offset(0, -by),
    warnIfMissed: false,
  );
  await _settle(t, 900);
}

void _group(String name, Future<void> Function(WidgetTester) body) =>
    testWidgets(
      name,
      body,
      skip: _only.isNotEmpty && !_only.split(',').contains(name),
    );

void main() {
  setUpAll(() async {
    await loadAppFonts();
    // The icon font ships with Flutter, so tests don't have it either.
    final root = File(Platform.resolvedExecutable).parent.parent.parent.parent;
    final icons = [
      File('${root.path}/material_fonts/MaterialIcons-Regular.otf'),
      File(
        '${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    ].where((f) => f.existsSync()).firstOrNull;
    if (icons != null) {
      final bytes = icons.readAsBytesSync();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
  });

  _group('studio', (t) async {
    final c = await _open(t);
    await _go(t, c, '/studio', 'studio_01_home');
    await _go(t, c, '/studio/builder', 'studio_02_blank');
    c.read(studioProvider.notifier).load(_mine(1));
    await _settle(t);
    await _shot(t, 'studio_03_canvas');
    c
        .read(referenceProvider.notifier)
        .pin('assets/images/ootd_moto_night_flare.jpg');
    c.read(studioProvider.notifier)
      ..setCategory('ACCESSORIES')
      ..select(_p('ACCESSORIES', 1));
    await _settle(t);
    await _shot(t, 'studio_04_reference');
    await _tap(t, find.byIcon(Icons.keyboard_arrow_up_rounded));
    await _shot(t, 'studio_05_colour');
    c.read(routerProvider).go('/studio');
    await _settle(t);
    await _shot(t, 'studio_06_draft');
    c.read(routerProvider).go('/studio/builder');
    await _settle(t);
    await _tap(t, find.text('Catalogue'));
    await _shot(t, 'studio_07_picker');
    await _tap(t, find.text('Saved').last);
    await _tap(t, find.text('Whole fits'));
    await _shot(t, 'studio_08_whole_fits');
    await _tap(t, find.byIcon(Icons.close_rounded).last);
    await _tap(t, find.byIcon(Icons.more_horiz_rounded));
    await _shot(t, 'studio_09_more');
    await _tap(t, find.text('Put it on your profile'));
    await _settle(t);
    await _shot(t, 'studio_10_publish');
  });

  _group('photo', (t) async {
    final c = await _open(t);
    await _go(t, c, '/photoshoot', 'photo_01_studio');
    await _tap(t, find.text('Change fit'));
    await _shot(t, 'photo_02_looks');
    await t.tapAt(const Offset(200, 30));
    await _settle(t);
    await _scroll(t, 620);
    await _shot(t, 'photo_03_pictures');
    await _go(t, c, '/photoshoot/edit/j2', 'photo_04_edit');
    await _tap(t, find.textContaining('Story'));
    await _tap(t, find.text('Grain'));
    await t.drag(find.byType(Slider), const Offset(120, 0));
    await _settle(t, 500);
    await _shot(t, 'photo_05_story_grain');
  });

  _group('free', (t) async {
    final c = await _open(t, plan: 'free');
    await _go(t, c, '/photoshoot', 'photo_06_free');
  });

  _group('profile', (t) async {
    final c = await _open(t);
    await _go(t, c, '/me', 'profile_01_me');
    await _scroll(t, 560);
    await _shot(t, 'profile_02_fits');
    await _tap(t, find.text('Wishlist'));
    await _shot(t, 'profile_03_wishlist');
    await _go(t, c, '/u/sofiamae', 'profile_04_other');
    await _scroll(t, 560);
    await _shot(t, 'profile_05_other_fits');
    await _go(t, c, '/u/ghost_tech', 'profile_06_private');
    await _go(t, c, '/u/sofiamae/wishlist', 'profile_07_other_wishlist');
    await _go(t, c, '/followers', 'profile_08_followers');
    await _go(t, c, '/activity', 'profile_09_activity');
    await _go(t, c, '/wishlist', 'profile_10_wishlist_page');
    await _tap(t, find.byIcon(Icons.add_rounded));
    await _shot(t, 'profile_11_wish_add');
    await t.tapAt(const Offset(200, 20));
    await _settle(t);
    await _go(t, c, '/me/colour-theory', 'profile_12_colour');
    await _go(t, c, '/wardrobe/import', 'wardrobe_08_import');
    await _go(t, c, '/wardrobe/item/w${_p('TOPS', 1).id}', 'wardrobe_09_piece');
    await _go(t, c, '/wardrobe/capture', 'wardrobe_10_capture');
  });

  _group('wardrobe', (t) async {
    final c = await _open(t);
    await _go(t, c, '/wardrobe', 'wardrobe_01_fits');
    await _tap(t, find.text('Clothes'));
    await _shot(t, 'wardrobe_02_clothes');
    await _tap(t, find.text('You').first);
    await _shot(t, 'wardrobe_03_you');
    await _go(t, c, '/wardrobe/calendar', 'wardrobe_04_calendar');
    await _tap(t, find.text('26'));
    await _shot(t, 'wardrobe_05_day');
    await t.tapAt(const Offset(200, 20));
    await _settle(t);
    await _go(t, c, '/wardrobe/calendar/2026-12-29', 'wardrobe_06_plan');
    await t.ensureVisible(find.text('Pieces'));
    await _settle(t, 300);
    await _tap(t, find.text('Pieces'));
    await _shot(t, 'wardrobe_07_pieces');
  });

  _group('empty', (t) async {
    final c = await _open(t, state: _State.empty);
    for (final (path, name) in const [
      ('/studio', 'studio'),
      ('/photoshoot', 'photo'),
      ('/me', 'me'),
      ('/wardrobe', 'wardrobe'),
      ('/wardrobe?show=clothes', 'clothes'),
      ('/wardrobe?show=you', 'you'),
      ('/wardrobe/calendar', 'calendar'),
      ('/wardrobe/calendar/2026-12-28', 'log'),
      ('/wishlist', 'wishlist'),
      ('/activity', 'activity'),
      ('/followers', 'followers'),
      ('/u/nobody', 'nobody'),
    ]) {
      await _go(t, c, path, 'empty_$name');
    }
  });

  _group('broken', (t) async {
    final c = await _open(t, state: _State.broken);
    await _go(t, c, '/studio', 'broken_studio');
    await _go(t, c, '/wardrobe', 'broken_wardrobe');
    await _go(t, c, '/me', 'broken_me');
  });

  Future<void> tour(WidgetTester t, ProviderContainer c, String tag) async {
    c.read(studioProvider.notifier).load(_mine(1));
    for (final (path, name) in const [
      ('/studio', 'studio'),
      ('/studio/builder', 'builder'),
      ('/photoshoot', 'photo'),
      ('/photoshoot/edit/j2', 'edit'),
      ('/me', 'me'),
      ('/u/sofiamae', 'other'),
      ('/wishlist', 'wishlist'),
      ('/wardrobe', 'wardrobe'),
      ('/wardrobe?show=clothes', 'clothes'),
      ('/wardrobe?show=you', 'you'),
      ('/wardrobe/calendar', 'calendar'),
      ('/activity', 'activity'),
    ]) {
      await _go(t, c, path, '${tag}_$name');
    }
  }

  _group('small', (t) async {
    final c = await _open(t, size: const Size(320, 568));
    await tour(t, c, 'small');
  });
  _group('large', (t) async {
    final c = await _open(t, size: const Size(360, 740), text: 1.6);
    await tour(t, c, 'large');
  });
  _group('tablet', (t) async {
    final c = await _open(t, size: const Size(820, 1180));
    await tour(t, c, 'tablet');
  });
  _group('theme', (t) async {
    final c = await _open(t);
    await c.read(settingsProvider.notifier).setSkin(DripSkin.values[4]);
    await _settle(t);
    await tour(t, c, 'theme');
  });
}
