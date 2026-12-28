import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../onboarding/onboarding_widgets.dart';

/// Plans the user asked to hear about, remembered on the device.
class PlanInterest extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(localStoreProvider).planInterest;

  Future<void> tell(String planId) async {
    await ref.read(tryOnRepositoryProvider).planInterest(planId);
    state = {...state, planId};
    await ref.read(localStoreProvider).setPlanInterest(state);
  }
}

final planInterestProvider = NotifierProvider<PlanInterest, Set<String>>(
  PlanInterest.new,
);

/// "12 January", for when try-ons come back.
String dayAndMonth(DateTime d) {
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  final l = d.toLocal();
  return '${l.day} ${months[l.month - 1]}';
}

/// The plans, in the server's words (`GET /meta.plans`), and where the user
/// stands this month. Nothing is on sale yet: a plan without a price says so,
/// and the only button is "Tell me when". Also where the app sends someone who
/// has run out of try-ons (`/plans`).
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider).value;
    final meta = ref.watch(metaProvider);
    final plans = meta.value?.plans ?? const <DripPlan>[];
    final mine = account?.planId ?? 'free';
    return ShellPage(
      child: Column(
        children: [
          const DripTopBar(title: 'PLANS', leading: BackGlyph()),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                28 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _ThisMonth(
                  allowance: account?.tryOns,
                  planName: account?.planName,
                ),
                for (final p in plans) ...[
                  const SizedBox(height: 14),
                  _Plan(plan: p, mine: p.id == mine),
                ],
                if (plans.isEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    meta.isLoading
                        ? 'Getting the plans…'
                        : 'The other plans aren’t ready to show yet.',
                    style: AppText.manrope(
                      15,
                      color: AppColors.muted,
                      lineHeight: 22,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 18),
                  Text(
                    'You can’t buy a plan yet, and nothing here charges you. '
                    'Tap “Tell me when” and we’ll let you know.',
                    style: AppText.manrope(
                      13,
                      color: AppColors.muted,
                      lineHeight: 19,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Try-ons left, as big as it matters.
class _ThisMonth extends StatelessWidget {
  const _ThisMonth({required this.allowance, required this.planName});
  final TryOnAllowance? allowance;
  final String? planName;

  @override
  Widget build(BuildContext context) {
    final a = allowance;
    final left = a?.remaining;
    final resets = a?.resetsAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            switch (left) {
              null => 'TRY IT ON BEFORE YOU BUY IT',
              0 => 'THAT’S ALL YOUR TRY-ONS',
              1 => '1 TRY-ON LEFT',
              _ => '$left TRY-ONS LEFT',
            },
            style: AppText.display(30, lineHeight: 34),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            if (planName != null) 'You’re on $planName.',
            if (a != null) '${a.used} of ${a.limit} used this month.',
            if (resets != null) 'They refill on ${dayAndMonth(resets)}.',
          ].join(' '),
          style: AppText.manrope(15, color: AppColors.muted, lineHeight: 22),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _Plan extends ConsumerStatefulWidget {
  const _Plan({required this.plan, required this.mine});
  final DripPlan plan;
  final bool mine;

  @override
  ConsumerState<_Plan> createState() => _PlanState();
}

class _PlanState extends ConsumerState<_Plan> {
  bool _busy = false;

  static const _photos = {
    'pro': ('assets/onboarding/fit-08.webp', Alignment(0, -0.5)),
    'max': ('assets/onboarding/fit-01.webp', Alignment(0, -0.4)),
  };

  Future<void> _tell() async {
    Haptics.commit();
    setState(() => _busy = true);
    try {
      await ref.read(planInterestProvider.notifier).tell(widget.plan.id);
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    } catch (_) {
      if (mounted) showDripToast(context, 'That didn’t send. Try again');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final palette = context.palette;
    final asked = ref.watch(planInterestProvider).contains(p.id);
    final photo = _photos[p.id];
    final radius = (20 * palette.roundness).clamp(6.0, 30.0);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null)
            SizedBox(
              height: 168,
              child: DripImage(
                photo.$1,
                alignment: photo.$2,
                logicalWidth: 420,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      p.name.toUpperCase(),
                      style: AppText.display(24, lineHeight: 28),
                    ),
                    Text(
                      p.id == 'free'
                          ? 'Free'
                          : p.priceInr == null
                          ? 'Price soon'
                          : '₹${p.priceInr} a month',
                      style: AppText.manrope(
                        15,
                        weight: FontWeight.w800,
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
                if (p.tagline.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(p.tagline, style: AppText.manrope(16, lineHeight: 22)),
                ],
                const SizedBox(height: 12),
                for (final f in _lines(p))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      f,
                      style: AppText.manrope(
                        14,
                        color: AppColors.muted,
                        lineHeight: 20,
                      ),
                    ),
                  ),
                if (widget.mine)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Your plan',
                      style: AppText.manrope(
                        15,
                        weight: FontWeight.w800,
                        color: palette.accent,
                      ),
                    ),
                  )
                else if (p.id != 'free') ...[
                  const SizedBox(height: 10),
                  if (asked)
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 56),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'You’re on the list. We’ll tell you.',
                          style: AppText.manrope(
                            16,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                    )
                  else
                    BigButton(
                      'Tell me when',
                      quiet: true,
                      loading: _busy,
                      onPressed: _tell,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The features as sent, led by the try-ons if they don't mention them.
  static List<String> _lines(DripPlan p) {
    final said = p.features.any((f) => f.contains('${p.tryOnsPerMonth}'));
    return [
      if (!said) '${p.tryOnsPerMonth} try-ons a month',
      ...p.features,
    ];
  }
}
