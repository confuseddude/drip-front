import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../core/config/env.dart';
import '../core/errors/error_reporter.dart';
import 'api/api_client.dart';
import 'api/kept_answers.dart';
import 'models/account.dart';
import 'models/meta.dart';
import 'repositories/account_repository.dart';
import 'repositories/activity_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/colour_repository.dart';
import 'repositories/discovery_repository.dart';
import 'repositories/feed_repository.dart';
import 'repositories/local_store.dart';
import 'repositories/outfit_repository.dart';
import 'repositories/posts_repository.dart';
import 'repositories/report_repository.dart';
import 'repositories/social_repository.dart';
import 'repositories/studio_repository.dart';
import 'repositories/stylist_repository.dart';
import 'repositories/tryon_repository.dart';
import 'repositories/wardrobe_import_repository.dart';
import 'repositories/wardrobe_repository.dart';
import 'repositories/wishlist_repository.dart';

/// Overridden in `main()` with what was kept on this phone.
final keptAnswersProvider = Provider<KeptAnswers?>((ref) => null);

/// Overridden in `main()` once [SharedPreferences] has been loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

final localStoreProvider = Provider<LocalStore>(
  (ref) => LocalStore(ref.watch(sharedPreferencesProvider)),
);

// ------------------------------------------------------------------------
// Backend. Supabase is only used for sign-in; everything else goes through
// the Drip API (Backend_app/docs/API.md). Tests override these with fakes.
// ------------------------------------------------------------------------

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(Supabase.instance.client.auth),
);

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    baseUrl: Env.apiBaseUrl,
    auth: ref.watch(authRepositoryProvider),
    uploadHeaders: {'apikey': Env.supabasePublishableKey},
    onFailure: ErrorReporter.instance.recordApiFailure,
    kept: ref.watch(keptAnswersProvider),
    renewAfter: const Duration(milliseconds: 600),
  ),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => ApiAccountRepository(ref.watch(apiClientProvider)),
);

/// The server-owned lists (occasions, vibes, slots…). Kept for the session.
final metaProvider = FutureProvider<AppMeta>((ref) {
  ref.keepAlive();
  return _untilItLoads(ref, ref.watch(accountRepositoryProvider).meta);
});

/// How long to wait before asking again for something the whole app needs.
const askAgainAfter = Duration(seconds: 6);

/// Runs [load]; if the phone was offline or the server was down, asks again a
/// little later. Nothing else would: opening Drip on the metro used to leave
/// Taylor without a single choice until the app was closed.
Future<T> _untilItLoads<T>(Ref ref, Future<T> Function() load) async {
  Timer? again;
  ref.onDispose(() => again?.cancel());
  try {
    return await load();
  } on ApiException catch (e) {
    if (ref.mounted && (e.isNetwork || e.status >= 500)) {
      again = Timer(askAgainAfter, ref.invalidateSelf);
    }
    rethrow;
  }
}

/// The signed-in user's backend profile (`GET /me`). Invalidate after writes.
final accountProvider = FutureProvider<Account>(
  (ref) => _untilItLoads(ref, ref.watch(accountRepositoryProvider).me),
);

// ------------------------------------------------------------------------
// Repositories. The app talks to the Drip API; tests override these with
// the Mock* implementations, which hold sample people and content and never
// run in the app itself.
// ------------------------------------------------------------------------

final feedRepositoryProvider = Provider<FeedRepository>(
  (ref) => ApiFeedRepository(ref.watch(apiClientProvider)),
);

final outfitRepositoryProvider = Provider<OutfitRepository>(
  (ref) => ApiOutfitRepository(ref.watch(apiClientProvider)),
);

final wardrobeRepositoryProvider = Provider<WardrobeRepository>(
  (ref) => ApiWardrobeRepository(
    ref.watch(apiClientProvider),
    ref.watch(localStoreProvider),
  ),
);

/// Gallery import (many photos → sorted pieces).
final wardrobeImportRepositoryProvider = Provider<WardrobeImportRepository>(
  (ref) => ApiWardrobeImportRepository(ref.watch(apiClientProvider)),
);

final stylistRepositoryProvider = Provider<StylistRepository>(
  (ref) => ApiStylistRepository(ref.watch(apiClientProvider)),
);

final studioRepositoryProvider = Provider<StudioRepository>(
  (ref) => ApiStudioRepository(ref.watch(apiClientProvider)),
);

/// The user wearing fits (photos, model, the queue).
final tryOnRepositoryProvider = Provider<TryOnRepository>(
  (ref) => ApiTryOnRepository(ref.watch(apiClientProvider)),
);

final wishlistRepositoryProvider = Provider<WishlistRepository>(
  (ref) => ApiWishlistRepository(ref.watch(apiClientProvider)),
);

/// Pieces from across stores (search, link import, admin review).
final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => ApiDiscoveryRepository(ref.watch(apiClientProvider)),
);

final colourRepositoryProvider = Provider<ColourRepository>(
  (ref) => ApiColourRepository(ref.watch(apiClientProvider)),
);

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ApiReportRepository(
    ref.watch(apiClientProvider),
    ref.watch(localStoreProvider),
  ),
);

final postsRepositoryProvider = Provider<PostsRepository>(
  (ref) => const NoPostsRepository(),
);

final socialRepositoryProvider = Provider<SocialRepository>(
  (ref) => ApiSocialRepository(ref.watch(apiClientProvider)),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => ApiActivityRepository(ref.watch(apiClientProvider)),
);
