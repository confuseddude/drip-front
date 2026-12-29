import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/mock/mock_content.dart';
import '../../data/providers.dart';
import '../../data/repositories/stylist_repository.dart';
import '../profile/page_kit.dart' show Trouble;
import '../wardrobe/wardrobe_controller.dart';
import 'stylist_controller.dart';

class TaylorScreen extends ConsumerWidget {
  const TaylorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stylistProvider);
    final controller = ref.read(stylistProvider.notifier);
    final choices = ref.watch(stylistOptionsProvider);
    final options = choices.value;
    final owns = ref.watch(wardrobeProvider).value?.isNotEmpty ?? false;
    final occasions = options?.$1 ?? const <String>[];
    final vibes = options?.$2 ?? const <String>[];
    final loading = s.blueprint.isLoading;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 8.0);

    Future<void> generate() async {
      final result = await controller.generate();
      if (!context.mounted) return;
      if (result != null) {
        context.push('/stylist/result');
        return;
      }
      final error = ref.read(stylistProvider).blueprint.error;
      if (error == null) return;
      showDripToast(
        context,
        error is NoFitsYet
            ? "Taylor's rail is still being stocked. Try again soon."
            : error is ApiException
            ? error.friendly
            : "Taylor didn't answer. Try again.",
      );
    }

    return Scaffold(
      backgroundColor: AppColors.base,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DripTopBar(title: 'Taylor', leading: BackGlyph()),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            26 * context.palette.roundness,
                          ),
                          child: SizedBox(
                            width: 128,
                            height: 128,
                            child: DripImage(
                              MockContent.taylorAvatar,
                              logicalWidth: 128,
                              semanticLabel: 'Taylor',
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Text(
                            'Where to, and in what mood?',
                            style: AppText.display(23, lineHeight: 29),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      "Pick one of each. Taylor is Drip's AI stylist: you get "
                      'one fit and the reason it works.',
                      style: AppText.manrope(
                        15,
                        color: AppColors.muted,
                        lineHeight: 22,
                      ),
                    ),
                    if (choices.hasError && options == null)
                      Trouble(
                        'Check your connection and give it another go.',
                        onRetry: () => ref.invalidate(metaProvider),
                      ),
                    if (occasions.isNotEmpty) ...[
                      const SizedBox(height: 30),
                      Text(
                        'The plan',
                        style: AppText.manrope(17, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final o in occasions)
                            _Chip(
                              label: o,
                              selected: s.occasion == o,
                              onTap: () => controller.setOccasion(o),
                            ),
                        ],
                      ),
                    ],
                    if (vibes.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      Text(
                        'The mood',
                        style: AppText.manrope(17, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final v in vibes)
                            _Chip(
                              label: v,
                              selected: s.vibe == v,
                              onTap: () => controller.setVibe(v),
                            ),
                        ],
                      ),
                    ],
                    // Nothing in the wardrobe, nothing to stick to.
                    if (owns) const SizedBox(height: 26),
                    if (owns)
                      MergeSemantics(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Only what I own',
                                    style: AppText.manrope(
                                      16,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Taylor sticks to your wardrobe when it has a fit.',
                                    style: AppText.manrope(
                                      13.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            DripSwitch(
                              value: s.restrictToWardrobe,
                              onChanged: controller.setRestrict,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, bottom + 16),
              child: AppButton(
                label: 'Style me',
                caps: false,
                loading: loading,
                onPressed: generate,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () {
        if (!selected) Haptics.tick();
        onTap();
      },
      semanticLabel: label,
      child: AnimatedContainer(
        duration: Motion.dur(context, Motion.quick),
        curve: Motion.out,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.cream : AppColors.surface,
          borderRadius: BorderRadius.circular(16 * context.palette.roundness),
        ),
        child: Text(
          label,
          style: AppText.manrope(
            14.5,
            weight: FontWeight.w700,
            color: selected ? AppColors.base : AppColors.cream,
          ),
        ),
      ),
    );
  }
}
