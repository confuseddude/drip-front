import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/worn.dart';
import '../../routing/main_shell.dart';
import '../profile/page_kit.dart';
import 'calendar_controller.dart';
import 'worn_fits.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "Today", "Tomorrow", "Friday 9 January".
String dayName(DateTime day, DateTime today) =>
    switch (day.difference(today).inHours / 24) {
      0 => 'Today',
      < 1.1 && > 0 => 'Tomorrow',
      > -1.1 && < 0 => 'Yesterday',
      _ => '${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}',
    };

/// What the user wore and what they mean to: a month at a time, each day
/// with its fit in it. Tap a day to add, swap or take one off.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month = monthOf(ref.read(todayProvider));

  void _go(int by) {
    Haptics.tick();
    setState(() => _month = DateTime(_month.year, _month.month + by));
  }

  Future<void> _open(DateTime day, List<WearEntry> entries) async {
    Haptics.tick();
    if (entries.isEmpty) {
      await context.push('/wardrobe/calendar/${isoDay(day)}');
      return;
    }
    final add = await showDripSheet<bool>(
      context,
      builder: (_) => _DaySheet(day: day),
    );
    if (add == true && mounted) {
      await context.push('/wardrobe/calendar/${isoDay(day)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final load = ref.watch(wearMonthProvider(_month));
    final entries = load.value ?? const <WearEntry>[];
    final byDay = <int, List<WearEntry>>{};
    for (final e in entries) {
      if (monthOf(e.day) == _month) {
        byDay.putIfAbsent(e.day.day, () => []).add(e);
      }
    }
    final worn = {
      for (final e in entries)
        if (!e.planned) e.day,
    }.length;
    final planned = {
      for (final e in entries)
        if (e.planned && !e.day.isBefore(today)) e.day,
    }.length;
    final summary = [
      if (worn > 0) '$worn ${worn == 1 ? 'day' : 'days'} logged',
      if (planned > 0) '$planned planned',
    ].join(', ');
    final current = _month == monthOf(today);

    return ShellPage(
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth > 640 ? (box.maxWidth - 600) / 2 : 14.0;
          return ListView(
            children: [
              PageHead(
                'Calendar',
                back: true,
                actions: [
                  if (!current)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PillButton(
                        'Today',
                        onTap: () => setState(() => _month = monthOf(today)),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
                child: const YesterdayCard(),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(side + 6, 6, side - 6, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _month.year == today.year
                                ? _months[_month.month - 1]
                                : '${_months[_month.month - 1]} ${_month.year}',
                            style: AppText.manrope(22, weight: FontWeight.w800),
                          ),
                          Text(
                            load.hasError && !load.hasValue
                                ? "Couldn't load this month"
                                : summary.isNotEmpty
                                ? summary
                                : 'Tap a day to add a fit',
                            style: AppText.manrope(14, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    if (load.hasError && !load.hasValue)
                      IconAction(
                        Icons.refresh_rounded,
                        label: 'Try again',
                        onTap: () => ref.invalidate(wearMonthProvider(_month)),
                      ),
                    IconAction(
                      Icons.chevron_left_rounded,
                      label: 'The month before',
                      onTap: () => _go(-1),
                    ),
                    IconAction(
                      Icons.chevron_right_rounded,
                      label: 'The month after',
                      onTap: () => _go(1),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() > 250) _go(v < 0 ? 1 : -1);
                },
                child: AnimatedSwitcher(
                  duration: Motion.dur(context, Motion.quick),
                  child: Padding(
                    key: ValueKey(_month),
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: _MonthGrid(
                      month: _month,
                      today: today,
                      byDay: byDay,
                      onDay: _open,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
            ],
          );
        },
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.byDay,
    required this.onDay,
  });
  final DateTime month;
  final DateTime today;
  final Map<int, List<WearEntry>> byDay;
  final void Function(DateTime day, List<WearEntry> entries) onDay;

  @override
  Widget build(BuildContext context) {
    final days = DateTime(month.year, month.month + 1, 0).day;
    final lead = month.weekday - 1; // Monday first
    final weeks = ((lead + days) / 7).ceil();
    return Column(
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                for (final d in _weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        d[0],
                        textScaler: TextScaler.noScaling,
                        style: AppText.manrope(
                          12.5,
                          color: AppColors.muted,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        for (var w = 0; w < weeks; w++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 0.7,
                    child: switch (w * 7 + c - lead + 1) {
                      final int n when n >= 1 && n <= days => _Day(
                        day: DateTime(month.year, month.month, n),
                        today: today,
                        entries: byDay[n] ?? const [],
                        onTap: onDay,
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.today,
    required this.entries,
    required this.onTap,
  });
  final DateTime day;
  final DateTime today;
  final List<WearEntry> entries;
  final void Function(DateTime day, List<WearEntry> entries) onTap;

  @override
  Widget build(BuildContext context) {
    final isToday = day == today;
    final future = day.isAfter(today);
    final accent = context.palette.accent;
    // A day worn wins the picture over a plan that didn't happen.
    final shown =
        entries.where((e) => !e.planned).firstOrNull ?? entries.firstOrNull;
    final plan = shown?.planned ?? false;
    final number = Text(
      '${day.day}',
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
      style: AppText.manrope(
        12.5,
        weight: isToday ? FontWeight.w800 : FontWeight.w700,
        color: isToday
            ? context.palette.onAccent
            : shown != null
            ? AppColors.cream
            : future
            ? AppColors.cream.withValues(alpha: 0.85)
            : AppColors.muted,
      ),
    );
    return Tap(
      onTap: () => onTap(day, entries),
      scale: 0.94,
      semanticLabel: [
        dayName(day, today),
        if (shown == null)
          future ? 'nothing planned' : 'nothing logged'
        else
          plan ? 'planned' : 'worn',
        if (entries.length > 1) '${entries.length} fits',
      ].join(', '),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: shown == null
                    ? (future ? AppColors.elevated : AppColors.surface)
                          .withValues(alpha: future ? 0.75 : 0.6)
                    : null,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            if (shown != null)
              Opacity(
                opacity: plan ? 0.6 : 1,
                child: WearPicture(shown, radius: 9),
              ),
            if (plan)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.cyan, width: 1.6),
                ),
              ),
            Positioned(
              left: 3,
              top: 3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isToday
                      ? accent
                      : shown != null
                      ? const Color(0xCC0E1018)
                      : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: number,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Did you wear this yesterday?": one tap turns the plan into a day worn.
/// Takes no room when there's nothing to ask.
class YesterdayCard extends ConsumerWidget {
  const YesterdayCard({super.key});

  Future<void> _answer(
    BuildContext context,
    WidgetRef ref,
    WearEntry e, {
    required bool yes,
  }) async {
    Haptics.commit();
    final month = ref.read(wearMonthProvider(monthOf(e.day)).notifier);
    try {
      await (yes ? month.confirm(e.id) : month.remove(e.id));
      if (context.mounted) {
        showDripToast(context, yes ? 'Logged' : 'Taken off the calendar');
      }
    } on ApiException catch (err) {
      if (context.mounted) showDripToast(context, err.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(yesterdaysPlanProvider);
    return AnimatedSize(
      duration: Motion.dur(context, Motion.nav),
      curve: Motion.out,
      alignment: Alignment.topCenter,
      child: e == null
          ? const SizedBox(width: double.infinity)
          : Container(
              margin: const EdgeInsets.only(top: 10, bottom: 12),
              padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(
                  20 * context.palette.roundness,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 66,
                    height: 92,
                    child: WearPicture(e, radius: 12),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Did you wear it yesterday?',
                          style: AppText.manrope(
                            16,
                            weight: FontWeight.w800,
                            lineHeight: 21,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            PillButton(
                              'I did',
                              kind: PillKind.accent,
                              onTap: () => _answer(context, ref, e, yes: true),
                            ),
                            PillButton(
                              "Didn't",
                              onTap: () => _answer(context, ref, e, yes: false),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// One day: what's on it, and what can be done about it. Pops `true` to add
/// another fit.
class _DaySheet extends ConsumerWidget {
  const _DaySheet({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final month = wearMonthProvider(monthOf(day));
    final entries = [
      for (final e in ref.watch(month).value ?? const <WearEntry>[])
        if (e.day == day) e,
    ];
    final future = day.isAfter(today);

    Future<void> run(Future<void> Function() work) async {
      Haptics.commit();
      try {
        await work();
      } on ApiException catch (e) {
        if (context.mounted) showDripToast(context, e.friendly);
      }
    }

    return SheetBody(
      title: dayName(day, today),
      children: [
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                SizedBox(
                  width: 84,
                  height: 118,
                  child: WearPicture(e, radius: 14),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        wearTitle(e, ref),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.manrope(16, weight: FontWeight.w800),
                      ),
                      Text(
                        e.planned
                            ? future || day == today
                                  ? 'Planned'
                                  : 'Planned, not confirmed'
                            : 'Worn',
                        style: AppText.manrope(14, color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (e.planned && !future)
                            PillButton(
                              'I wore it',
                              kind: PillKind.accent,
                              onTap: () => run(
                                () => ref.read(month.notifier).confirm(e.id),
                              ),
                            ),
                          PillButton(
                            'Take it off',
                            onTap: () async {
                              await run(
                                () => ref.read(month.notifier).remove(e.id),
                              );
                              if (context.mounted && entries.length == 1) {
                                Navigator.of(context).pop(false);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        PillButton(
          future ? 'Plan another fit' : 'Add another fit',
          expand: true,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
