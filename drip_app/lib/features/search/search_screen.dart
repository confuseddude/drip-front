import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/utils/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/mock/mock_content.dart';
import '../../routing/main_shell.dart';
import '../../data/repositories/outfit_repository.dart';
import '../outfits/outfit_controller.dart';
import '../social/creator_tile.dart';
import 'search_controller.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  int _tab = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _query => _controller.text.trim();

  Future<void> _submit([String? value]) async {
    final q = (value ?? _controller.text).trim();
    if (q.isEmpty) return;
    _controller.text = q;
    await ref.read(recentSearchesProvider.notifier).add(q);
    if (mounted) {
      context.push('/search/results?q=${Uri.encodeQueryComponent(q)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final query = _query;
    final results = query.isEmpty
        ? null
        : ref.watch(searchResultsProvider(query));
    final catalogCount = ref.watch(outfitCatalogProvider).value?.length ?? 0;

    final fitsCount = results?.value?.fits.length ?? catalogCount;
    final peopleCount = results?.value?.creatorHandles.length;
    final vibesCount = results?.value?.vibes.length;

    String label(String base, int? n) => n == null ? base : '$base $n';

    return ShellPage(
      child: Column(
        children: [
          DripTopBar(
            title: 'Search',
            leading: const BackGlyph(),
            trailing: Tap(
              onTap: () => context.push('/stylist'),
              semanticLabel: 'Ask Taylor',
              scale: 0.92,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: DripAvatar(MockContent.taylorAvatar, size: 34),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.only(left: 16),
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(
                  18 * context.palette.roundness,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 22,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: _submit,
                      cursorColor: accent,
                      style: AppText.manrope(16),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: 'Fits, vibes, people',
                        hintStyle: AppText.manrope(16, color: AppColors.muted),
                      ),
                    ),
                  ),
                  if (query.isNotEmpty)
                    Tap(
                      onTap: () => setState(_controller.clear),
                      semanticLabel: 'Clear search',
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  FilterPill(
                    label: label('Fits', fitsCount),
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  FilterPill(
                    label: label('People', peopleCount),
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  FilterPill(
                    label: label('Vibes', vibesCount),
                    selected: _tab == 2,
                    onTap: () => setState(() => _tab = 2),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (results == null) ...[
                  _RecentSearches(onPick: _submit),
                  const SizedBox(height: 8),
                  _TrendingVibes(onPick: _submit),
                ] else
                  results.when(
                    data: (r) =>
                        _LiveResults(results: r, tab: _tab, onVibe: _submit),
                    loading: () => const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: LoadingState(compact: true),
                    ),
                    error: (_, _) => ErrorState(
                      onRetry: () =>
                          ref.invalidate(searchResultsProvider(query)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSearches extends ConsumerWidget {
  const _RecentSearches({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recents = ref.watch(recentSearchesProvider);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Lately',
                style: AppText.manrope(17, weight: FontWeight.w800),
              ),
              if (recents.isNotEmpty)
                TextAction(
                  'Clear',
                  onTap: () =>
                      ref.read(recentSearchesProvider.notifier).clear(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (recents.isEmpty)
            Text(
              'Your searches will wait here.',
              style: AppText.manrope(14, color: AppColors.muted),
            )
          else
            for (final r in recents)
              SizedBox(
                child: Row(
                  children: [
                    Expanded(
                      child: Tap(
                        onTap: () => onPick(r),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.history_rounded,
                              size: 19,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                r,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.manrope(15),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Tap(
                      onTap: () =>
                          ref.read(recentSearchesProvider.notifier).remove(r),
                      semanticLabel: 'Remove $r',
                      child: const SizedBox(
                        width: 48,
                        height: 44,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _TrendingVibes extends ConsumerWidget {
  const _TrendingVibes({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vibes = ref.watch(trendingVibesProvider).value ?? const <String>[];
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Try a vibe',
            style: AppText.manrope(17, weight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in vibes)
                Tap(onTap: () => onPick(v), child: _Vibe(v)),
            ],
          ),
        ],
      ),
    );
  }
}

class _LiveResults extends ConsumerWidget {
  const _LiveResults({
    required this.results,
    required this.tab,
    required this.onVibe,
  });
  final SearchResults results;
  final int tab;
  final ValueChanged<String> onVibe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fits = results.fits;
    final people = results.creatorHandles;
    final vibes = results.vibes;

    Widget empty(String what) => Padding(
      padding: const EdgeInsets.only(top: 32),
      child: EmptyState(
        title: 'No $what for that',
        message: 'Try another word.',
      ),
    );

    switch (tab) {
      case 0:
        if (fits.isEmpty) return empty('fits');
        return Column(
          children: [
            for (final o in fits.take(8))
              Tap(
                onTap: () => context.push('/outfit/${o.id}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 48,
                          height: 56,
                          child: DripImage(o.thumb, logicalWidth: 48),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.title,
                              style: AppText.manrope(
                                15,
                                weight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatPrice(o.price),
                              style: AppText.mono(13, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case 1:
        if (people.isEmpty) return empty('people');
        return Column(
          children: [
            for (final h in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CreatorTile(handle: h),
              ),
          ],
        );
      default:
        if (vibes.isEmpty) return empty('vibes');
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in vibes) Tap(onTap: () => onVibe(v), child: _Vibe(v)),
          ],
        );
    }
  }
}

class _Vibe extends StatelessWidget {
  const _Vibe(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 48),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    decoration: BoxDecoration(
      color: AppColors.elevated,
      borderRadius: BorderRadius.circular(16 * context.palette.roundness),
    ),
    child: Text(label, style: AppText.manrope(14.5, weight: FontWeight.w700)),
  );
}
