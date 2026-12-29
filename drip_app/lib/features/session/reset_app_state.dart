import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/drip_picture.dart';
import '../../data/providers.dart';
import '../activity/activity_controller.dart';
import '../bag/bag_controller.dart';
import '../create/create_ootd_controller.dart';
import '../home/bell_menu.dart';
import '../home/feed_controller.dart';
import '../home/piece_shelf.dart';
import '../home/warm_up.dart';
import '../onboarding/local_selfie.dart';
import '../outfits/outfit_controller.dart';
import '../search/search_controller.dart';
import '../settings/settings_controller.dart';
import '../social/social_controller.dart';
import '../studio/reference_picture.dart';
import '../studio/studio_controller.dart';
import '../stylist/stylist_controller.dart';
import '../tryon/tryon_queue.dart';
import '../tryon/tryon_tray.dart';
import '../wardrobe/calendar_controller.dart';
import '../wardrobe/import/import_controller.dart';
import '../wardrobe/wardrobe_controller.dart';
import 'session_controller.dart';

/// Clears every piece of per-account state (called on logout) so the next
/// session starts from a clean slate.
void resetAppState(WidgetRef ref) {
  // Stop following a gallery import (its progress notification too).
  ref.read(wardrobeImportProvider.notifier).forget();
  // Pictures kept on the phone, too: the next person starts clean.
  PictureStore.clear().ignore();
  ref.read(keptAnswersProvider)?.clear().ignore();
  // The picture pinned in the Studio was this account's.
  ref.read(referenceProvider.notifier).unpin();
  // Data sources first so dependants rebuild from fresh repositories.
  ref
    ..invalidate(apiClientProvider)
    ..invalidate(feedRepositoryProvider)
    ..invalidate(outfitRepositoryProvider)
    ..invalidate(wardrobeRepositoryProvider)
    ..invalidate(wardrobeImportRepositoryProvider)
    ..invalidate(studioRepositoryProvider)
    ..invalidate(postsRepositoryProvider)
    ..invalidate(socialRepositoryProvider)
    ..invalidate(activityRepositoryProvider)
    ..invalidate(localStoreProvider)
    ..invalidate(accountProvider)
    ..invalidate(scrollFeedProvider)
    ..invalidate(shelfProvider)
    ..invalidate(warmUpProvider)
    ..invalidate(noticesProvider)
    ..invalidate(tryOnRepositoryProvider)
    ..invalidate(tryOnNewsProvider)
    ..invalidate(tryOnQueueProvider)
    ..invalidate(tryOnRefusedProvider)
    ..invalidate(userModelProvider)
    ..invalidate(wishlistProvider)
    ..invalidate(postsProvider)
    ..invalidate(storiesProvider)
    ..invalidate(libraryProvider)
    ..invalidate(fitMarksProvider)
    ..invalidate(outfitCatalogProvider)
    ..invalidate(wardrobeProvider)
    ..invalidate(rotationProvider)
    ..invalidate(followProvider)
    ..invalidate(myProfileProvider)
    ..invalidate(activityProvider)
    ..invalidate(settingsProvider)
    ..invalidate(onboardingProvider)
    ..invalidate(localSelfieProvider)
    ..invalidate(recentSearchesProvider)
    ..invalidate(bagProvider)
    ..invalidate(studioProvider)
    ..invalidate(stylistProvider)
    ..invalidate(createOotdProvider)
    ..invalidate(tryOnQueueProvider)
    ..invalidate(userModelProvider)
    ..invalidate(wishlistProvider)
    ..invalidate(wearMonthProvider)
    ..invalidate(connectedAccountsProvider);
}
