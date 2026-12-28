import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/worn.dart';
import '../../data/providers.dart';
import 'wardrobe_controller.dart';

DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

/// Today, as the calendar sees it. Tests pin it.
final todayProvider = Provider<DateTime>((_) => dayOf(DateTime.now()));

/// One month of the wear calendar. Changes show at once and go back if the
/// server refuses them.
class WearMonth extends AsyncNotifier<List<WearEntry>> {
  WearMonth(this.month);
  final DateTime month;

  @override
  Future<List<WearEntry>> build() => ref
      .watch(wardrobeRepositoryProvider)
      .worn(from: month, to: DateTime(month.year, month.month + 1, 0));

  /// Logs [draft] on [day]: a plan when the day is still to come.
  Future<void> log(
    DateTime day,
    WearDraft draft, {
    required bool planned,
  }) async {
    final repo = ref.read(wardrobeRepositoryProvider);
    final saved = await repo.logWorn(day, draft, planned: planned);
    if (!ref.mounted) return;
    // An answer without a picture keeps the one the user picked.
    final e = WearEntry(
      id: saved.id,
      day: dayOf(day),
      planned: planned,
      itemIds: saved.itemIds.isEmpty ? draft.itemIds : saved.itemIds,
      fitId: saved.fitId ?? draft.fitId,
      userFitId: saved.userFitId ?? draft.userFitId,
      genId: saved.genId ?? draft.genId,
      title: saved.title ?? draft.title,
      image: saved.image ?? draft.image,
      note: saved.note,
    );
    state = AsyncData([...?state.value, e]);
    _worn(planned);
  }

  Future<void> confirm(String id) => _change(
    [
      for (final e in state.value ?? const <WearEntry>[])
        e.id == id ? e.copyWith(planned: false) : e,
    ],
    () => ref.read(wardrobeRepositoryProvider).confirmWorn(id),
    worn: true,
  );

  Future<void> remove(String id) => _change([
    for (final e in state.value ?? const <WearEntry>[])
      if (e.id != id) e,
  ], () => ref.read(wardrobeRepositoryProvider).removeWorn(id));

  Future<void> _change(
    List<WearEntry> next,
    Future<void> Function() send, {
    bool worn = false,
  }) async {
    final before = state;
    state = AsyncData(next);
    try {
      await send();
    } catch (_) {
      if (ref.mounted) state = before;
      rethrow;
    }
    if (worn && ref.mounted) _worn(false);
  }

  /// Wear counts in the wardrobe have moved.
  void _worn(bool planned) {
    if (!planned) ref.invalidate(wardrobeProvider);
  }
}

final wearMonthProvider =
    AsyncNotifierProvider.family<WearMonth, List<WearEntry>, DateTime>(
      WearMonth.new,
    );

/// What the user meant to wear yesterday and hasn't said they did. Null while
/// there's nothing to ask.
final yesterdaysPlanProvider = Provider<WearEntry?>((ref) {
  final today = ref.watch(todayProvider);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final month = ref.watch(wearMonthProvider(monthOf(yesterday))).value;
  for (final e in month ?? const <WearEntry>[]) {
    if (e.planned && e.day == yesterday) return e;
  }
  return null;
});
