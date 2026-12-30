import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import 'start_tryon.dart';
import 'tryon_queue.dart';
import 'tryon_words.dart';
import 'tryon_refusal.dart';
import 'tryon_tray.dart';

/// Every picture of the user in a fit, newest first, with what's still being
/// made at the top. Their model lives here too: see it, change it, delete it.
class TryOnsScreen extends ConsumerWidget {
  const TryOnsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(tryOnQueueProvider);
    return ShellPage(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 4, 6, 0),
            child: Align(alignment: Alignment.centerLeft, child: BackGlyph()),
          ),
          Expanded(
            child: queue.when(
              skipLoadingOnReload: true,
              loading: () => const _Loading(),
              error: (e, _) => ErrorState.from(
                e,
                onRetry: () => ref.invalidate(tryOnQueueProvider),
              ),
              data: (q) => _Body(queue: q),
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.queue});
  final TryOnQueue queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(userModelProvider).value ?? const UserModel();
    final line = allowanceLine(queue.allowance);
    final empty = queue.jobs.isEmpty && queue.held.isEmpty;
    final columns = (MediaQuery.sizeOf(context).width / 210).floor().clamp(
      2,
      5,
    );
    final tiles = <Widget>[
      for (final h in queue.held)
        _WaitingTile(
          key: ValueKey('held-${h.key}'),
          title: h.title,
          image: h.image,
          status: 'After your model',
          onCancel: () => ref.read(tryOnQueueProvider.notifier).letGo(h),
        ),
      for (final j in queue.jobs)
        if (j.isReady)
          _ReadyTile(key: ValueKey(j.id), job: j)
        else if (!j.isFinished)
          _WaitingTile(
            key: ValueKey(j.id),
            title: j.title,
            image: j.outfitImage,
            status: j.status == TryOnStatus.running
                ? 'Dressing you'
                : 'Next up',
            onCancel: () => _cancel(context, ref, j),
          )
        else
          _FailedTile(key: ValueKey(j.id), job: j),
    ];
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 600) {
          ref.read(tryOnQueueProvider.notifier).loadMore();
        }
        return false;
      },
      child: RefreshIndicator(
        color: context.palette.accent,
        backgroundColor: AppColors.surface,
        onRefresh: () async {
          ref.invalidate(userModelProvider);
          try {
            await ref.read(tryOnQueueProvider.notifier).refresh();
          } on ApiException catch (e) {
            if (context.mounted) showDripToast(context, e.friendly);
          }
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Your try-ons',
                        style: AppText.display(28, lineHeight: 32),
                      ),
                    ),
                    if (line != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        line,
                        style: AppText.manrope(
                          14,
                          color: AppColors.muted,
                          lineHeight: 20,
                        ),
                      ),
                    ],
                    if (model.isReady ||
                        model.isBuilding ||
                        model.photoCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: _ModelRow(model: model),
                      ),
                  ],
                ),
              ),
            ),
            if (empty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Empty(hasModel: model.isReady),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 3 / 4,
                  ),
                  itemCount: tiles.length,
                  itemBuilder: (_, i) => tiles[i],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, TryOnJob j) async {
    try {
      await ref.read(tryOnQueueProvider.notifier).remove(j.id);
      if (context.mounted) {
        showDripToast(context, 'Cancelled. Your try-on is back.');
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        showDripToast(context, couldNotRemove(e.code, e.friendly));
      }
    }
  }
}

