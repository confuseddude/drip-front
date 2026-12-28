import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/providers.dart';
import '../../data/repositories/colour_repository.dart';
import '../../routing/main_shell.dart';
import 'my_profile_screen.dart';
import 'page_kit.dart';
import 'profile_view.dart';

/// The 12-season palettes (`GET /colour/seasons`), kept for the session.
final colourSeasonsProvider = FutureProvider<List<ColourSeason>>((ref) {
  ref.keepAlive();
  return ref.watch(colourRepositoryProvider).seasons();
});

/// The season the user picked as theirs, stored in their onboarding prefs.
final mySeasonIdProvider = Provider<String?>((ref) {
  final prefs = ref.watch(accountProvider).value?.onboardingPrefs;
  final id = prefs?['colourSeason'];
  return id is String ? id : null;
});

/// Colour Theory: the seasonal palette system. Pick the season that suits
/// you and it's saved to your account (there's no automatic analysis yet).
class ColourTheoryProfileScreen extends ConsumerWidget {
  const ColourTheoryProfileScreen({super.key});

  static const _order = ['winter', 'spring', 'summer', 'autumn'];

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    ColourSeason season,
  ) async {
    try {
      final account = await ref.read(accountProvider.future);
      await ref
          .read(accountRepositoryProvider)
          .updateProfile(
            // PATCH replaces the whole object, so keep the other picks.
            onboardingPrefs: {
              ...account.onboardingPrefs,
              'colourSeason': season.id,
            },
          );
      ref.invalidate(accountProvider);
      if (context.mounted) {
        showDripToast(context, '${season.name} is your season');
      }
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seasons = ref.watch(colourSeasonsProvider);
    final mine = ref.watch(mySeasonIdProvider);

    return ShellPage(
      child: Column(
        children: [
          const PageHead('Your colours', back: true),
          Expanded(
            child: seasons.when(
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(child: GridWaiting()),
              error: (_, _) => Trouble(
                'Check your connection and give it another go.',
                onRetry: () => ref.invalidate(colourSeasonsProvider),
              ),
              data: (list) {
                final current = list.where((s) => s.id == mine).firstOrNull;
                final groups = <String, List<ColourSeason>>{};
                for (final s in list) {
                  groups.putIfAbsent(s.parentSeason, () => []).add(s);
                }
                final parents = [
                  ..._order.where(groups.containsKey),
                  ...groups.keys.where((k) => !_order.contains(k)),
                ];
                return LayoutBuilder(
                  builder: (context, box) {
                    final side = profileSide(box.maxWidth);
                    return ListView(
                      padding: EdgeInsets.fromLTRB(
                        side,
                        4,
                        side,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        if (current != null)
                          _MySeason(season: current)
                        else
                          Text(
                            'Hold a few of these up next to your face in '
                            'daylight. The set that makes your skin look '
                            'awake is yours, and the Studio will use it.',
                            style: AppText.manrope(
                              15,
                              color: AppColors.muted,
                              lineHeight: 22,
                            ),
                          ),
                        for (final parent in parents) ...[
                          const SizedBox(height: 26),
                          Text(
                            '${parent[0].toUpperCase()}${parent.substring(1)}',
                            style: AppText.display(17),
                          ),
                          const SizedBox(height: 4),
                          for (final s in groups[parent]!)
                            _SeasonRow(
                              season: s,
                              selected: s.id == mine,
                              onTap: () => _choose(context, ref, s),
                            ),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The season's colours edge to edge, like a paint card.
class _Strip extends StatelessWidget {
  const _Strip(this.colours, {required this.height});
  final List<Color> colours;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12 * context.palette.roundness),
    child: SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in colours) Expanded(child: ColoredBox(color: c)),
        ],
      ),
    ),
  );
}

class _MySeason extends StatelessWidget {
  const _MySeason({required this.season});
  final ColourSeason season;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Strip(season.palette, height: 92),
        const SizedBox(height: 16),
        Text("You're a ${season.name}", style: AppText.display(22)),
        const SizedBox(height: 8),
        Text(
          season.description.isEmpty ? season.tagline : season.description,
          style: AppText.manrope(15, color: AppColors.muted, lineHeight: 22),
        ),
        const SizedBox(height: 16),
        PillButton(
          'Build a fit in these',
          kind: PillKind.accent,
          onTap: () => context.push('/studio/builder'),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _SeasonRow extends StatelessWidget {
  const _SeasonRow({
    required this.season,
    required this.selected,
    required this.onTap,
  });
  final ColourSeason season;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Tap(
        onTap: onTap,
        semanticLabel: '${season.name}${selected ? ', your season' : ''}',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: season.name,
                        children: [
                          TextSpan(
                            text: '  ${season.tagline}',
                            style: AppText.manrope(
                              13.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      style: AppText.manrope(
                        15.5,
                        weight: FontWeight.w800,
                        lineHeight: 21,
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 10),
                    Icon(
                      Icons.check_circle_rounded,
                      size: 22,
                      color: context.palette.accent,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              _Strip(season.palette, height: 34),
            ],
          ),
        ),
      ),
    );
  }
}
