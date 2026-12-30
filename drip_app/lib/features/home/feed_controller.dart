import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ootd.dart';
import '../../data/models/outfit.dart';
import '../../data/providers.dart';
import '../../data/repositories/feed_repository.dart';
import '../../data/repositories/local_store.dart';
import 'occasions.dart';

/// The Fashion Scroll: ranked, not-seen [Outfit]s, a page at a time.
class FeedState {
  const FeedState({
    required this.items,
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.fromPhone = false,
  });

  final List<Outfit> items;

  /// Null once the feed has been read to the end.
  final String? nextCursor;
  final bool loadingMore;
  final bool loadMoreFailed;

  /// Kept from last time; the new one is still loading.
  final bool fromPhone;

  bool get hasMore => nextCursor != null;

  FeedState copyWith({
    List<Outfit>? items,
    String? Function()? nextCursor,
    bool? loadingMore,
    bool? loadMoreFailed,
  }) => FeedState(
    items: items ?? this.items,
    nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    fromPhone: fromPhone,
  );
}

/// What a feed is narrowed to: an occasion, a brand, both or neither.
typedef FeedFilter = ({String? occasion, String? brand});

/// Everything, ranked for the user.
const FeedFilter anyFit = (occasion: null, brand: null);

/// The feed as it was last time, from the phone.
FeedPage? keptFeed(LocalStore store) {
  final raw = store.lastFeed;
  if (raw == null) return null;
  try {
    final page = FeedPage.fromJson(
      (jsonDecode(raw) as Map).cast<String, dynamic>(),
    );
    return page.items.isEmpty ? null : page;
  } catch (_) {
    return null; // Written by another version: load it again.
  }
}

/// The ranked feed, or only the fits [filter] lets through.
class FeedController extends AsyncNotifier<FeedState> {
  FeedController(this.filter);

  final FeedFilter filter;

  /// A narrowed feed reads ahead until it has this many fits (or the end).
  static const _wanted = 8;

  /// …but stops after this many pages per read, to stay quick.
  static const _maxPages = 6;

  /// The fit on screen in the Scroll, which a refresh mustn't pull away.
  String? _reading;

  @override
  Future<FeedState> build() async {
    final repo = ref.watch(feedRepositoryProvider);
    if (filter != anyFit) {
      final (items, next) = await _read(null, const {});
      return FeedState(items: items, nextCursor: next);
    }
    // The last feed is on the phone: show it at once, then bring it up to
    // date behind it. A pull to refresh always asks the server.
    final kept = ref.isFirstBuild ? _kept() : null;
    if (kept != null) {
      Future.microtask(_catchUp);
      return kept;
    }
    final page = await repo.page();
    _keep(page);
    return FeedState(items: page.items, nextCursor: page.nextCursor);
  }

  FeedState? _kept() {
    final page = keptFeed(ref.read(localStoreProvider));
    return page == null
        ? null
        : FeedState(
            items: page.items,
            nextCursor: page.nextCursor,
            fromPhone: true,
          );
  }

  void _keep(FeedPage page) {
    final raw = page.raw;
    if (raw == null || page.items.isEmpty) return;
    ref
        .read(localStoreProvider)
        .setLastFeed(
          jsonEncode({
            'nextCursor': raw['nextCursor'],
            'items': [
              for (final o in (raw['items'] as List?) ?? const [])
                // A picture of the user is a private link that expires.
                if (o is Map) {...o}..remove('wornImage'),
            ],
          }),
        );
  }

  /// Swaps the feed kept from last time for a new one. What the user has
  /// already swiped through stays above it.
  Future<void> _catchUp() async {
    try {
      final page = await ref.read(feedRepositoryProvider).page();
      if (!ref.mounted) return;
      _keep(page);
      final now = state.value?.items ?? const <Outfit>[];
      final at = _reading == null
          ? -1
          : now.indexWhere((o) => o.id == _reading);
      final above = now.sublist(0, at + 1);
      final seen = {for (final o in above) o.id};
      state = AsyncData(
        FeedState(
          items: [
            ...above,
            for (final o in page.items)
              if (!seen.contains(o.id)) o,
          ],
          nextCursor: page.nextCursor,
        ),
      );
    } catch (_) {
      // Offline: last time's feed is better than an error.
    }
  }

  /// The Scroll is showing [id].
  void reading(String id) => _reading = id;

  bool _suits(Outfit fit) =>
      (Occasions.byId(filter.occasion)?.suits(fit) ?? true) &&
      (filter.brand == null || fit.hasBrand(filter.brand!));

  /// Reads pages from [cursor], keeping fits that suit the [filter]. The API
  /// filters already, so its first page is usually enough; the check and the
  /// read-ahead cover a feed that doesn't (an older server, the fixtures).
  Future<(List<Outfit>, String?)> _read(
    String? cursor,
    Set<String> seen,
  ) async {
    final repo = ref.read(feedRepositoryProvider);
    final out = <Outfit>[];
    var next = cursor;
    for (var i = 0; i < _maxPages; i++) {
      final page = await repo.page(
        cursor: next,
        occasion: filter.occasion,
        brand: filter.brand,
      );
      for (final fit in page.items) {
        if (_suits(fit) && !seen.contains(fit.id)) out.add(fit);
      }
      next = page.nextCursor;
      if (next == null || out.length >= _wanted) break;
    }
    return (out, next);
  }

