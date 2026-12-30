import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';

/// The user's try-ons, newest first, waiting ones included.
class TryOnQueue {
  const TryOnQueue({
    this.jobs = const [],
    this.allowance,
    this.held = const [],
    this.nextCursor,
  });
  final List<TryOnJob> jobs;
  final TryOnAllowance? allowance;

  /// Asked for while the user's model is still being built: each goes in by
  /// itself the moment it's ready.
  final List<TryOnRequest> held;

  /// More finished pictures, further back.
  final String? nextCursor;

  /// Anything the user is waiting for.
  bool get busy => held.isNotEmpty || jobs.any((j) => !j.isFinished);

  /// On its way: [request] was already asked for and isn't finished.
  bool isWaitingFor(TryOnRequest request) =>
      held.any((h) => h.key == request.key) ||
      waiting.any((j) => j.isFor(request));

  TryOnQueue copyWith({
    List<TryOnJob>? jobs,
    TryOnAllowance? allowance,
    List<TryOnRequest>? held,
    String? Function()? nextCursor,
  }) => TryOnQueue(
    jobs: jobs ?? this.jobs,
    allowance: allowance ?? this.allowance,
    held: held ?? this.held,
    nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
  );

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
    final queue = TryOnQueue(
      jobs: page.items,
      allowance: page.allowance,
      nextCursor: page.nextCursor,
    );
    if (queue.busy) _schedule();
    return queue;
  }

  /// Adds [request] to the queue. Throws [ApiException] with a `code` when
  /// it's refused (`no_photo`, `consent_required`, `quota`, `queue_full`).
  /// Returns null when the same try-on is already on its way.
  Future<TryOnJob?> enqueue(TryOnRequest request) async {
    if (state.value?.isWaitingFor(request) ?? false) return null;
    if (!_starting.add(request.key)) return null;
    try {
      final job = await ref.read(tryOnRepositoryProvider).start(request);
      if (!ref.mounted) return job;
      final now = state.value ?? const TryOnQueue();
      final a = now.allowance;
      state = AsyncData(
        now.copyWith(
          jobs: [
            job.describedBy(request),
            ...now.jobs.where((j) => j.id != job.id),
          ],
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

  /// Keeps [request] until the user's model is built, then queues it.
  void hold(TryOnRequest request) {
    final now = state.value ?? const TryOnQueue();
    if (now.isWaitingFor(request)) return;
    state = AsyncData(now.copyWith(held: [...now.held, request]));
    _schedule();
  }

  void letGo(TryOnRequest request) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(
      now.copyWith(
        held: [
          for (final h in now.held)
            if (h.key != request.key) h,
        ],
      ),
    );
  }

  Future<void> remove(String id) async {
    await ref.read(tryOnRepositoryProvider).remove(id);
    if (!ref.mounted) return;
    final now = state.value;
    if (now != null) {
      state = AsyncData(
        now.copyWith(jobs: [...now.jobs.where((j) => j.id != id)]),
      );
    }
    // A cancelled one gives its try-on back.
    try {
      await refresh();
    } on ApiException {
      // Gone from the server and the screen; the count catches up later.
    }
  }

  Future<void> refresh() async {
    final page = await ref.read(tryOnRepositoryProvider).list();
    if (!ref.mounted) return;
    state = AsyncData(
      TryOnQueue(
        jobs: page.items,
        allowance: page.allowance,
        nextCursor: page.nextCursor,
        held: state.value?.held ?? const [],
      ),
    );
    if (state.requireValue.busy) _schedule();
  }

  /// Older pictures, for the end of the gallery.
  Future<void> loadMore() async {
    final now = state.value;
    final cursor = now?.nextCursor;
    if (now == null || cursor == null || !_starting.add('more')) return;
    try {
      final page = await ref.read(tryOnRepositoryProvider).list(cursor: cursor);
      if (!ref.mounted) return;
      final current = state.value ?? now;
      final seen = {for (final j in current.jobs) j.id};
      state = AsyncData(
        current.copyWith(
          jobs: [
            ...current.jobs,
            for (final j in page.items)
              if (!seen.contains(j.id)) j,
          ],
          nextCursor: () => page.nextCursor,
        ),
      );
    } on ApiException {
      // Asked again when the user reaches the end again.
    } finally {
      _starting.remove('more');
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(pollEvery, _poll);
  }

  Future<void> _poll() async {
    await _sendHeld();
    if (!ref.mounted) return;
    final now = state.value;
    if (now == null || !now.busy) return;
    final repo = ref.read(tryOnRepositoryProvider);
    final fresh = <String, TryOnJob>{};
    // At most two run at once, so the ones further back can't have finished.
    final asked = now.waiting.reversed.take(3);
    await Future.wait([
      for (final j in asked)
        repo
            .job(j.id)
            .then((next) {
              fresh[j.id] = next.describedLike(j);
            })
            // Offline or busy: keep what's shown and ask again.
            .catchError((Object _) {}, test: (e) => e is ApiException),
    ]);
    if (!ref.mounted) return;
    if (fresh.values.any((j) => j.isFinished)) {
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
      current.copyWith(jobs: [for (final j in current.jobs) fresh[j.id] ?? j]),
    );
    if (state.requireValue.busy) _schedule();
  }

  /// Sends what was waiting for the model, once it's built.
  Future<void> _sendHeld() async {
    final held = state.value?.held ?? const <TryOnRequest>[];
    if (held.isEmpty) return;
    final UserModel model;
    try {
      model = await ref.read(tryOnRepositoryProvider).model();
    } on ApiException {
      return;
    }
    if (!ref.mounted || model.isBuilding) return;
    ref.invalidate(userModelProvider);
    for (final request in held) {
      letGo(request);
      if (!model.isReady) continue;
      try {
        await enqueue(request);
      } on ApiException catch (e) {
        if (!ref.mounted) return;
        // Offline: keep it. Anything else is a refusal worth telling.
        if (e.isNetwork) {
          hold(request);
        } else {
          ref.read(tryOnRefusedProvider.notifier).set((request, e));
          return;
        }
      }
      if (!ref.mounted) return;
    }
    if (!model.isReady) {
      ref.read(tryOnRefusedProvider.notifier).set((
        held.first,
        ApiException(
          409,
          model.errorCode ?? 'The model failed',
          code: 'model_failed',
        ),
      ));
    }
  }
}

/// A try-on refused while the user was elsewhere (it was waiting for their
/// model), for the shell to explain.
class TryOnRefused extends Notifier<(TryOnRequest, ApiException)?> {
  @override
  (TryOnRequest, ApiException)? build() => null;
  void set((TryOnRequest, ApiException)? v) => state = v;
}

final tryOnRefusedProvider =
    NotifierProvider<TryOnRefused, (TryOnRequest, ApiException)?>(
      TryOnRefused.new,
    );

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
