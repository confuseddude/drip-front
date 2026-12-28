import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../data/models/outfit.dart';
import '../home/feed_controller.dart';
import '../session/session_controller.dart';
import 'onboarding_widgets.dart';
import 'taste.dart';

/// The payoff: every answer saved, the feed ranked on them, and the top of it
/// on screen with the reason each fit is there.
///
/// These are the real first fits of the user's feed. If they can't be loaded
/// it says so and lets them in anyway.
class FirstFits extends ConsumerStatefulWidget {
  const FirstFits({super.key, required this.onOpen});

  /// Into the app; with a fit id, straight to that fit.
  final void Function({String? fitId}) onOpen;

  @override
  ConsumerState<FirstFits> createState() => _FirstFitsState();
}

class _FirstFitsState extends ConsumerState<FirstFits> {
  List<Outfit>? _fits;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      // Saved first: the feed is ranked on what the account holds.
      await ref.read(sessionProvider.notifier).savePicks();
      ref.invalidate(scrollFeedProvider);
      final feed = await ref.read(feedProvider.future);
      if (!mounted) return;
      setState(() => _fits = feed.items.take(4).toList());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final picks = ref.watch(onboardingProvider);
    final line = tasteLine(picks);
    final fits = _fits;
    final (title, body) = _failed
        ? (
            'ALMOST THERE',
            'Your answers are safe on this phone, but Drip can’t be reached '
                'right now. Try again, or go in and they’ll sync later.',
          )
        : fits == null
        ? ('PULLING YOUR FITS', 'Going through the rails with your list.')
        : fits.isEmpty
        ? (
            'YOU’RE IN',
            'Your answers are saved. Your fits will be on the feed as soon '
                'as there are some to show.',
          )
        : (
            'YOUR FIRST FITS',
            line == null
                ? 'Straight off the top of your feed.'
                : 'You said: $line. So these came first.',
          );
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  header: true,
                  child: Text(title, style: AppText.display(32, lineHeight: 36)),
                ),
                const SizedBox(height: 10),
                Text(
                  body,
                  style: AppText.manrope(
                    16,
                    color: AppColors.muted,
                    lineHeight: 23,
                  ),
                ),
                const SizedBox(height: 22),
                if (!_failed && (fits == null || fits.isNotEmpty))
                  _FitWall(
                    fits: fits,
                    picks: picks,
                    onTap: (o) => widget.onOpen(fitId: o.id),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: _failed
              ? Column(
                  children: [
                    BigButton('Try again', onPressed: _load),
                    const SizedBox(height: 10),
                    BigButton(
                      'Go in anyway',
                      quiet: true,
                      onPressed: () => widget.onOpen(),
                    ),
                  ],
                )
              : BigButton(
                  'Open my feed',
                  loading: fits == null,
                  onPressed: () => widget.onOpen(),
                ),
        ),
      ],
    );
  }
}

/// Two staggered columns, like a rail being filled.
class _FitWall extends StatelessWidget {
  const _FitWall({
    required this.fits,
    required this.picks,
    required this.onTap,
  });
  final List<Outfit>? fits;
  final OnboardingState picks;
  final ValueChanged<Outfit> onTap;

  @override
  Widget build(BuildContext context) {
    final list = fits;
    Widget cell(int i) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: list == null
          ? const _Waiting()
          : i < list.length
          ? Enter(
              key: ValueKey(list[i].id),
              delay: Duration(milliseconds: 90 * i),
              duration: const Duration(milliseconds: 420),
              dy: 24,
              child: _Fit(
                list[i],
                why: whyThisFit(list[i], picks),
                onTap: () => onTap(list[i]),
              ),
            )
          : const SizedBox.shrink(),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: [cell(0), cell(2)])),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 36),
            child: Column(children: [cell(1), cell(3)]),
          ),
        ),
      ],
    );
  }
}

const _fitRatio = 0.66;

class _Waiting extends StatefulWidget {
  const _Waiting();

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Motion.reduced(context) && !_c.isAnimating) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: _fitRatio,
    child: FadeTransition(
      opacity: Tween(begin: 0.5, end: 1.0).animate(_c),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.elevated,
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    ),
  );
}

class _Fit extends StatelessWidget {
  const _Fit(this.fit, {required this.why, required this.onTap});
  final Outfit fit;
  final String? why;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LabelledTap(
    onTap: onTap,
    semanticLabel: [fit.title, ?why].join('. '),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: _fitRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              (16 * context.palette.roundness).clamp(4, 24),
            ),
            child: ColoredBox(
              color: fit.tint == null ? AppColors.elevated : Color(fit.tint!),
              child: DripImage(
                fit.thumb,
                logicalWidth: 220,
                backdrop: fit.tint == null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          why ?? fit.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppText.manrope(
            14,
            weight: FontWeight.w700,
            lineHeight: 19,
          ),
        ),
      ],
    ),
  );
}
