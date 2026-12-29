import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/notification.dart';
import '../../data/providers.dart';

class ActivityFeed {
  const ActivityFeed(this.items, {this.unread = 0, this.nextCursor});
  final List<ActivityItem> items;
  final int unread;
  final String? nextCursor;
  bool get hasMore => nextCursor != null;
}

class ActivityController extends AsyncNotifier<ActivityFeed> {
  bool _loading = false;

  @override
  Future<ActivityFeed> build() async {
    final p = await ref.watch(activityRepositoryProvider).page();
    return ActivityFeed(p.items, unread: p.unread, nextCursor: p.nextCursor);
  }

  /// The list has been opened: the server counts everything as seen. What
  /// was new stays marked on screen until the list is fetched again.
  Future<void> seen() async {
    final now = state.value;
    if (now == null || now.unread == 0) return;
    try {
      await ref.read(activityRepositoryProvider).markAllRead();
      if (!ref.mounted) return;
      state = AsyncData(ActivityFeed(now.items, nextCursor: now.nextCursor));
    } catch (_) {
      // Still unread; opening it again tries again.
    }
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || !now.hasMore || _loading) return;
    _loading = true;
    try {
      final p = await ref
          .read(activityRepositoryProvider)
          .page(cursor: now.nextCursor);
      if (!ref.mounted) return;
      state = AsyncData(
        ActivityFeed(
          [...now.items, ...p.items],
          unread: now.unread,
          nextCursor: p.nextCursor,
        ),
      );
    } catch (_) {
      // The next scroll to the end asks again.
    } finally {
      _loading = false;
    }
  }

  /// A follow request was answered from here.
  void answered(String id) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(
      ActivityFeed(
        [
          for (final a in now.items)
            a.id == id ? a.copyWith(requestPending: false) : a,
        ],
        unread: now.unread,
        nextCursor: now.nextCursor,
      ),
    );
  }
}

final activityProvider =
    AsyncNotifierProvider<ActivityController, ActivityFeed>(
      ActivityController.new,
    );
