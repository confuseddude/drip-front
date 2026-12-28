import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';

/// The user's try-ons, newest first, waiting ones included.
class TryOnQueue {
  const TryOnQueue({this.jobs = const [], this.allowance});
  final List<TryOnJob> jobs;
  final TryOnAllowance? allowance;

  List<TryOnJob> get waiting => [
    for (final j in jobs)
      if (!j.isFinished) j,
  ];
  List<TryOnJob> get ready => [
    for (final j in jobs)
      if (j.isReady) j,
  ];

  /// The newest finished picture of [fitId], so its card can show the user.
  TryOnJob? wearing(String fitId) {
    for (final j in jobs) {
      if (j.fitId == fitId && j.isReady) return j;
    }
    return null;
  }

  TryOnJob? forFit(String fitId) {
    for (final j in jobs) {
      if (j.fitId == fitId) return j;
    }
    return null;
  }
}

/// Holds the queue for the whole app, so the user keeps scrolling while
/// pictures are made. It polls only while something is waiting.
class TryOnQueueController extends AsyncNotifier<TryOnQueue> {
  static const pollEvery = Duration(seconds: 3);
  Timer? _timer;
  final Set<String> _starting = {};

  @override
  Future<TryOnQueue> build() async {
    ref
      ..keepAlive()
      ..onDispose(() => _timer?.cancel());
    final page = await ref.watch(tryOnRepositoryProvider).list();
    final queue = TryOnQueue(jobs: page.items, allowance: page.allowance);
    if (queue.waiting.isNotEmpty) _schedule();
    return queue;
  }

  /// Adds [request] to the queue. Throws [ApiException] with a `code` when
  /// it's refused (`no_photo`, `consent_required`, `quota`, `queue_full`).
  /// Returns null when the same try-on is already on its way.
  Future<TryOnJob?> enqueue(TryOnRequest request) async {
    if (!_starting.add(request.key)) return null;
    try {
      final job = await ref.read(tryOnRepositoryProvider).start(request);
      final now = state.value ?? const TryOnQueue();
      final a = now.allowance;
      state = AsyncData(
        TryOnQueue(
          jobs: [job, ...now.jobs.where((j) => j.id != job.id)],
          allowance: a == null
              ? null
              : TryOnAllowance(
                  used: a.used + 1,
                  limit: a.limit,
                  resetsAt: a.resetsAt,
                ),
        ),
      );
      _schedule();
      return job;
    } finally {
      _starting.remove(request.key);
    }
  }

  Future<void> remove(String id) async {
    await ref.read(tryOnRepositoryProvider).remove(id);
    await refresh();
  }

  Future<void> refresh() async {
    final page = await ref.read(tryOnRepositoryProvider).list();
    if (!ref.mounted) return;
    state = AsyncData(TryOnQueue(jobs: page.items, allowance: page.allowance));
    if (state.requireValue.waiting.isNotEmpty) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(pollEvery, _poll);
  }

  Future<void> _poll() async {
    final now = state.value;
    if (now == null || now.waiting.isEmpty) return;
    final repo = ref.read(tryOnRepositoryProvider);
    final fresh = <String, TryOnJob>{};
    var finished = false;
    for (final j in now.waiting) {
      try {
        final next = await repo.job(j.id);
        fresh[j.id] = next;
        finished |= next.isFinished;
      } on ApiException {
        // Offline or busy: keep what's shown and ask again.
      }
      if (!ref.mounted) return;
    }
    if (finished) {
      try {
        // Credits may have come back, and links are fresh.
        await refresh();
        ref.invalidate(accountProvider);
        return;
      } on ApiException {
        // Fall through to what the polls said.
      }
      if (!ref.mounted) return;
    }
    final current = state.value ?? now;
    state = AsyncData(
      TryOnQueue(
        jobs: [for (final j in current.jobs) fresh[j.id] ?? j],
        allowance: current.allowance,
      ),
    );
    if (state.requireValue.waiting.isNotEmpty) _schedule();
  }
}

final tryOnQueueProvider =
    AsyncNotifierProvider<TryOnQueueController, TryOnQueue>(
      TryOnQueueController.new,
    );

/// The user's own model (`GET /me/model`). Invalidate after changes.
final userModelProvider = FutureProvider<UserModel>(
  (ref) => ref.watch(tryOnRepositoryProvider).model(),
);

/// The user's own wishlist. Invalidate after changes.
final wishlistProvider = FutureProvider<List<WishlistItem>>(
  (ref) => ref.watch(wishlistRepositoryProvider).mine(),
);
