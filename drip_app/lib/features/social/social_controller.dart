import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/mock/mock_content.dart';
import '../../data/models/account.dart';
import '../../data/models/outfit.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../data/repositories/social_repository.dart';
import '../onboarding/onboarding_data.dart';
import '../session/session_controller.dart';

/// Follows and unfollows made this session, by username, on top of what the
/// server said when each profile or list was loaded: one tap shows
/// everywhere that person does.
class FollowController extends Notifier<Map<String, FollowStatus>> {
  @override
  Map<String, FollowStatus> build() => const {};

  FollowStatus of(DripUser user) => state[user.handle] ?? user.followStatus;

  /// Follows (or asks a private account), or unfollows / takes the request
  /// back. Shows at once; throws after putting it back if the server refused.
  Future<FollowStatus> toggle(DripUser user) async {
    final repo = ref.read(socialRepositoryProvider);
    final before = of(user);
    final had = state;
    void set(FollowStatus s) => state = {...state, user.handle: s};
    try {
      if (before == FollowStatus.none) {
        set(user.isPrivate ? FollowStatus.pending : FollowStatus.accepted);
        final now = await repo.follow(user.handle);
        if (ref.mounted) set(now);
      } else {
        set(FollowStatus.none);
        await repo.unfollow(user.handle);
      }
    } catch (_) {
      if (ref.mounted) state = had;
      rethrow;
    }
    if (ref.mounted) ref.invalidate(accountProvider);
    return of(user);
  }
}

final followProvider =
    NotifierProvider<FollowController, Map<String, FollowStatus>>(
      FollowController.new,
    );

enum PeopleList { followers, following, requests }

/// A list of people, a page at a time.
class People {
  const People(this.users, this.nextCursor);
  final List<DripUser> users;
  final String? nextCursor;
  bool get hasMore => nextCursor != null;
}

class PeopleController extends AsyncNotifier<People> {
  PeopleController(this.list);
  final PeopleList list;
  bool _loading = false;

  Future<UserPage> _page([String? cursor]) {
    final repo = ref.read(socialRepositoryProvider);
    return switch (list) {
      PeopleList.followers => repo.followers(cursor: cursor),
      PeopleList.following => repo.following(cursor: cursor),
      PeopleList.requests => repo.requests(cursor: cursor),
    };
  }

  @override
  Future<People> build() async {
    ref.watch(socialRepositoryProvider);
    final p = await _page();
    return People(p.users, p.nextCursor);
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || !now.hasMore || _loading) return;
    _loading = true;
    try {
      final p = await _page(now.nextCursor);
      if (!ref.mounted) return;
      state = AsyncData(People([...now.users, ...p.users], p.nextCursor));
    } catch (_) {
      // Keep what's there; the next scroll to the end asks again.
    } finally {
      _loading = false;
    }
  }

  /// Takes someone off this list (a follower removed, a request answered).
  void drop(String handle) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(
      People([
        for (final u in now.users)
          if (u.handle != handle) u,
      ], now.nextCursor),
    );
  }
}

final peopleProvider = AsyncNotifierProvider.autoDispose
    .family<PeopleController, People, PeopleList>(PeopleController.new);

/// Answers a follow request, wherever it's shown.
Future<void> answerFollowRequest(
  WidgetRef ref,
  String handle, {
  required bool accept,
}) async {
  await ref
      .read(socialRepositoryProvider)
      .answerRequest(handle, accept: accept);
  ref
    ..invalidate(peopleProvider(PeopleList.requests))
    ..invalidate(accountProvider);
}

/// Creators to suggest. The backend has no suggestions, so there are none.
final suggestedCreatorsProvider = FutureProvider<List<DripUser>>(
  (ref) async => const [],
);

/// Someone's profile. Null when there's nobody by that name.
final userProvider = FutureProvider.autoDispose.family<DripUser?, String>(
  (ref, handle) => ref.watch(socialRepositoryProvider).user(handle),
);

/// Someone's published fits, a page at a time.
class ProfileFits {
  const ProfileFits(this.fits, this.nextCursor);
  final List<Outfit> fits;
  final String? nextCursor;
  bool get hasMore => nextCursor != null;
}

class ProfileFitsController extends AsyncNotifier<ProfileFits> {
  ProfileFitsController(this.handle);
  final String handle;
  bool _loading = false;

  @override
  Future<ProfileFits> build() async {
    final p = await ref.watch(socialRepositoryProvider).fits(handle);
    return ProfileFits(p.fits, p.nextCursor);
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || !now.hasMore || _loading) return;
    _loading = true;
    try {
      final p = await ref
          .read(socialRepositoryProvider)
          .fits(handle, cursor: now.nextCursor);
      if (!ref.mounted) return;
      state = AsyncData(ProfileFits([...now.fits, ...p.fits], p.nextCursor));
    } catch (_) {
      // The next scroll to the end asks again.
    } finally {
      _loading = false;
    }
  }
}

final profileFitsProvider = AsyncNotifierProvider.autoDispose
    .family<ProfileFitsController, ProfileFits, String>(
      ProfileFitsController.new,
    );

/// The signed-in user's profile: what they set on their account and what
/// their fits say about them (`GET /me`), falling back to their Google
/// identity and, until they have fits, the styles and colours they picked.
class MyProfileController extends AsyncNotifier<DripUser> {
  @override
  Future<DripUser> build() async {
    final user = ref.watch(sessionProvider.select((s) => s.user));
    if (user == null) throw StateError('Not signed in');
    final picks = ref.watch(onboardingProvider);
    // Offline (or no profile yet): the Google identity stands in.
    Account? account;
    try {
      account = await ref.watch(accountProvider.future);
    } catch (_) {
      account = null;
    }
    final handle = account?.username ?? handleFor(user.email);
    final picked = [
      for (final m in MockContent.moods)
        if (picks.moodIds.contains(m.id)) StyleShare(m.id, m.label),
    ];
    return DripUser(
      id: user.id,
      name: account?.displayName ?? user.name ?? handle,
      handle: handle,
      avatar: account?.photoUrl ?? user.avatarUrl ?? '',
      bio: account?.bio ?? '',
      followers: account?.followers ?? 0,
      following: account?.following ?? 0,
      fitsCount: account?.fitsCount ?? 0,
      styleScore: account?.score.round() ?? 0,
      rank: account?.rank,
      likesTotal: account?.likesTotal ?? 0,
      wishlistCount: account?.wishlistCount,
      isPrivate: account?.isPrivate ?? false,
      isMe: true,
      aesthetics: account == null || account.aesthetics.isEmpty
          ? picked
          : account.aesthetics,
      styleDna: [for (final m in picked) m.label.toUpperCase()],
      palette: account != null && account.palette.isNotEmpty
          ? account.palette
          : [
              for (final c in OnboardingData.colours)
                if (picks.paletteIds.contains(c.id)) c.color,
              for (final c in picks.customColours)
                if (picks.paletteIds.contains(c.id)) Color(c.hex),
            ],
    );
  }
}

final myProfileProvider = AsyncNotifierProvider<MyProfileController, DripUser>(
  MyProfileController.new,
);

/// `vighnesh.s+drip@gmail.com` → `vighnesh.s`.
String handleFor(String email) {
  final local = email.split('@').first.split('+').first.toLowerCase();
  final clean = local.replaceAll(RegExp(r'[^a-z0-9._]'), '');
  return clean.isEmpty ? 'me' : clean;
}
