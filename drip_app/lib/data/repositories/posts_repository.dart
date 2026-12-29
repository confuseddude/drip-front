import '../api/api_client.dart';
import '../mock/mock_content.dart';
import '../models/ootd.dart';

/// Loose outfit-of-the-day posts with stories, comments and DMs. Drip doesn't
/// have them: people publish fits from the Studio and they live on profiles.
/// The app runs on [NoPostsRepository]; the mock only feeds tests of the
/// screens that remain.
abstract interface class PostsRepository {
  Future<List<Ootd>> feed();
  Future<List<Story>> stories();
  Future<Ootd?> ootd(String id);
  Future<Ootd> setLiked(String id, {required bool liked});
  Future<Ootd> setSaved(String id, {required bool saved});
  Future<Ootd> publish(Ootd post);
  Future<void> sendReaction(String ootdId, String reaction);
  Future<void> sendMessage(String ootdId, String message);
  Future<List<OotdComment>> comments(String ootdId);
  Future<OotdComment> addComment(String ootdId, String text);
  Future<void> recordShare(String ootdId);
}

/// There are no posts.
class NoPostsRepository implements PostsRepository {
  const NoPostsRepository();

  static Never _none() =>
      throw const ApiException(404, 'That post is not on Drip any more');

  @override
  Future<List<Ootd>> feed() async => const [];
  @override
  Future<List<Story>> stories() async => const [];
  @override
  Future<Ootd?> ootd(String id) async => null;
  @override
  Future<Ootd> setLiked(String id, {required bool liked}) async => _none();
  @override
  Future<Ootd> setSaved(String id, {required bool saved}) async => _none();
  @override
  Future<Ootd> publish(Ootd post) async => _none();
  @override
  Future<void> sendReaction(String ootdId, String reaction) async => _none();
  @override
  Future<void> sendMessage(String ootdId, String message) async => _none();
  @override
  Future<List<OotdComment>> comments(String ootdId) async => const [];
  @override
  Future<OotdComment> addComment(String ootdId, String text) async => _none();
  @override
  Future<void> recordShare(String ootdId) async {}
}

class MockPostsRepository implements PostsRepository {
  final List<Ootd> _feed = List.of(MockContent.feed);

  Future<void> _latency() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<Ootd>> feed() async {
    await _latency();
    return List.unmodifiable(_feed);
  }

  @override
  Future<List<Story>> stories() async {
    await _latency();
    return MockContent.stories;
  }

  @override
  Future<Ootd?> ootd(String id) async {
    for (final o in _feed) {
      if (o.id == id) return o;
    }
    return null;
  }

  @override
  Future<Ootd> setLiked(String id, {required bool liked}) async {
    final i = _feed.indexWhere((o) => o.id == id);
    final o = _feed[i];
    if (o.isLiked == liked) return o;
    return _feed[i] = o.copyWith(
      isLiked: liked,
      likes: o.likes + (liked ? 1 : -1),
    );
  }

  @override
  Future<Ootd> setSaved(String id, {required bool saved}) async {
    final i = _feed.indexWhere((o) => o.id == id);
    final o = _feed[i];
    if (o.isSaved == saved) return o;
    return _feed[i] = o.copyWith(
      isSaved: saved,
      saves: o.saves + (saved ? 1 : -1),
    );
  }

  @override
  Future<Ootd> publish(Ootd post) async {
    await _latency();
    _feed.insert(0, post);
    return post;
  }

  @override
  Future<void> sendReaction(String ootdId, String reaction) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }

  @override
  Future<void> sendMessage(String ootdId, String message) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  final Map<String, List<OotdComment>> _comments = {};

  @override
  Future<List<OotdComment>> comments(String ootdId) async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    return List.unmodifiable(
      _comments.putIfAbsent(ootdId, () => MockContent.commentsFor(ootdId)),
    );
  }

  @override
  Future<OotdComment> addComment(String ootdId, String text) async {
    final list = _comments.putIfAbsent(
      ootdId,
      () => MockContent.commentsFor(ootdId),
    );
    final c = OotdComment(
      id: 'c_${DateTime.now().microsecondsSinceEpoch}',
      handle: 'taylor_drip',
      avatar: MockContent.myAvatar,
      text: text,
      ago: 'NOW',
    );
    list.insert(0, c);
    final i = _feed.indexWhere((o) => o.id == ootdId);
    if (i >= 0) _feed[i] = _feed[i].copyWith(comments: _feed[i].comments + 1);
    return c;
  }

  @override
  Future<void> recordShare(String ootdId) async {
    final i = _feed.indexWhere((o) => o.id == ootdId);
    if (i >= 0) _feed[i] = _feed[i].copyWith(shares: _feed[i].shares + 1);
  }
}
