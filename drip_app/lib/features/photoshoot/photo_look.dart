import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/outfit.dart';
import '../../data/models/studio.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../outfits/outfit_controller.dart';
import '../profile/page_kit.dart';
import '../studio/fit_canvas.dart';
import '../studio/studio_controller.dart';
import '../tryon/tryon_queue.dart';

/// What the user can wear in the photo studio: a try-on they've already made,
/// a fit they saved, or one they built.
sealed class PhotoLook {
  const PhotoLook();
  String get id;
  String get title;
  TryOnRequest inScene(String? sceneId);
}

class TriedLook extends PhotoLook {
  const TriedLook(this.job);
  final TryOnJob job;
  @override
  String get id => 'gen:${job.id}';
  @override
  String get title => job.title ?? 'Your try-on';
  @override
  TryOnRequest inScene(String? sceneId) => TryOnRequest.restage(
    job.id,
    title: job.title,
    image: job.outputUrl,
    sceneId: sceneId,
  );
}

class SavedLook extends PhotoLook {
  const SavedLook(this.fit);
  final Outfit fit;
  @override
  String get id => 'fit:${fit.id}';
  @override
  String get title => fit.title;
  @override
  TryOnRequest inScene(String? sceneId) => TryOnRequest.fit(
    fit.id,
    title: fit.title,
    image: fit.thumb,
    sceneId: sceneId,
  );
}

class BuiltLook extends PhotoLook {
  const BuiltLook(this.fit);
  final UserFit fit;
  @override
  String get id => 'mine:${fit.id}';
  @override
  String get title => fit.name;
  @override
  TryOnRequest inScene(String? sceneId) =>
      TryOnRequest.userFit(fit.id, title: fit.name, sceneId: sceneId);
}

/// Everything there is to wear, in the order it's offered.
class PhotoLooks {
  const PhotoLooks({
    this.tried = const [],
    this.built = const [],
    this.saved = const [],
  });
  final List<TriedLook> tried;
  final List<BuiltLook> built;
  final List<SavedLook> saved;

  List<PhotoLook> get all => [...tried, ...built, ...saved];
  bool get isEmpty => tried.isEmpty && built.isEmpty && saved.isEmpty;

  PhotoLook? byId(String? id) {
    for (final l in all) {
      if (l.id == id) return l;
    }
    return null;
  }
}

final photoLooksProvider = Provider<PhotoLooks>((ref) {
  final queue = ref.watch(tryOnQueueProvider).value ?? const TryOnQueue();
  final lib = ref.watch(libraryProvider).value ?? const StudioLibrary();
  final seen = <String>{};
  return PhotoLooks(
    tried: [
      for (final j in queue.ready)
        if (!j.isPhoto) TriedLook(j),
    ],
    built: [
      for (final f in lib.mine)
        if (f.pieces.isNotEmpty) BuiltLook(f),
    ],
    saved: [
      for (final f in [...lib.saved, ...lib.liked])
        if (seen.add(f.id)) SavedLook(f),
    ],
  );
});

/// A look's picture: the user in it, the fit's collage, or the canvas.
class LookPicture extends ConsumerWidget {
  const LookPicture(this.look, {super.key, this.radius = 16});
  final PhotoLook look;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (look) {
      case TriedLook(:final job):
        return FitPicture(
          image: job.outputUrl ?? '',
          cover: true,
          radius: radius,
        );
      case SavedLook(:final fit):
        return FitPicture.of(fit, radius: radius);
      case BuiltLook(:final fit):
        final store = ref.read(localStoreProvider);
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: ColoredBox(
            color: kCollageGround,
            child: Center(
              child: FitCanvas(
                worn: wornForFit(fit, store),
                placed: placementForFit(fit, store),
                stack: fit.stack,
                compact: true,
                radius: 0,
              ),
            ),
          ),
        );
    }
  }
}
