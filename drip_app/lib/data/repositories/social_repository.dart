import '../../core/config/env.dart';
import '../api/api_client.dart';
import '../mock/mock_content.dart';
import '../mock/mock_users.dart';
import '../models/outfit.dart';
import '../models/user.dart';
import 'report_repository.dart';

/// A page of people; ask again with [nextCursor] for more.
class UserPage {
  const UserPage({this.users = const [], this.nextCursor});
  final List<DripUser> users;
  final String? nextCursor;
}

/// A page of someone's published fits.
class FitPage {
  const FitPage({this.fits = const [], this.nextCursor});
  final List<Outfit> fits;
  final String? nextCursor;
}

/// People on Drip: profiles, their fits, who follows whom.
abstract interface class SocialRepository {
  /// Null when nobody has that username (or either side blocked the other).
  Future<DripUser?> user(String handle);

  /// Their published fits, newest first.
  Future<FitPage> fits(String handle, {String? cursor});

  Future<UserPage> followers({String? cursor});
  Future<UserPage> following({String? cursor});

  /// People waiting for the user (whose account is private) to say yes.
  Future<UserPage> requests({String? cursor});

  /// Follows, or asks to follow a private account ([FollowStatus.pending]).
  Future<FollowStatus> follow(String handle);

  /// Unfollows, or takes a request back.
  Future<void> unfollow(String handle);
  Future<void> removeFollower(String handle);
  Future<void> answerRequest(String handle, {required bool accept});

  /// Blocking also ends follows both ways; neither sees the other again.
  Future<void> setBlocked(String handle, {required bool blocked});
  Future<void> report(DripUser user, String message);

  /// The line under the user's own name (150 characters at most).
  Future<void> setBio(String bio);
}

class ApiSocialRepository implements SocialRepository {
  ApiSocialRepository(this._api);
  final ApiClient _api;

  static String _at(String handle) =>
      '/users/${Uri.encodeComponent(handle.toLowerCase())}';

  @override
  Future<DripUser?> user(String handle) async {
    try {
      return DripUser.fromJson(
        (await _api.get(_at(handle)) as Map).cast<String, dynamic>(),
      );
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  @override
  Future<FitPage> fits(String handle, {String? cursor}) async {
    final json = await _api.get(
      '${_at(handle)}/fits',
      query: {'cursor': ?cursor},
    ) as Map;
    return FitPage(
      fits: [
        for (final f in (json['fits'] ?? json['items']) as List? ?? const [])
          if (f is Map) Outfit.fromJson(f.cast<String, dynamic>()),
      ],
      nextCursor: json['nextCursor']?.toString(),
    );
  }

  Future<UserPage> _people(String path, String? cursor) async {
    final json = await _api.get(path, query: {'cursor': ?cursor}) as Map;
    return UserPage(
      users: [
        for (final u in (json['users'] as List?) ?? const [])
          // Someone who hasn't picked a username has no profile to open.
          if (u is Map && u['username'] is String)
            DripUser.fromJson(u.cast<String, dynamic>()),
      ],
      nextCursor: json['nextCursor']?.toString(),
    );
  }

  @override
  Future<UserPage> followers({String? cursor}) =>
      _people('/me/followers', cursor);

  @override
  Future<UserPage> following({String? cursor}) =>
      _people('/me/following', cursor);

  @override
  Future<UserPage> requests({String? cursor}) =>
      _people('/me/follow-requests', cursor);

  @override
  Future<FollowStatus> follow(String handle) async {
    final json = await _api.put('${_at(handle)}/follow');
    return json is Map
        ? FollowStatus.parse(json['status'])
        : FollowStatus.accepted;
  }

  @override
  Future<void> unfollow(String handle) =>
      _api.delete('${_at(handle)}/follow');

  @override
  Future<void> removeFollower(String handle) =>
      _api.delete('/me/followers/${Uri.encodeComponent(handle)}');

  @override
  Future<void> answerRequest(String handle, {required bool accept}) {
    final path = '/me/follow-requests/${Uri.encodeComponent(handle)}';
    return accept ? _api.post(path) : _api.delete(path);
  }

  @override
  Future<void> setBlocked(String handle, {required bool blocked}) => blocked
      ? _api.post('${_at(handle)}/block')
      : _api.delete('${_at(handle)}/block');

  @override
  Future<void> report(DripUser user, String message) => _api.post('/reports', {
    ...BugReport(
      kind: 'other',
      message: message,
      screen: 'profile',
      appVersion: Env.appVersion,
      platform: BugReport.thisPlatform(),
    ).toJson(),
    'userId': user.id,
  });

  @override
  Future<void> setBio(String bio) => _api.patch('/me', {'bio': bio});
}

/// Sample people, for tests only.
class MockSocialRepository implements SocialRepository {
  MockSocialRepository({List<DripUser>? people, this.waiting = const []})
    : _people = [
        ...people ?? [...MockUsers.directory, ...MockContent.suggestedCreators],
      ];

  final List<DripUser> _people;
  List<DripUser> waiting;
  final Set<String> blocked = {};
  final List<String> reports = [];
  final Set<String> _removed = {};
  String? bio;

  Future<void> _latency() =>
      Future<void>.delayed(const Duration(milliseconds: 200));

  void _set(String handle, DripUser Function(DripUser) change) {
    final i = _people.indexWhere((u) => u.handle == handle);
    if (i >= 0) _people[i] = change(_people[i]);
  }

  @override
  Future<DripUser?> user(String handle) async {
    await _latency();
    if (blocked.contains(handle)) return null;
    for (final u in _people) {
      if (u.handle == handle) return u;
    }
    return null;
  }

  @override
  Future<FitPage> fits(String handle, {String? cursor}) async {
    await _latency();
    return FitPage(
      fits: MockContent.outfits
          .where((o) => o.creatorHandle == handle)
          .toList(),
    );
  }

  @override
  Future<UserPage> followers({String? cursor}) async {
    await _latency();
    return UserPage(
      users: [
        for (final u in _people)
          if (!u.isMe &&
              !_removed.contains(u.handle) &&
              MockContent.followers.any((f) => f.handle == u.handle))
            u,
      ],
    );
  }

  @override
  Future<UserPage> following({String? cursor}) async {
    await _latency();
    return UserPage(
      users: [
        for (final u in _people)
          if (u.isFollowing) u,
      ],
    );
  }

  @override
  Future<UserPage> requests({String? cursor}) async =>
      UserPage(users: [...waiting]);

  @override
  Future<FollowStatus> follow(String handle) async {
    final u = await user(handle);
    final status = (u?.isPrivate ?? false)
        ? FollowStatus.pending
        : FollowStatus.accepted;
    _set(handle, (u) => u.copyWith(followStatus: status));
    return status;
  }

  @override
  Future<void> unfollow(String handle) async =>
      _set(handle, (u) => u.copyWith(followStatus: FollowStatus.none));

  @override
  Future<void> removeFollower(String handle) async => _removed.add(handle);

  @override
  Future<void> answerRequest(String handle, {required bool accept}) async =>
      waiting = [
        for (final u in waiting)
          if (u.handle != handle) u,
      ];

  @override
  Future<void> setBlocked(String handle, {required bool blocked}) async =>
      blocked ? this.blocked.add(handle) : this.blocked.remove(handle);

  @override
  Future<void> report(DripUser user, String message) async =>
      reports.add('${user.handle}: $message');

  @override
  Future<void> setBio(String bio) async => this.bio = bio;
}
