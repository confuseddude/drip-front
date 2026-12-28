import '../api/api_client.dart';
import '../models/tryon.dart';

/// The user's wishlist, and other people's when they share it.
abstract interface class WishlistRepository {
  Future<List<WishlistItem>> mine();

  /// Null when this person's wishlist isn't visible to the caller.
  Future<List<WishlistItem>?> of(String username);
  Future<WishlistItem> addGarment(
    String garmentId, {
    String? note,
    String? size,
  });
  Future<WishlistItem> addCustom(
    String title, {
    String? url,
    String? note,
    String? size,
  });
  Future<void> update(String id, {String? note, String? size});
  Future<void> remove(String id);

  /// `everyone | followers | private`.
  Future<void> setVisibility(String visibility);
}

class ApiWishlistRepository implements WishlistRepository {
  ApiWishlistRepository(this._api);
  final ApiClient _api;

  static List<WishlistItem> _items(Object? json) => [
    for (final i in ((json as Map)['items'] as List?) ?? const [])
      if (i is Map) WishlistItem.fromJson(i.cast<String, dynamic>()),
  ];

  static WishlistItem _item(Object? json) =>
      WishlistItem.fromJson((json as Map).cast<String, dynamic>());

  @override
  Future<List<WishlistItem>> mine() async =>
      _items(await _api.get('/me/wishlist'));

  @override
  Future<List<WishlistItem>?> of(String username) async {
    try {
      return _items(await _api.get('/users/$username/wishlist'));
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  @override
  Future<WishlistItem> addGarment(
    String garmentId, {
    String? note,
    String? size,
  }) async => _item(
    await _api.post('/me/wishlist', {
      'garmentId': garmentId,
      'note': ?note,
      'size': ?size,
    }),
  );

  @override
  Future<WishlistItem> addCustom(
    String title, {
    String? url,
    String? note,
    String? size,
  }) async => _item(
    await _api.post('/me/wishlist', {
      'title': title,
      'url': ?url,
      'note': ?note,
      'size': ?size,
    }),
  );

  @override
  Future<void> update(String id, {String? note, String? size}) =>
      _api.patch('/me/wishlist/$id', {'note': ?note, 'size': ?size});

  @override
  Future<void> remove(String id) => _api.delete('/me/wishlist/$id');

  @override
  Future<void> setVisibility(String visibility) =>
      _api.patch('/me', {'wishlistVisibility': visibility});
}

/// In-memory wishlist for tests.
class MockWishlistRepository implements WishlistRepository {
  MockWishlistRepository([List<WishlistItem> items = const []])
    : items = [...items];
  final List<WishlistItem> items;
  String visibility = 'followers';
  int _n = 0;

  @override
  Future<List<WishlistItem>> mine() async => [...items];

  @override
  Future<List<WishlistItem>?> of(String username) async =>
      visibility == 'private' ? null : [...items];

  WishlistItem _add(WishlistItem i) {
    items.insert(0, i);
    return i;
  }

  @override
  Future<WishlistItem> addGarment(
    String garmentId, {
    String? note,
    String? size,
  }) async => _add(
    WishlistItem(
      id: 'w${++_n}',
      title: 'Piece',
      garmentId: garmentId,
      note: note,
      size: size,
    ),
  );

  @override
  Future<WishlistItem> addCustom(
    String title, {
    String? url,
    String? note,
    String? size,
  }) async => _add(
    WishlistItem(
      id: 'w${++_n}',
      title: title,
      buyUrl: url,
      note: note,
      size: size,
    ),
  );

  @override
  Future<void> update(String id, {String? note, String? size}) async {}

  @override
  Future<void> remove(String id) async => items.removeWhere((i) => i.id == id);

  @override
  Future<void> setVisibility(String v) async => visibility = v;
}
