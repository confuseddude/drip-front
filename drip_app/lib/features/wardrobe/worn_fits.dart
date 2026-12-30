import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/stylist.dart';
import '../../data/models/tryon.dart';
import '../../data/models/wardrobe.dart';
import '../../data/models/worn.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/photo_look.dart';
import '../profile/page_kit.dart';
import '../studio/colour_theory.dart';
import '../studio/fit_canvas.dart';
import '../studio/studio_controller.dart';
import '../tryon/tryon_queue.dart';
import 'wardrobe_controller.dart';

/// A piece of the user's own as the canvas holds it.
StudioPiece pieceOfItem(WardrobeItem i) => StudioPiece(
  id: i.id,
  name: i.name,
  category: StudioSlots.label(i.slot ?? 'accessory'),
  image: i.image,
  source: 'wardrobe',
  hex: i.colorway.isEmpty ? null : colourFromWords(i.colorway)?.toARGB32(),
);

/// [items] laid on canvas keys: one of each core piece, up to six extras.
Map<String, StudioPiece> wornOfItems(Iterable<WardrobeItem> items) {
  final out = <String, StudioPiece>{};
  var extras = 0;
  for (final i in items) {
    if (!i.isReady || i.slot == null) continue;
    final p = pieceOfItem(i);
    if (i.slot == 'accessory') {
      if (extras < 6) out[StudioSlots.canvasKey('accessory', extras++)] = p;
    } else {
      out[p.category] ??= p;
    }
  }
  // A dress takes the place of a top and bottoms.
  if (out.containsKey('DRESSES')) {
    out
      ..remove('TOPS')
      ..remove('BOTTOMS');
  }
  return out;
}

/// A whole outfit found in the user's own photos: the pieces their import
/// cut out of the same day's pictures.
class PhotoFit {
  const PhotoFit(this.day, this.items);
  final DateTime day;
  final List<WardrobeItem> items;
}

/// Outfits from the user's photos, newest first. The import dates every
/// piece it finds, so pieces from one day were worn together. Days with only
/// one piece aren't an outfit, and the same outfit twice shows once.
List<PhotoFit> photoFits(List<WardrobeItem> items) {
  final days = <DateTime, List<WardrobeItem>>{};
  for (final i in items) {
    if (i.origin != 'import' || !i.isReady || i.slot == null) continue;
    for (final d in i.wornOn) {
      days.putIfAbsent(dayOf(d), () => []).add(i);
    }
  }
  final seen = <String>{};
  final sorted = days.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final d in sorted)
      if (wornOfItems(days[d]!) case final worn when worn.length >= 2)
        if (seen.add((worn.values.map((p) => p.id).toList()..sort()).join()))
          PhotoFit(d, [
            for (final i in days[d]!)
              if (worn.values.any((p) => p.id == i.id)) i,
          ]),
  ];
}

final photoFitsProvider = Provider<List<PhotoFit>>(
  (ref) => photoFits(ref.watch(wardrobeProvider).value ?? const []),
);

/// The user's own pieces as a small canvas.
class ItemsPicture extends StatelessWidget {
  const ItemsPicture(this.items, {super.key, this.radius = 18});
  final List<WardrobeItem> items;
  final double radius;

  @override
  Widget build(BuildContext context) => _Flat(
    radius: radius,
    child: FitCanvas(worn: wornOfItems(items), compact: true, radius: 0),
  );
}

class _Flat extends StatelessWidget {
  const _Flat({required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: ColoredBox(
      color: kCollageGround,
      child: Center(child: child),
    ),
  );
}

/// What a calendar entry looks like: the user in it when there's a picture,
/// else the fit, else the pieces. Found on the phone first; the server's
/// image fills in for things the phone hasn't loaded.
class WearPicture extends ConsumerWidget {
  const WearPicture(this.entry, {super.key, this.radius = 8});
  final WearEntry entry;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    if (e.genId != null) {
      for (final j
          in ref.watch(tryOnQueueProvider).value?.jobs ?? const <TryOnJob>[]) {
        if (j.id == e.genId && j.isReady) {
          return FitPicture(image: j.outputUrl!, cover: true, radius: radius);
        }
      }
    }
    if (e.userFitId != null) {
      final looks = ref.watch(photoLooksProvider);
      final look = looks.byId('mine:${e.userFitId}');
      if (look != null) return LookPicture(look, radius: radius);
    }
    if (e.fitId != null) {
      final look = ref.watch(photoLooksProvider).byId('fit:${e.fitId}');
      if (look != null) return LookPicture(look, radius: radius);
    }
    if (e.image == null && e.itemIds.isNotEmpty) {
      final items = [
        for (final i
            in ref.watch(wardrobeProvider).value ?? const <WardrobeItem>[])
          if (e.itemIds.contains(i.id)) i,
      ];
      if (items.isNotEmpty) return ItemsPicture(items, radius: radius);
    }
    if (e.image == null && e.fitId != null) {
      final fit = ref.watch(outfitProvider(e.fitId!)).value;
      if (fit != null) return FitPicture.of(fit, radius: radius);
    }
    return FitPicture(
      image: e.image ?? '',
      cover: e.genId != null,
      radius: radius,
    );
  }
}

/// Fresh cut-outs for the Studio from a [PhotoFit].
void openInStudio(WidgetRef ref, List<WardrobeItem> items) =>
    ref.read(studioProvider.notifier).wearPieces(wornOfItems(items));

/// What a calendar entry is called.
String wearTitle(WearEntry e, WidgetRef ref) {
  if ((e.title ?? '').isNotEmpty) return e.title!;
  final looks = ref.read(photoLooksProvider);
  final look =
      looks.byId('mine:${e.userFitId}') ??
      looks.byId('fit:${e.fitId}') ??
      looks.byId('gen:${e.genId}');
  if (look != null) return look.title;
  final n = e.itemIds.length;
  return n == 0
      ? 'A fit'
      : n == 1
      ? 'One piece'
      : '$n pieces of yours';
}
