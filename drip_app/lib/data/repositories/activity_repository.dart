import '../api/api_client.dart';
import '../mock/mock_content.dart';
import '../models/notification.dart';

class ActivityPage {
  const ActivityPage({
    this.items = const [],
    this.unread = 0,
    this.nextCursor,
  });
  final List<ActivityItem> items;
  final int unread;
  final String? nextCursor;
}

/// What people did with the user's fits and profile (`/activity`).
abstract interface class ActivityRepository {
  Future<ActivityPage> page({String? cursor});

  /// Everything up to now has been seen.
  Future<void> markAllRead();
}

class ApiActivityRepository implements ActivityRepository {
  ApiActivityRepository(this._api);
  final ApiClient _api;

  @override
  Future<ActivityPage> page({String? cursor}) async {
    final json = await _api.get(
      '/activity',
      query: {'cursor': ?cursor},
    ) as Map;
    return ActivityPage(
      items: [
        for (final i in (json['items'] as List?) ?? const [])
          if (i is Map) ActivityItem.fromJson(i.cast<String, dynamic>()),
      ],
      unread: (json['unreadCount'] as num?)?.toInt() ?? 0,
      nextCursor: json['nextCursor']?.toString(),
    );
  }

  @override
  Future<void> markAllRead() =>
      _api.post('/activity/read', const <String, dynamic>{});
}

/// Sample activity, for tests only.
class MockActivityRepository implements ActivityRepository {
  MockActivityRepository([List<ActivityItem>? items])
    : _items = [...items ?? MockContent.activity];
  final List<ActivityItem> _items;

  @override
  Future<ActivityPage> page({String? cursor}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return ActivityPage(
      items: List.unmodifiable(_items),
      unread: _items.where((i) => !i.isRead).length,
    );
  }

  @override
  Future<void> markAllRead() async {
    for (var i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(isRead: true);
    }
  }
}
