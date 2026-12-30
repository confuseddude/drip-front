import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../../routing/app_router.dart';
import 'tryon_queue.dart';
import 'tryon_words.dart';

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

/// "1 January".
String dayAndMonth(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]}';
}

/// "2 of 3 try-ons left, back on 1 January". Null until the server says.
String? allowanceLine(TryOnAllowance? a) {
  if (a == null || a.limit <= 0) return null;
  final back = a.resetsAt == null
      ? ''
      : ' More on ${dayAndMonth(a.resetsAt!)}.';
  return a.remaining == 0
      ? 'No try-ons left this month.$back'
      : '${a.remaining} of ${a.limit} try-ons left this month.'
            '${a.remaining < a.limit ? back : ''}';
}

/// The next plan up from the user's, if the server has one.
DripPlan? _nextPlan(ProviderContainer c, {String? wanted}) {
  final plans = c.read(metaProvider).value?.plans ?? const <DripPlan>[];
  for (final p in plans) {
    if (p.id == wanted) return p;
  }
  final mine = c.read(accountProvider).value?.planId ?? 'free';
  final at = plans.indexWhere((p) => p.id == mine);
  return at >= 0 && at + 1 < plans.length ? plans[at + 1] : null;
}

/// Whether this build has the plans screen (settings owns it).
bool hasPlansScreen(ProviderContainer c) => !c
    .read(routerProvider)
    .configuration
    .findMatch(Uri(path: '/plans'))
    .isError;

/// A refusal as a person would put it, with something to do next. True when
/// the user wants to try with another photo.
Future<bool> showTryOnRefusal(
  BuildContext app,
  ProviderContainer c,
  ApiException e,
) async {
  final allowance = c.read(tryOnQueueProvider).value?.allowance;
  final (title, body) = switch (e.code) {
    'quota' => (
      "That's this month's try-ons",
      [
        if (allowance != null && allowance.limit > 0)
          "You've used all ${allowance.limit}.",
        if (allowance?.resetsAt != null)
          'They come back on ${dayAndMonth(allowance!.resetsAt!)}.'
        else
          'They come back next month.',
      ].join(' '),
    ),
    'queue_full' => (
      'Ten are already waiting',
      'Let one finish first. Each takes about half a minute.',
    ),
    'plan_required' => (
      'New scenes are a plan up',
      'Your free try-ons are for fits and pieces. Putting a picture in a new '
          'place comes with ${_nextPlan(c, wanted: 'pro')?.name ?? 'a bigger '
                  'plan'}.',
    ),
    _ => (
      "We couldn't work with that photo",
      [
        // `model_failed` carries the server's reason as its message.
        if (whyNot(e.message).$2 == TryOnFix.newPhoto) whyNot(e.message).$1,
        'Try one that shows you head to toe, in good light.',
      ].join(' '),
    ),
  };
  final plan = e.code == 'quota' || e.code == 'plan_required'
      ? _nextPlan(c, wanted: e.code == 'plan_required' ? 'pro' : null)
      : null;
  final again = await showDripSheet<bool>(
    app,
    builder: (ctx) => SheetContent(
      title: title,
      subtitle: body,
      children: [
        if (plan != null) _PlanOffer(plan: plan, container: c),
        if (plan != null && hasPlansScreen(c))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: TextAction(
              'See every plan',
              padding: EdgeInsets.zero,
              onTap: () {
                Navigator.of(ctx).pop();
                c.read(routerProvider).push('/plans');
              },
            ),
          ),
        switch (e.code) {
          'queue_full' => AppButton(
            label: 'See your try-ons',
            caps: false,
            onPressed: () {
              Navigator.of(ctx).pop();
              c.read(routerProvider).push('/tryons');
            },
          ),
          'model_failed' => AppButton(
            label: 'Pick another photo',
            caps: false,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          _ => AppButton(
            label: 'Keep scrolling',
            caps: false,
            style: plan == null
                ? AppButtonStyle.primary
                : AppButtonStyle.subtle,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        },
      ],
    ),
  );
  return again ?? false;
}

/// What the next plan up gives, and its price or "Tell me when".
class _PlanOffer extends StatefulWidget {
  const _PlanOffer({required this.plan, required this.container});
  final DripPlan plan;
  final ProviderContainer container;

  @override
  State<_PlanOffer> createState() => _PlanOfferState();
}

class _PlanOfferState extends State<_PlanOffer> {
  bool _busy = false;
  bool _told = false;

  Future<void> _tellMe() async {
    setState(() => _busy = true);
    try {
      await widget.container
          .read(tryOnRepositoryProvider)
          .planInterest(widget.plan.id);
      if (mounted) setState(() => _told = true);
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(plan.name, style: AppText.display(20)),
          const SizedBox(height: 4),
          Text(
            [
              '${plan.tryOnsPerMonth} try-ons a month.',
              if (plan.tagline.isNotEmpty) plan.tagline,
            ].join(' '),
            style: AppText.manrope(14, lineHeight: 21),
          ),
          const SizedBox(height: 14),
          if (_told)
            Text(
              "Done. We'll tell you the day it's on.",
              style: AppText.manrope(14, weight: FontWeight.w700),
            )
          else ...[
            Text(
              plan.priceInr == null
                  ? "It isn't on sale yet."
                  : '${formatPrice(plan.priceInr!)} a month. '
                        "It isn't on sale yet.",
              style: AppText.manrope(13, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Tell me when',
              caps: false,
              loading: _busy,
              onPressed: _tellMe,
            ),
          ],
        ],
      ),
    );
  }
}