/// The user's model: the picture every fit is put on.
class _ModelRow extends ConsumerWidget {
  const _ModelRow({required this.model});
  final UserModel model;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await showDripConfirm(
      context,
      title: 'Delete your model?',
      message:
          'Your photo and your model are deleted from Drip for good. The '
          'pictures below stay until you delete them.',
      confirmLabel: 'Delete',
      cancelLabel: 'Keep it',
      destructive: true,
    );
    if (!yes) return;
    try {
      await ref.read(tryOnRepositoryProvider).deleteModel();
      ref
        ..invalidate(userModelProvider)
        ..invalidate(accountProvider);
      if (context.mounted) {
        showDripToast(context, 'Your photo and model are gone.');
      }
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final status = switch (model.status) {
      'ready' => 'This is who we dress.',
      'building' => 'Being built. Keep scrolling, we will say when.',
      'failed' => whyNot(model.errorCode).$1,
      _ => 'Your photo is in. The model comes with your next try-on.',
    };
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16 * p.roundness),
          child: SizedBox(
            width: 84,
            height: 112,
            child: ColoredBox(
              color: AppColors.elevated,
              child: model.imageUrl == null
                  ? Icon(
                      Icons.accessibility_new_rounded,
                      size: 44,
                      color: AppColors.cream.withValues(alpha: 0.35),
                    )
                  : DripImage(
                      model.imageUrl!,
                      logicalWidth: 84,
                      alignment: Alignment.topCenter,
                      semanticLabel: 'Your model',
                    ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your model',
                style: AppText.manrope(17, weight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: AppText.manrope(
                  13,
                  color: AppColors.muted,
                  lineHeight: 19,
                ),
              ),
              Wrap(
                spacing: 18,
                children: [
                  TextAction(
                    'Change photo',
                    padding: EdgeInsets.zero,
                    onTap: () => changeTryOnPhoto(context, ref),
                  ),
                  TextAction(
                    'Delete',
                    padding: EdgeInsets.zero,
                    color: AppColors.cream.withValues(alpha: 0.75),
                    onTap: () => _delete(context, ref),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.onTap, this.label});
  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final tile = ClipRRect(
      borderRadius: BorderRadius.circular(18 * context.palette.roundness),
      child: ColoredBox(color: AppColors.elevated, child: child),
    );
    return onTap == null
        ? tile
        : Tap(onTap: onTap, semanticLabel: label, scale: 0.98, child: tile);
  }
}

class _ReadyTile extends StatelessWidget {
  const _ReadyTile({super.key, required this.job});
  final TryOnJob job;

  @override
  Widget build(BuildContext context) {
    return _Tile(
      onTap: () => context.push('/tryons/${job.id}'),
      label: 'You in ${job.title ?? 'a fit'}. Open it',
      child: LayoutBuilder(
        builder: (context, box) => DripImage(
          job.outputUrl!,
          logicalWidth: box.maxWidth,
          alignment: Alignment.topCenter,
        ),
      ),
    );
  }
}

/// A flat-lay, dimmed, with what's happening to it along the foot.
class _Dimmed extends StatelessWidget {
  const _Dimmed({required this.image, required this.foot});
  final String? image;
  final Widget foot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image != null && image!.isNotEmpty)
          Opacity(
            opacity: 0.4,
            child: DripImage(image!, logicalWidth: 200, backdrop: false),
          ),
        Align(
          alignment: Alignment.bottomLeft,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  context.palette.ground.withValues(alpha: 0.9),
                  context.palette.ground.withValues(alpha: 0),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 28, 14, 6),
              // A tile is only so tall, whatever the text size.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.15,
                child: foot,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WaitingTile extends StatelessWidget {
  const _WaitingTile({
    super.key,
    required this.title,
    required this.image,
    required this.status,
    required this.onCancel,
  });
  final String? title;
  final String? image;
  final String status;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return _Tile(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Dimmed(
            image: image,
            foot: SizedBox(
              width: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(15, weight: FontWeight.w800),
                  ),
                  if (title != null)
                    Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.manrope(
                        12,
                        color: AppColors.cream.withValues(alpha: 0.8),
                      ),
                    ),
                  TextAction(
                    'Cancel',
                    padding: EdgeInsets.zero,
                    onTap: onCancel,
                  ),
                ],
              ),
            ),
          ),
          const Positioned(left: 0, right: 0, bottom: 0, child: WorkingLine()),
        ],
      ),
    );
  }
}

class _FailedTile extends ConsumerWidget {
  const _FailedTile({super.key, required this.job});
  final TryOnJob job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final again = requestFor(job);
    final (why, fix) = whyNot(job.errorCode);
    void remove() =>
        ref.read(tryOnQueueProvider.notifier).remove(job.id).ignore();
    return _Tile(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Dimmed(
            image: job.outfitImage,
            foot: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Didn't work",
                  style: AppText.manrope(15, weight: FontWeight.w800),
                ),
                Flexible(
                  child: Text(
                    '$why Your try-on came back.',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(
                      12,
                      color: AppColors.cream.withValues(alpha: 0.8),
                    ),
                  ),
                ),
                if (fix == TryOnFix.newPhoto)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextAction(
                      'New photo',
                      padding: EdgeInsets.zero,
                      onTap: () => changeTryOnPhoto(context, ref),
                    ),
                  )
                else if (again != null && fix == TryOnFix.again)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextAction(
                      'Try again',
                      padding: EdgeInsets.zero,
                      onTap: () {
                        remove();
                        startTryOn(context, ref, again);
                      },
                    ),
                  )
                else
                  const SizedBox(height: 8),
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              onPressed: remove,
              tooltip: 'Remove',
              iconSize: 20,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              color: AppColors.cream,
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.hasModel});
  final bool hasModel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasModel ? 'Your model has nothing on yet.' : 'Nothing here yet.',
            style: AppText.display(22, lineHeight: 28),
          ),
          const SizedBox(height: 10),
          Text(
            'Tap Try on under any fit, or any single piece, and the picture '
            'lands here.',
            style: AppText.manrope(15, color: AppColors.muted, lineHeight: 23),
          ),
          const SizedBox(height: 22),
          AppButton(
            label: 'Find a fit',
            caps: false,
            onPressed: () {
              TabDirection.value = 1;
              context.go('/scroll');
            },
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Skeleton(width: 200, height: 28, radius: 8),
            const SizedBox(height: 12),
            const Skeleton(width: 240, height: 14, radius: 7),
            const SizedBox(height: 26),
            Expanded(
              child: GridView.count(
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 3 / 4,
                children: const [
                  Skeleton(radius: 18),
                  Skeleton(radius: 18),
                  Skeleton(radius: 18),
                  Skeleton(radius: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
