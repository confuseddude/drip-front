import 'dart:typed_data';

import 'package:drip/core/widgets/tap.dart';
import 'package:drip/data/api/api_client.dart';
import 'package:drip/data/mock/mock_content.dart';
import 'package:drip/data/models/tryon.dart';
import 'package:drip/data/repositories/feed_repository.dart';
import 'package:drip/data/repositories/tryon_repository.dart';
import 'package:drip/features/wardrobe/import/photo_check.dart';
import 'package:drip/features/tryon/tryon_queue.dart';
import 'package:drip/features/tryon/tryon_setup_sheet.dart';
import 'package:drip/features/tryon/tryon_words.dart';
import 'package:drip/features/tryon/tryons_screen.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';
import '../test_fonts.dart';

/// "The main product of the app": from the button in the feed to a picture of
/// the user, and every way it can be refused.
void main() {
  setUpAll(loadAppFonts);

  final tryIt = find.byWidgetPredicate(
    (w) => w is Tap && w.semanticLabel == 'Try this fit on',
  );
  Finder button(String label) =>
      find.byWidgetPredicate((w) => w is Tap && w.semanticLabel == label);
  final feed = MockFeedRepository(
    outfits: [apiFit('one'), apiFit('two'), apiFit('three')],
  );

  Future<ProviderContainer> onFeed(
    WidgetTester t,
    TryOnRepository tryOns,
  ) async {
    final c = await bootApp(
      t,
      feed: feed,
      tryOns: tryOns,
      more: [
        tryOnPhotoPickerProvider.overrideWithValue(
          (_) async => (
            path: 'me.png',
            bytes: Uint8List.fromList(kTransparentPng),
            type: 'image/png',
          ),
        ),
        tryOnPhotoCheckProvider.overrideWithValue((_) async => PhotoVerdict.ok),
      ],
    );
    c.read(routerProvider).go('/scroll');
    await settle(t, 1200);
    return c;
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('the first time: a photo, two ticks, and the fit is queued', (
    t,
  ) async {
    final repo = StillTryOns(
      consented: false,
      photos: 0,
      model: const UserModel(),
    );
    final c = await onFeed(t, repo);
    await t.tap(tryIt.first);
    await settle(t);
    expect(find.text('See it on you'), findsOneWidget);
    // What happens to the photo is said before anything is picked.
    expect(find.textContaining('processed on Google Cloud'), findsOneWidget);
    expect(find.textContaining('Only you can see it'), findsOneWidget);

    await t.tap(find.text('Choose a photo'));
    await settle(t);
    // Nothing goes anywhere until both are ticked.
    await t.tap(find.text('Make my model'));
    await settle(t, 300);
    expect(repo.photos, 0);
    expect(repo.consented, isFalse);

    await t.tap(find.text("I'm 18 or over"));
    await t.tap(find.text('This is a photo of me'));
    await t.pump();
    await t.tap(find.text('Make my model'));
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await settle(t, 1500);
    expect(repo.consented, isTrue);
    expect(repo.photos, 1);
    expect(find.text('See it on you'), findsNothing);
    // The fit they tapped went straight in, and they're still in the feed.
    expect(repo.jobs.single.fitId, 'one');
    expect(c.read(tryOnQueueProvider).requireValue.waiting, hasLength(1));
    expect(find.text('Putting you in Fit one'), findsOneWidget);
    await end(t);
  });

  testWidgets('after that it is one tap, and never the same one twice', (
    t,
  ) async {
    final repo = StillTryOns();
    await onFeed(t, repo);
    await t.tap(tryIt.first);
    await settle(t);
    expect(find.byType(TryOnSetupSheet), findsNothing);
    expect(repo.jobs, hasLength(1));
    expect(
      button('Your try-on is on its way. Open your try-ons'),
      findsOneWidget,
    );
    expect(find.textContaining('About half a minute'), findsOneWidget);
    await end(t);
  });

  testWidgets('when it is ready the tray says so and the card turns over', (
    t,
  ) async {
    final c = await onFeed(t, MockTryOnRepository());
    await t.tap(tryIt.first);
    await settle(t, 9000);
    expect(c.read(tryOnQueueProvider).requireValue.wearing('one'), isNotNull);
    expect(find.text("You're in"), findsOneWidget);
    // Showing the user now, so the button goes back to the flat-lay.
    expect(button('Show the fit'), findsOneWidget);
    await t.tap(button('Show the fit'));
    await settle(t);
    expect(button('Show it on you'), findsOneWidget);
    await end(t);
  });

  for (final (code, status, says, next) in [
    ('quota', 429, "That's this month's try-ons", 'Keep scrolling'),
    ('queue_full', 429, 'Ten are already waiting', 'See your try-ons'),
    ('plan_required', 403, 'New scenes are a plan up', 'Keep scrolling'),
    (
      'model_failed',
      409,
      "We couldn't work with that photo",
      'Pick another photo',
    ),
    ('no_photo', 409, 'See it on you', 'Choose a photo'),
    ('consent_required', 403, 'See it on you', 'Choose a photo'),
    (
      'gen_unavailable',
      503,
      'Try-ons are taking a break. You still have this one.',
      'Try again',
    ),
    (
      'not_everyday_wear',
      400,
      "Try-ons are for everyday clothes, so this one can't be worn.",
      null,
    ),
    ('bad_scene', 400, "That scene isn't there any more. Pick another.", null),
    (
      'something_new',
      500,
      "That didn't start. No try-on was used.",
      'Try again',
    ),
  ]) {
    testWidgets('refused with $code: plain words and a way on', (t) async {
      final repo = StillTryOns()
        ..nextError = ApiException(status, 'raw $code', code: code);
      final c = await onFeed(t, repo);
      await t.tap(tryIt.first);
      await settle(t, 700);
      expect(find.text(says), findsOneWidget);
      if (next != null) expect(find.text(next), findsOneWidget);
      expect(find.textContaining('raw'), findsNothing);
      expect(c.read(tryOnQueueProvider).requireValue.jobs, isEmpty);
      await end(t);
    });
  }

  testWidgets('a fit asked for while the model is built goes in by itself', (
    t,
  ) async {
    final repo = _Building();
    final c = await onFeed(t, repo);
    c
        .read(tryOnQueueProvider.notifier)
        .hold(const TryOnRequest.fit('two', title: 'Fit two'));
    await settle(t, 3500);
    expect(find.text('Building your model'), findsOneWidget);
    expect(repo.jobs, isEmpty);
    repo.built = true;
    await settle(t, 3500);
    expect(repo.jobs.single.fitId, 'two');
    expect(c.read(tryOnQueueProvider).requireValue.held, isEmpty);
    await end(t);
  });

  testWidgets('a model that could not be built says why', (t) async {
    final repo = _Building()
      ..built = true
      ..failed = 'photo_many_people';
    final c = await onFeed(t, repo);
    c.read(tryOnQueueProvider.notifier).hold(const TryOnRequest.fit('two'));
    await settle(t, 4200);
    expect(find.text("We couldn't work with that photo"), findsOneWidget);
    expect(find.textContaining('It has to be just you.'), findsOneWidget);
    await end(t);
  });

  group('your try-ons', () {
    TryOnJob job(String id, TryOnStatus status, {String? why}) => TryOnJob(
      id: id,
      status: status,
      fitId: 'fit_$id',
      title: 'Fit $id',
      errorCode: why,
      outputUrl: status == TryOnStatus.done ? MockContent.shootResult : null,
    );

    testWidgets('waiting, ready and failed, with the month told straight', (
      t,
    ) async {
      final repo = StillTryOns(limit: 30)
        ..used = 12
        ..jobs.addAll([
          job('a', TryOnStatus.queued),
          job('b', TryOnStatus.done),
          job('c', TryOnStatus.failed, why: 'photo_many_people'),
        ]);
      final c = await bootApp(t, tryOns: repo);
      c.read(routerProvider).go('/tryons');
      await settle(t);
      expect(find.byType(TryOnsScreen), findsOneWidget);
      expect(find.text('18 of 30 try-ons left this month.'), findsOneWidget);
      expect(find.text("Didn't work"), findsOneWidget);
      expect(find.textContaining('other people in your photo'), findsOneWidget);
      expect(find.text('New photo'), findsOneWidget);

      await t.tap(find.text('Cancel'));
      await settle(t);
      expect(repo.jobs.map((j) => j.id), ['b', 'c']);
      expect(find.text('Cancelled. Your try-on is back.'), findsOneWidget);
      await end(t);
    });

    testWidgets('one being made cannot be cancelled, and it says so', (
      t,
    ) async {
      final repo = _Running()..jobs.add(job('a', TryOnStatus.queued));
      final c = await bootApp(t, tryOns: repo);
      c.read(routerProvider).go('/tryons');
      await settle(t);
      await t.tap(find.text('Cancel'));
      await settle(t, 500);
      expect(find.textContaining("It's being made right now"), findsOneWidget);
      expect(repo.jobs, hasLength(1));
      await end(t);
    });

    testWidgets('on the free plan a new scene is explained, not refused', (
      t,
    ) async {
      final repo = StillTryOns()..jobs.add(job('b', TryOnStatus.done));
      final c = await bootApp(t, tryOns: repo);
      c.read(routerProvider).go('/tryons/b');
      await settle(t);
      await t.tap(find.text('New scene'));
      await settle(t);
      expect(find.text('New scenes are a plan up'), findsOneWidget);
      await end(t);
    });

    testWidgets('deleting one asks first, then it is gone', (t) async {
      final repo = StillTryOns()..jobs.add(job('b', TryOnStatus.done));
      final c = await bootApp(t, tryOns: repo);
      c.read(routerProvider).go('/tryons/b');
      await settle(t);
      await t.tap(find.text('Delete'));
      await settle(t);
      expect(find.text('Delete this picture?'), findsOneWidget);
      expect(repo.jobs, hasLength(1));
      await t.tap(find.text('DELETE'));
      await settle(t);
      expect(repo.jobs, isEmpty);
      await end(t);
    });
  });

  test('every reason the server gives has words of its own', () {
    final other = whyNot('never heard of it').$1;
    for (final code in [
      'photo_no_person',
      'photo_many_people',
      'photo_not_adult',
      'photo_not_dressed',
      'not_everyday_wear',
      'outfit_gone',
      'source_gone',
      'blocked',
      'busy',
      'no_photo',
    ]) {
      expect(whyNot(code).$1, isNot(other), reason: code);
      expect(whyNot(code).$1, isNot(contains('_')));
    }
  });
}

class _Building extends StillTryOns {
  bool built = false;
  String? failed;

  @override
  Future<UserModel> model() async => failed != null && built
      ? UserModel(status: 'failed', photoCount: 1, errorCode: failed)
      : built
      ? super.model()
      : const UserModel(status: 'building', photoCount: 1);
}

class _Running extends StillTryOns {
  @override
  Future<void> remove(String id) async =>
      throw const ApiException(409, 'being made', code: 'running');
}

/// One clear pixel.
const kTransparentPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
