import 'package:drip/app.dart';
import 'package:drip/core/theme/drip_skin.dart';
import 'package:drip/data/models/outfit.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/data/repositories/wishlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Pumps for [ms]: the tray's progress line never settles by itself.
Future<void> settle(WidgetTester t, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// The whole app, signed in, on Home.
Future<ProviderContainer> bootApp(
  WidgetTester t, {
  FeedRepository? feed,
  TryOnRepository? tryOns,
  WishlistRepository? wishlist,
  Size size = const Size(390, 844),
  DripSkin? skin,
  List<Override> more = const [],
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'session.onboarded': true,
    ...prefs,
    if (skin != null) 'settings.skin': skin.id,
  });
  final sp = await SharedPreferences.getInstance();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        ...testOverrides(
          sp,
          signedIn: true,
          feed: feed,
          tryOns: tryOns,
          wishlist: wishlist,
        ),
        ...more,
      ],
      retry: (_, _) => null,
      child: const DripApp(),
    ),
  );
  final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  await settle(t, 1600);
  return c;
}

/// A fit as the API sends it, [id] being all that's asked for.
Outfit apiFit(String id, [Map<String, dynamic> more = const {}]) =>
    Outfit.fromJson({
      'id': id,
      'title': 'Fit $id',
      'image': 'assets/images/builder_model.jpg',
      'price': 1998,
      'pieces': [
        {
          'id': 'g_$id',
          'slot': 'top',
          'name': 'Tee $id',
          'brand': 'Snitch',
          'price': 999,
          'image': 'assets/images/builder_model.jpg',
          'buyUrl': 'https://shop.test/$id',
        },
      ],
      ...more,
    });

/// Try-ons that stay where the test puts them.
class StillTryOns extends MockTryOnRepository {
  StillTryOns({super.consented, super.photos, super.limit, super.model});

  @override
  Future<TryOnJob> job(String id) async => jobs.firstWhere((j) => j.id == id);
}