  /// Fetches the next page (no-op while one is loading or at the end).
  Future<void> loadMore() async {
    final s = state.value;
    if (s == null || !s.hasMore || s.loadingMore) return;
    // The kept feed's place in the server's list is long gone.
    if (s.fromPhone) return _catchUp();
    state = AsyncData(s.copyWith(loadingMore: true, loadMoreFailed: false));
    try {
      final seen = {for (final o in s.items) o.id};
      final List<Outfit> fresh;
      final String? next;
      if (filter == anyFit) {
        final page = await ref
            .read(feedRepositoryProvider)
            .page(cursor: s.nextCursor);
        fresh = page.items;
        next = page.nextCursor;
      } else {
        (fresh, next) = await _read(s.nextCursor, seen);
      }
      if (!ref.mounted) return;
      state = AsyncData(
        s.copyWith(
          items: [
            ...s.items,
            for (final f in fresh)
              if (!seen.contains(f.id)) f,
          ],
          nextCursor: () => next,
          loadingMore: false,
        ),
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = AsyncData(s.copyWith(loadingMore: false, loadMoreFailed: true));
    }
  }

  /// A card was viewed (`open`) or swiped past (`skip`). Fire and forget: a
  /// lost signal only makes the ranking slightly less sharp.
  void signal(String outfitId, String action, {int? dwellMs}) {
    if (!ref.mounted) return;
    ref
        .read(feedRepositoryProvider)
        .signal(outfitId, action, dwellMs: dwellMs)
        .ignore();
  }
}

/// The Scroll's feed, narrowed by a [FeedFilter] ([anyFit] for everything).
final scrollFeedProvider =
    AsyncNotifierProvider.family<FeedController, FeedState, FeedFilter>(
      FeedController.new,
    );

/// The full ranked feed (Home, the Scroll tab).
final feedProvider = scrollFeedProvider(anyFit);

/// A fit already loaded in the feed, if it's there.
final feedOutfitProvider = Provider.family<Outfit?, String>((ref, id) {
  final items = ref.watch(feedProvider).value?.items;
  if (items == null) return null;
  for (final o in items) {
    if (o.id == id) return o;
  }
  return null;
});

// ─────────────────────────────────────────────────────────────── social
// Creator posts, stories and comments: the social layer, which isn't in the
// v1 backend. The mock keeps the (after-beta) UI rendering.

/// Creator posts (OOTD viewer, create-post flow).
class PostsController extends AsyncNotifier<List<Ootd>> {
  @override
  Future<List<Ootd>> build() => ref.watch(postsRepositoryProvider).feed();

  void _replace(Ootd next) {
    final list = state.value;
    if (list == null) return;
    state = AsyncData([for (final o in list) o.id == next.id ? next : o]);
  }

  Future<void> toggleLike(String id) async {
    final current = state.value?.firstWhere((o) => o.id == id);
    if (current == null) return;
    final liked = !current.isLiked;
    _replace(
      current.copyWith(isLiked: liked, likes: current.likes + (liked ? 1 : -1)),
    );
    await ref.read(postsRepositoryProvider).setLiked(id, liked: liked);
  }

  Future<void> toggleSave(String id) async {
    final current = state.value?.firstWhere((o) => o.id == id);
    if (current == null) return;
    final saved = !current.isSaved;
    _replace(
      current.copyWith(isSaved: saved, saves: current.saves + (saved ? 1 : -1)),
    );
    await ref.read(postsRepositoryProvider).setSaved(id, saved: saved);
  }

  Future<void> addComment(String id, String text) async {
    await ref.read(postsRepositoryProvider).addComment(id, text);
    final current = state.value?.where((o) => o.id == id).firstOrNull;
    if (current == null) return;
    _replace(current.copyWith(comments: current.comments + 1));
    ref.invalidate(commentsProvider(id));
  }

  Future<void> share(String id) async {
    await ref.read(postsRepositoryProvider).recordShare(id);
    final current = state.value?.where((o) => o.id == id).firstOrNull;
    if (current == null) return;
    _replace(current.copyWith(shares: current.shares + 1));
  }

  Future<void> publish(Ootd post) async {
    await ref.read(postsRepositoryProvider).publish(post);
    state = AsyncData([post, ...?state.value]);
  }
}

final postsProvider = AsyncNotifierProvider<PostsController, List<Ootd>>(
  PostsController.new,
);

/// Comments for one post.
final commentsProvider = FutureProvider.family<List<OotdComment>, String>(
  (ref, id) => ref.watch(postsRepositoryProvider).comments(id),
);

class StoriesController extends AsyncNotifier<List<Story>> {
  @override
  Future<List<Story>> build() => ref.watch(postsRepositoryProvider).stories();

  void markSeen(String handle) {
    final list = state.value;
    if (list == null) return;
    state = AsyncData([
      for (final s in list) s.handle == handle ? s.copyWith(unseen: false) : s,
    ]);
  }
}

final storiesProvider = AsyncNotifierProvider<StoriesController, List<Story>>(
  StoriesController.new,
);

/// Looks up a single post by id from the loaded posts.
final ootdProvider = Provider.family<Ootd?, String>((ref, id) {
  final list = ref.watch(postsProvider).value;
  if (list == null) return null;
  for (final o in list) {
    if (o.id == id) return o;
  }
  return null;
});
