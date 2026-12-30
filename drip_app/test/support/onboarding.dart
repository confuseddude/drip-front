import 'dart:convert';

import 'package:drip/app.dart';
import 'package:drip/core/platform/shop_link.dart';
import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/repositories/account_repository.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/onboarding/model_photos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Every onboarding answer, as the device stores them mid-flow.
const fullPicks =
    '{"gender":"female","moods":["streetwear","vintage"],"colours":["jet"],'
    '"avoidColours":["blush"],"occasions":["concert"],'
    '"brands":["Urban Monkey"],"budget":2500,"shoppingApps":["myntra"],'
    '"fit":"oversized","sizes":{"top":"M","bottom":"30","waistIn":30,'
    '"shoe":"UK 7","shoulderCm":42,"heightCm":168},"undertone":"warm",'
    '"skinTone":"monk-6"}';

/// The four asked before sign-in.
const tastePicks =
    '{"gender":"male","moods":["minimal"],"colours":["cream"],'
    '"occasions":["concert"]}';

late ProviderContainer container;

/// Four fits as `GET /scroll` sends them, each with something [fullPicks]
/// asked for.
class ReasonedFeed extends MockFeedRepository {
  static final fits = [
    for (final (id, title, image, band, formality, hex, brand) in const [
      (
        'f1', 'Night bus denim', 'discover_baggy_era', 'in', 1, //
        '#15161C', 'Nobero',
      ),
      (
        'f2', 'Corduroy and stripes', 'discover_pastel_shock', 'in', 4, //
        '#7A4B32', 'Urban Monkey',
      ),
      (
        'f3', 'The long grey coat', 'discover_gray_overcoat', 'stretch', 4, //
        '#1B1B1F', 'Snitch',
      ),
      (
        'f4', 'Workshop black', 'builder_model', 'over', 5, //
        '#A0B0C0', 'Snitch',
      ),
    ])
      Outfit.fromJson({
        'id': id,
        'title': title,
        'image': 'assets/images/$image.jpg',
        'budgetBand': band,
        'formality': formality,
        'palette': [
          {'hex': hex, 'name': 'x'},
        ],
        'pieces': [
          {'id': '$id-1', 'slot': 'top', 'name': 'Top', 'brand': brand},
        ],
      }),
  ];

  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async => FeedPage(items: fits);
}

/// A phone with [has] installed. [takes]: whether an app accepts a link.
class FakePhone implements StoreApps {
  FakePhone({this.has = const {}, this.takes = true});
  final Set<String> has;
  final bool takes;
  final asked = <String>[];
  final opened = <(String, Uri)>[];

  @override
  Future<Set<String>> installed(Iterable<String> packages) async {
    asked.addAll(packages);
    return {
      for (final p in packages)
        if (has.contains(p)) p,
    };
  }

  @override
  Future<bool> openIn(String package, Uri url) async {
    if (!has.contains(package) || !takes) return false;
    opened.add((package, url));
    return true;
  }
}

Future<void> settle(WidgetTester t, [int ms = 700]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> boot(
  WidgetTester t, {
  Map<String, Object> prefs = const {},
  Size size = const Size(390, 844),
  bool signedIn = false,
  FakeAuthRepository? auth,
  AccountRepository? account,
  TryOnRepository? tryOns,
  FeedRepository? feed,
  PhotoPicker? picker,
  int ms = 3200,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...testOverrides(
          sp,
          auth: auth,
          signedIn: signedIn,
          account: account,
          tryOns: tryOns,
          feed: feed,
        ),
        if (picker != null) modelPhotoPickerProvider.overrideWithValue(picker),
      ],
      retry: (_, _) => null,
      child: const DripApp(),
    ),
  );
  container = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  await settle(t, ms);
}

/// A 1x1 PNG, for the photo picker.
XFile testPhoto() => XFile.fromData(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
    'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
  name: 'me.png',
);

Finder tapFor(String label) =>
    find.byWidgetPredicate((w) => w is Tap && w.semanticLabel == label);

Future<void> tapText(WidgetTester t, String text, [int ms = 700]) async {
  final f = find.text(text).first;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t, ms);
}
