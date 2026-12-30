import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/drip_image.dart';
import '../../core/widgets/drip_picture.dart';
import '../../core/widgets/fit_stage.dart';
import '../../data/providers.dart';
import '../../data/repositories/local_store.dart';
import '../outfits/outfit_controller.dart';
import '../tryon/tryon_queue.dart';
import '../wardrobe/wardrobe_controller.dart';
import 'feed_controller.dart';
import 'piece_shelf.dart';
import 'today_pick.dart';

/// Starts on the picture Home opens with while the phone is still getting the
/// screen ready, so the two arrive together.
void decodeFirstPick(LocalStore store) {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  final pick = keptFeed(store)?.items.firstOrNull;
  if (view == null || pick == null) return;
  final source = FitPicture.source(pick);
  if (source.isEmpty) return;
  final mq = MediaQueryData.fromView(view);
  final width = TodayPick.pictureWidth(mq) * mq.devicePixelRatio;
  if (width <= 0) return;
  // The image cache holds it from here; an error is told where it's shown.
  dripImageAt(source, width)
      .resolve(ImageConfiguration.empty)
      .addListener(
        ImageStreamListener((i, _) => i.dispose(), onError: (_, _) {}),
      );
}

/// While the user looks at the top of Home, what they'll open next is brought
/// to the phone: the next fits, each kind of clothes further down, and the
/// lists behind the other tabs. A few at a time, what's nearest first.
///
/// Only pictures' files, not decoded ones: no memory until they're shown.
final warmUpProvider = FutureProvider<void>((ref) async {
  // Nowhere to keep things (tests): nothing to gain.
  if (ref.read(keptAnswersProvider) == null) return;
  // Home itself comes first.
  await Future<void>.delayed(const Duration(milliseconds: 1200));

  Future<void> quietly(Future<void> Function() work) async {
    if (!ref.mounted) return;
    try {
      await work();
    } catch (_) {
      // The screen that needs it asks for itself, and says so if it can't.
    }
  }

  await quietly(() async {
    final fits = (await ref.read(feedProvider.future)).items;
    // What's on screen comes before everything else.
    for (final fit in fits.take(1)) {
      await PictureStore.keep(FitPicture.source(fit));
    }
    await [
      for (final fit in fits.skip(1).take(3))
        PictureStore.keep(FitPicture.source(fit)),
    ].wait;
  });

  for (final kind in PieceKind.values) {
    await quietly(() async {
      final pieces = await ref.read(shelfProvider(kind).future);
      await [for (final p in pieces.take(3)) PictureStore.keep(p.image)].wait;
    });
  }

  await [
    quietly(() async {
      final mine = await ref.read(libraryProvider.future);
      await [
        for (final fit in mine.saved.take(4))
          PictureStore.keep(FitPicture.source(fit, small: true)),
      ].wait;
    }),
    quietly(() => ref.read(wardrobeProvider.future)),
    quietly(() => ref.read(wishlistProvider.future)),
    quietly(() => ref.read(userModelProvider.future)),
  ].wait;
});
