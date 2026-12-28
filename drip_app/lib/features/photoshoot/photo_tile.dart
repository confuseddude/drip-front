import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../profile/page_kit.dart';
import '../tryon/tryon_queue.dart';
import 'scenes.dart';

/// Pictures of the user, waiting ones included, as a lazy grid. Tap a
/// finished one to edit it, hold any to delete it.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({super.key, required this.jobs, required this.width});
  final List<TryOnJob> jobs;
  final double width;

  @override
  Widget build(BuildContext context) {
    final columns = columnsFor(width, tile: 172);
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 3 / 4,
      ),
      itemCount: jobs.length,
      itemBuilder: (context, i) =>
          PhotoTile(jobs[i], key: ValueKey(jobs[i].id)),
    );
  }
}

/// A failed picture's reason, and that it didn't cost anything.
String whyItFailed(String? code) => switch (code) {
  'photo_no_person' => "We couldn't find you in your photo. Try another one",
  'photo_many_people' => 'Your photo needs to be just you',
  'photo_not_adult' => 'Try-ons are for adults only',
  'photo_not_dressed' => 'Use a photo where you have clothes on',
  'not_everyday_wear' => "This one can't be worn in a picture",
  _ => "It didn't use up a try-on",
};

class PhotoTile extends ConsumerWidget {
  const PhotoTile(this.job, {super.key});
  final TryOnJob job;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final sure = await showDripConfirm(
      context,
      title: 'Delete this picture?',
      message:
          "It goes for good. Save it to your phone first if you'd like "
          'to keep it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    try {
      await ref.read(tryOnQueueProvider.notifier).remove(job.id);
      if (context.mounted) showDripToast(context, 'Deleted');
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = job.title ?? 'Your picture';
    if (job.isReady) {
      return GestureDetector(
        onLongPress: () => _delete(context, ref),
        child: Tap(
          onTap: () => context.push('/photoshoot/edit/${job.id}'),
          scale: 0.98,
          semanticLabel: '$title. Tap to edit and share',
          child: FitPicture(image: job.outputUrl!, cover: true, radius: 16),
        ),
      );
    }
    final failed = job.isFinished;
    final behind = sceneImage(job.sceneId);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16 * context.palette.roundness),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: AppColors.surface),
          if (behind != null)
            Opacity(
              opacity: failed ? 0.15 : 0.4,
              child: DripImage(behind, logicalWidth: 220),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!failed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.cream,
                        // Still when motion is off.
                        value: MediaQuery.disableAnimationsOf(context)
                            ? 0.3
                            : null,
                      ),
                    ),
                  ),
                Text(
                  failed
                      ? "Didn't come out"
                      : (job.position ?? 0) > 1
                      ? 'Number ${job.position} in line'
                      : 'Being made',
                  style: AppText.manrope(15, weight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  failed
                      ? whyItFailed(job.errorCode)
                      : (job.position ?? 0) > 1
                      ? title
                      : 'About half a minute',
                  maxLines: failed ? 4 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(
                    13,
                    color: AppColors.cream.withValues(alpha: 0.78),
                    lineHeight: 18,
                  ),
                ),
              ],
            ),
          ),
          if (failed)
            Positioned(
              right: 0,
              top: 0,
              child: IconAction(
                Icons.close_rounded,
                label: 'Remove it',
                onTap: () async {
                  try {
                    await ref.read(tryOnQueueProvider.notifier).remove(job.id);
                  } on ApiException catch (e) {
                    if (context.mounted) showDripToast(context, e.friendly);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}
