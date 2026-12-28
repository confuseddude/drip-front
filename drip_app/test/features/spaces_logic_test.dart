import 'dart:ui';

import 'package:drip/data/mock/mock_content.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/models/wardrobe.dart';
import 'package:drip/data/models/worn.dart';
import 'package:drip/data/providers.dart';
import 'package:drip/data/repositories/wardrobe_repository.dart';
import 'package:drip/features/photoshoot/photo_edits.dart';
import 'package:drip/features/profile/wishlist_section.dart';
import 'package:drip/features/studio/colour_theory.dart';
import 'package:drip/features/studio/studio_controller.dart';
import 'package:drip/features/wardrobe/calendar_controller.dart';
import 'package:drip/features/wardrobe/calendar_screen.dart';
import 'package:drip/features/wardrobe/worn_fits.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

/// The parts of Studio, photo studio, wishlist, wardrobe and calendar that
/// don't need a screen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('colour help', () {
    const olive = Color(0xFF595643), rust = Color(0xFF8C3B1A);
    const black = Color(0xFF16181C), white = Color(0xFFF2F0EA);
    const red = Color(0xFFD0202A), green = Color(0xFF1FA34A);

    test('names colours the way people do', () {
      expect(NamedColour.of(black).name, 'black');
      expect(NamedColour.of(const Color(0xFF242B3F)).name, 'navy');
      // A dark, dusty purple-red is never "magenta".
      expect(NamedColour.of(const Color(0xFF4C363E)).name, isNot('magenta'));
      expect(NamedColour.of(black).neutral, isTrue);
      expect(NamedColour.of(red).neutral, isFalse);
    });

    test('says nothing clever about one piece, and reads a real fit', () {
      expect(readColours([olive]).harmony, Harmony.tooSoon);
      expect(readColours([black, white]).harmony, Harmony.neutrals);
      expect(readColours([black, rust, white]).harmony, Harmony.oneColour);
      final loud = readColours([
        red,
        green,
        const Color(0xFF2338D0),
        const Color(0xFFE8C21A),
      ]);
      expect(loud.works, isFalse);
      expect(loud.why, isNotEmpty);
    });

    test('a neutral beats another loud colour next to loud pieces', () {
      expect(
        fitness(black, worn: [red, green]),
        greaterThan(fitness(const Color(0xFFE8C21A), worn: [red, green])),
      );
    });

    test('finds a colour word in a name', () {
      expect(colourFromWords('Olive cargo trousers'), isNotNull);
      expect(colourFromWords('Cargo trousers'), isNull);
    });
  });

  group('photo edits', () {
    test('every crop keeps its shape and stays inside the picture', () {
      for (final shape in PhotoShape.values) {
        for (final (w, h) in [(1024.0, 1536.0), (1600.0, 900.0)]) {
          for (final pan in const [Offset.zero, Offset(1, -1), Offset(-1, 1)]) {
            final r = PhotoEdits(shape: shape, zoom: 1.7, pan: pan).crop(w, h);
            expect(r.width / r.height, closeTo(shape.aspect, 0.001));
            expect(r.left, greaterThanOrEqualTo(-0.01));
            expect(r.top, greaterThanOrEqualTo(-0.01));
            expect(r.right, lessThanOrEqualTo(w + 0.01));
            expect(r.bottom, lessThanOrEqualTo(h + 0.01));
          }
        }
      }
    });

    test('offers 4:5, 1:1 and 9:16', () {
      expect(PhotoShape.values.map((s) => s.ratio), ['4:5', '1:1', '9:16']);
    });
  });

  group('wishlist', () {
    test('links: adds https, refuses what is not a link', () {
      expect(webLink('nike.com/x'), 'https://nike.com/x');
      expect(webLink(' https://a.in/b '), 'https://a.in/b');
      for (final bad in ['', 'size nine', 'nike', 'javascript:alert(1)']) {
        expect(webLink(bad), isNull, reason: bad);
      }
    });

    test('shared text can be bought from, and links only an open list', () {
      const items = [
        WishlistItem(
          id: '1',
          title: 'Suede trainers',
          size: 'UK 9',
          buyUrl: 'https://shop.in/a',
        ),
      ];
      final closed = wishlistText(items, username: 'asha');
      expect(closed, contains('Suede trainers (size UK 9)'));
      expect(closed, contains('https://shop.in/a'));
      expect(closed, isNot(contains('/u/asha')));
      expect(
        wishlistText(items, username: 'asha', open: true),
        contains('/u/asha'),
      );
    });
  });

  group('wear calendar data', () {
    test('reads the new names and the first version of the endpoint', () {
      final a = WearEntry.fromJson({
        'id': 'a',
        'wornOn': '2026-12-28',
        'planned': true,
        'userFitId': 'm1',
      })!;
      expect(
        [a.day, a.planned, a.userFitId],
        [DateTime(2026, 12, 28), true, 'm1'],
      );
      final b = WearEntry.fromJson({
        'id': 'b',
        'worn_date': '2026-12-27T00:00:00.000Z',
        'is_planned': false,
      })!;
      expect([b.day, b.planned], [DateTime(2026, 12, 27), false]);
      expect(WearEntry.fromJson({'id': 'c'}), isNull);
    });

    test('days are named from today', () {
      final today = DateTime(2026, 12, 28);
      expect(dayName(today, today), 'Today');
      expect(dayName(DateTime(2026, 12, 29), today), 'Tomorrow');
      expect(dayName(DateTime(2026, 12, 27), today), 'Yesterday');
      expect(dayName(DateTime(2027, 1, 8), today), 'Friday 8 January');
    });
  });

  group('fits from their photos', () {
    WardrobeItem item(
      String id,
      String slot,
      List<DateTime> on, {
      String origin = 'import',
    }) => WardrobeItem(
      id: id,
      name: id,
      category: slot,
      image: '$id.png',
      status: '',
      slot: slot,
      origin: origin,
      wornOn: on,
    );
    final d1 = DateTime(2026, 12, 1), d2 = DateTime(2026, 12, 4);

    test('pieces from one day are a fit; newest first, repeats once', () {
      final fits = photoFits([
        item('tee', 'top', [d1, d2]),
        item('jeans', 'bottom', [d1, d2]),
        item('cap', 'accessory', [d2]),
      ]);
      expect(fits.map((f) => f.day), [d2, d1]);
      expect(fits.first.items.map((i) => i.id), ['tee', 'jeans', 'cap']);
      final same = photoFits([
        item('tee', 'top', [d1, d2]),
        item('jeans', 'bottom', [d1, d2]),
      ]);
      expect(same, hasLength(1));
    });

    test('one piece is not a fit, and neither is something never worn', () {
      expect(
        photoFits([
          item('tee', 'top', [d1]),
        ]),
        isEmpty,
      );
      expect(
        photoFits([
          item('tee', 'top', [d1], origin: 'upload'),
          item('jeans', 'bottom', [d1], origin: 'upload'),
        ]),
        isEmpty,
      );
    });
  });

  group('with the app state', () {
    Future<ProviderContainer> container({
      MockWardrobeRepository? wardrobe,
      Map<String, Object> prefs = const {},
      SharedPreferences? store,
    }) async {
      if (store == null) SharedPreferences.setMockInitialValues(prefs);
      final sp = store ?? await SharedPreferences.getInstance();
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          ...testOverrides(sp, signedIn: true, wardrobe: wardrobe),
          todayProvider.overrideWithValue(DateTime(2026, 12, 28)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('an unsaved canvas survives the app closing', () async {
      final c = await container();
      final hoodie = MockContent.studioPieces.firstWhere(
        (p) => p.category == 'TOPS',
      );
      c.read(studioProvider.notifier)
        ..setCategory('TOPS')
        ..select(hoodie)
        ..keepDraftNow();
      final sp = c.read(sharedPreferencesProvider);

      final next = await container(store: sp);
      final back = next.read(studioProvider);
      expect(back.worn['TOPS']?.id, hoodie.id);
      expect(back.unsaved, isTrue);

      // Emptied on purpose: nothing comes back.
      next.read(studioProvider.notifier)
        ..reset()
        ..keepDraftNow();
      final third = await container(store: sp);
      expect(third.read(studioProvider).worn, isEmpty);
    });

    test('undo brings back what start over cleared', () async {
      final c = await container();
      final piece = MockContent.studioPieces.firstWhere(
        (p) => p.category == 'TOPS',
      );
      final studio = c.read(studioProvider.notifier)
        ..setCategory('TOPS')
        ..select(piece)
        ..reset();
      expect(c.read(studioProvider).worn, isEmpty);
      studio.undo();
      expect(c.read(studioProvider).worn['TOPS']?.id, piece.id);
    });

    test('yesterday: one tap turns the plan into a day worn', () async {
      final repo = MockWardrobeRepository()
        ..wornLog.add(
          WearEntry(
            id: 'p',
            day: DateTime(2026, 12, 27),
            userFitId: 'm1',
            planned: true,
          ),
        );
      final c = await container(wardrobe: repo);
      final month = wearMonthProvider(DateTime(2026, 12));
      final sub = c.listen(month, (_, _) {});
      final ask = c.listen(yesterdaysPlanProvider, (_, _) {});
      await c.read(month.future);
      expect(ask.read()?.id, 'p');

      await c.read(month.notifier).confirm('p');
      expect(repo.wornLog.single.planned, isFalse);
      expect(sub.read().requireValue.single.planned, isFalse);
      expect(ask.read(), isNull);
    });

    test('a refused change goes back to how it was', () async {
      final repo = _Refuses()
        ..wornLog.add(WearEntry(id: 'p', day: DateTime(2026, 12, 20)));
      final c = await container(wardrobe: repo);
      final month = wearMonthProvider(DateTime(2026, 12));
      c.listen(month, (_, _) {});
      await c.read(month.future);
      await expectLater(
        c.read(month.notifier).remove('p'),
        throwsA(isA<StateError>()),
      );
      expect(c.read(month).requireValue.single.id, 'p');
    });
  });
}

class _Refuses extends MockWardrobeRepository {
  @override
  Future<void> removeWorn(String id) async => throw StateError('no');
}
