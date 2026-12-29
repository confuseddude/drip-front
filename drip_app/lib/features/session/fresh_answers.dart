import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../activity/activity_controller.dart';
import '../home/bell_menu.dart';
import '../outfits/outfit_controller.dart';
import '../tryon/tryon_queue.dart';
import '../wardrobe/wardrobe_controller.dart';

/// Brings a screen that opened on last time's answer up to date when the new
/// one turns out different.
final freshAnswersProvider = Provider<void>((ref) {
  final sub = ref.watch(apiClientProvider).renewed.listen((path) {
    switch (path) {
      case '/me':
        ref.invalidate(accountProvider);
      case '/me/wishlist':
        ref.invalidate(wishlistProvider);
      case '/activity':
        ref
          ..invalidate(noticesProvider)
          ..invalidate(activityProvider);
      case '/studio':
        ref.invalidate(libraryProvider);
      case '/wardrobe/items':
        ref.invalidate(wardrobeProvider);
    }
  });
  ref.onDispose(sub.cancel);
});
