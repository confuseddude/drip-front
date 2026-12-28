import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../tryon/tryon_queue.dart';

/// Puts a catalogue piece on the user's wishlist, or takes it off if it's
/// there, and says which. The one way in for every screen that shows a piece
/// (`garmentId` is `OutfitPiece.id` / `StudioPiece.id`).
Future<void> toggleWant(
  BuildContext context,
  WidgetRef ref,
  String garmentId,
) async {
  Haptics.commit();
  final repo = ref.read(wishlistRepositoryProvider);
  try {
    final items = await ref.read(wishlistProvider.future);
    WishlistItem? had;
    for (final i in items) {
      if (i.garmentId == garmentId) had = i;
    }
    if (had != null) {
      await repo.remove(had.id);
    } else {
      await repo.addGarment(garmentId);
    }
    ref
      ..invalidate(wishlistProvider)
      ..invalidate(accountProvider);
    if (context.mounted) {
      showDripToast(
        context,
        had != null ? 'Off your wishlist' : "It's on your wishlist",
      );
    }
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}

/// Whether [garmentId] is on the user's wishlist.
final wantedProvider = Provider.autoDispose.family<bool, String>(
  (ref, garmentId) => (ref.watch(wishlistProvider).value ?? const []).any(
    (i) => i.garmentId == garmentId,
  ),
);
