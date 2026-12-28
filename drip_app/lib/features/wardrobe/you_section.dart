import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/tryon.dart';
import '../profile/page_kit.dart';
import '../tryon/tryon_queue.dart';

/// One picture of the user: their model from one side, or a finished try-on.
class _Shot {
  const _Shot(this.image, this.label, {this.job});
  final String image;
  final String label;
  final TryOnJob? job;
}

/// "You": the user's model, front, side and back when it has them, and every
/// fit they've been seen in so far. Swipe the big picture or tap a small one.
class YouSection extends ConsumerStatefulWidget {
  const YouSection({super.key, required this.height});

  /// The page's height, so the big picture leaves room for the strip.
  final double height;

  @override
  ConsumerState<YouSection> createState() => _YouSectionState();
}

class _YouSectionState extends ConsumerState<YouSection> {
  final _pages = PageController();
  int _at = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  static const _sides = ['Front', 'Side', 'Back'];

  @override
  Widget build(BuildContext context) {
    final load = ref.watch(userModelProvider);
    final queue = ref.watch(tryOnQueueProvider);
    final model = load.value;
    if (model == null && !load.hasError ||
        (!queue.hasValue && !queue.hasError)) {
      return ShimmerScope(child: Skeleton(height: _stage, radius: 24));
    }
    final views = model?.isReady ?? false
        ? model!.views.length > 1
              ? [
                  for (final (i, v) in model.views.take(3).indexed)
                    _Shot(v, _sides[i]),
                ]
              : [_Shot(model.imageUrl!, 'You')]
        : const <_Shot>[];
    final shots = [
      ...views,
      for (final j in queue.value?.ready ?? const <TryOnJob>[])
        _Shot(j.outputUrl!, j.title ?? 'You in this fit', job: j),
    ];
    final waiting = queue.value?.waiting.length ?? 0;

    if (shots.isEmpty) {
      if (load.hasError) {
        return _flush(
          Trouble(
            'Check your connection and give it another go.',
            onRetry: () {
              ref
                ..invalidate(userModelProvider)
                ..invalidate(tryOnQueueProvider);
            },
          ),
        );
      }
      return _flush(
        model!.isBuilding
            ? const Blank(
                title: 'Getting you ready',
                body:
                    'Drip is putting your picture together from your '
                    "photos. It'll be here shortly.",
              )
            : waiting > 0
            ? const Blank(
                title: 'Your first one is on its way',
                body: 'You can keep scrolling. It lands here when it is done.',
              )
            : Blank(
                title: model.status == 'failed'
                    ? "Those photos didn't work"
                    : 'See yourself in it',
                body: model.status == 'failed'
                    ? 'Try a full-length one, facing the camera, in good '
                          'light.'
                    : 'Add a photo or two of you, and every fit you try on '
                          'collects here.',
                action: model.status == 'failed'
                    ? 'Try other photos'
                    : 'Add my photos',
                onAction: () => context.push('/me/model'),
                secondary: 'Find a fit',
                onSecondary: () => context.go('/scroll'),
              ),
      );
    }

    final at = _at.clamp(0, shots.length - 1);
    final now = shots[at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SizedBox(
            height: _stage,
            // A tall picture stays tall on a wide screen.
            width: math.min(MediaQuery.sizeOf(context).width, _stage * 0.8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                24 * context.palette.roundness,
              ),
              child: PageView.builder(
                controller: _pages,
                itemCount: shots.length,
                onPageChanged: (i) {
                  Haptics.tick();
                  setState(() => _at = i);
                },
                itemBuilder: (context, i) => ColoredBox(
                  color: AppColors.surface,
                  child: DripImage(
                    shots[i].image,
                    // Feet in the frame matter more than the ceiling.
                    alignment: Alignment.bottomCenter,
                    logicalWidth: 520,
                    semanticLabel: shots[i].job == null
                        ? 'You, ${shots[i].label.toLowerCase()}'
                        : 'You in ${shots[i].label}',
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    now.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(19, weight: FontWeight.w800),
                  ),
                  Text(
                    now.job == null
                        ? 'Every try-on starts here'
                        : now.job!.isPhoto
                        ? 'From the photo studio'
                        : 'Tried on',
                    style: AppText.manrope(14, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            now.job == null
                ? PillButton('Change', onTap: () => context.push('/me/model'))
                : PillButton(
                    'Share',
                    kind: PillKind.solid,
                    onTap: () =>
                        context.push('/photoshoot/edit/${now.job!.id}'),
                  ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: shots.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => Semantics(
              selected: i == at,
              child: Tap(
                onTap: () => _pages.animateToPage(
                  i,
                  duration: Motion.dur(context, Motion.nav),
                  curve: Motion.out,
                ),
                semanticLabel: shots[i].label,
                child: AnimatedContainer(
                  duration: Motion.dur(context, Motion.quick),
                  width: 68,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      width: 2,
                      color: i == at ? AppColors.cream : AppColors.transparent,
                    ),
                  ),
                  child: FitPicture(
                    image: shots[i].image,
                    cover: true,
                    radius: 10,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        PillButton(
          'Take one to the photo studio',
          expand: true,
          icon: Icons.photo_camera_outlined,
          onTap: () => context.push(
            now.job == null || now.job!.isPhoto
                ? '/photoshoot'
                : '/photoshoot?look=${Uri.encodeComponent('gen:${now.job!.id}')}',
          ),
        ),
      ],
    );
  }

  double get _stage => (widget.height * 0.56).clamp(300.0, 720.0);

  /// Blank brings its own margin.
  Widget _flush(Widget child) =>
      Transform.translate(offset: const Offset(-kGutter, 0), child: child);
}
