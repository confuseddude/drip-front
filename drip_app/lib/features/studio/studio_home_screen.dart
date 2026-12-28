import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/studio.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../hints/hints.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/scenes.dart';
import '../profile/page_kit.dart';
import '../wardrobe/wardrobe_controller.dart';
import 'fit_canvas.dart';
import 'studio_controller.dart';

/// Drip Studio: where you make your own fits. The canvas comes first (yours,
/// if you left one half done), then everything you've made.
class StudioHomeScreen extends ConsumerWidget {
  const StudioHomeScreen({super.key});

  void _open(BuildContext context, WidgetRef ref, {required bool wardrobe}) {
    ref.read(studioProvider.notifier).useSource(wardrobe: wardrobe);
    context.push('/studio/builder');
  }

  Future<void> _fromWardrobe(BuildContext context, WidgetRef ref) async {
    try {
      final items = await ref.read(wardrobeProvider.future);
      if (!context.mounted) return;
      if (items.isEmpty) {
        showDripToast(
          context,
          'Your wardrobe is empty. Add a few pieces first',
        );
        context.go('/wardrobe');
        return;
      }
    } catch (_) {
      if (!context.mounted) return;
    }
    _open(context, ref, wardrobe: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final mine = lib.value?.mine ?? const <UserFit>[];
    final studio = ref.watch(studioProvider);
    final going = studio.unsaved;
    final text = AppText.manrope(15, color: AppColors.muted, lineHeight: 22);

    return ShellPage(
      child: RefreshIndicator(
        color: context.palette.accent,
        backgroundColor: AppColors.surface,
        onRefresh: () async {
          ref.invalidate(libraryProvider);
          await ref.read(libraryProvider.future);
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth > 760
                ? (box.maxWidth - 720) / 2
                : kGutter;
            return CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: PageHead('Studio')),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 4, side, 0),
                  sliver: SliverList.list(
                    children: [
                      HintAnchor(
                        id: 'studio.new',
                        child: _Bench(
                          studio: studio,
                          going: going,
                          onOpen: () => going
                              ? context.push('/studio/builder')
                              : _open(context, ref, wardrobe: false),
                          onNew: () => _open(context, ref, wardrobe: false),
                          onWardrobe: () => _fromWardrobe(context, ref),
                          onSurprise: () {
                            ref.read(studioProvider.notifier)
                              ..useSource(wardrobe: false)
                              ..randomize();
                            context.push('/studio/builder');
                          },
                        ),
                      ),
                      const SizedBox(height: 30),
                      const _PhotoStudioDoor(),
                      const SizedBox(height: 30),
                      Text('Your fits', style: AppText.display(19)),
                      const SizedBox(height: 12),
                      if (lib.hasError && mine.isEmpty)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                "Couldn't load your fits.",
                                style: text,
                              ),
                            ),
                            PillButton(
                              'Try again',
                              onTap: () => ref.invalidate(libraryProvider),
                            ),
                          ],
                        )
                      else if (lib.hasValue && mine.isEmpty)
                        Text(
                          'Nothing saved yet. The fits you build and save '
                          'live here, and only you can see them until you say '
                          'so.',
                          style: text,
                        ),
                    ],
                  ),
                ),
                if (lib.isLoading && !lib.hasValue)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: const SliverToBoxAdapter(
                      child: ShimmerScope(
                        child: Row(
                          children: [
                            Expanded(
                              child: AspectRatio(
                                aspectRatio: 9 / 16,
                                child: Skeleton(radius: 18),
                              ),
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: AspectRatio(
                                aspectRatio: 9 / 16,
                                child: Skeleton(radius: 18),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (mine.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: StudioFitGrid(
                      fits: mine,
                      width: box.maxWidth - side * 2,
                    ),
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    // A tab root draws under the floating bar: clear it.
                    height: 28 + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The user's Studio fits as a lazy grid of canvases. Tap opens one.
class StudioFitGrid extends ConsumerWidget {
  const StudioFitGrid({super.key, required this.fits, required this.width});
  final List<UserFit> fits;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final columns = columnsFor(width, tile: 172);
    final tile = (width - 14 * (columns - 1)) / columns;
    final line = MediaQuery.textScalerOf(context).scale(19);
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 14,
        mainAxisSpacing: 18,
        mainAxisExtent: tile * 16 / 9 + 10 + line,
      ),
      itemCount: fits.length,
      itemBuilder: (context, i) => StudioFitTile(fit: fits[i]),
    );
  }
}

/// A Studio fit drawn as its canvas, with its name under it.
class StudioFitTile extends ConsumerWidget {
  const StudioFitTile({super.key, required this.fit});
  final UserFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(localStoreProvider);
    return Tap(
      onTap: () {
        ref.read(studioProvider.notifier).load(fit);
        context.push('/studio/builder');
      },
      scale: 0.97,
      semanticLabel:
          'Open ${fit.name}${fit.published ? ', on your profile' : ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: FitCanvas(
              worn: wornForFit(fit, store),
              placed: placementForFit(fit, store),
              stack: fit.stack,
              compact: true,
              radius: 18,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  fit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(14, weight: FontWeight.w700),
                ),
              ),
              if (fit.published)
                const Icon(
                  Icons.public_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The canvas on the table: the unsaved one, or a blank one to start on.
class _Bench extends StatelessWidget {
  const _Bench({
    required this.studio,
    required this.going,
    required this.onOpen,
    required this.onNew,
    required this.onWardrobe,
    required this.onSurprise,
  });
  final StudioState studio;
  final bool going;
  final VoidCallback onOpen;
  final VoidCallback onNew;
  final VoidCallback onWardrobe;
  final VoidCallback onSurprise;

  @override
  Widget build(BuildContext context) {
    Widget link(IconData icon, String label, VoidCallback go) => Tap(
      onTap: go,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.cream),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: AppText.manrope(14.5, weight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          SizedBox(
            width: (box.maxWidth * 0.46).clamp(120.0, 250.0),
            child: Tap(
              onTap: onOpen,
              scale: 0.98,
              semanticLabel: going
                  ? 'Carry on with your unsaved fit'
                  : 'Start a fit on a blank canvas',
              child: IgnorePointer(
                child: FitCanvas(
                  worn: studio.unsaved ? studio.worn : const {},
                  placed: studio.unsaved ? studio.placed : const {},
                  stack: studio.unsaved ? studio.stack : const [],
                  compact: going,
                  radius: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  going ? 'Where you left off' : 'Make a fit from scratch',
                  style: AppText.display(20, lineHeight: 25),
                ),
                const SizedBox(height: 14),
                PillButton(
                  going ? 'Carry on' : 'Start',
                  kind: PillKind.accent,
                  onTap: onOpen,
                ),
                const SizedBox(height: 10),
                if (going) link(Icons.add_rounded, 'New fit', onNew),
                link(Icons.checkroom_rounded, 'Use my clothes', onWardrobe),
                link(Icons.shuffle_rounded, 'Surprise me', onSurprise),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The way into the photo studio: one of its places, full width.
class _PhotoStudioDoor extends StatelessWidget {
  const _PhotoStudioDoor();

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () => context.push('/photoshoot'),
      scale: 0.985,
      semanticLabel: 'Photo studio. Your fits, shot somewhere good',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22 * context.palette.roundness),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 176),
          child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              Positioned.fill(
                child: DripImage(
                  sceneImage('neon-street')!,
                  alignment: const Alignment(0, 0.35),
                  logicalWidth: 720,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xD9080A12), Color(0x33080A12)],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Photo studio',
                      style: AppText.display(
                        21,
                        color: const Color(0xFFF1ECE0),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 250),
                      child: Text(
                        'You, in your fit, shot somewhere good. Ready to post.',
                        style: AppText.manrope(
                          14,
                          weight: FontWeight.w600,
                          lineHeight: 20,
                          color: const Color(0xFFF1ECE0),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
