import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../share/share_link.dart';
import 'keep_picture.dart';
import 'tryon_queue.dart';
import 'tryon_refusal.dart';
import 'tryon_words.dart';

/// One picture of the user in a fit, full screen: pinch in, swipe to the
/// others, and save, share, restage or delete it.
class TryOnViewScreen extends ConsumerStatefulWidget {
  const TryOnViewScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<TryOnViewScreen> createState() => _TryOnViewScreenState();
}

class _TryOnViewScreenState extends ConsumerState<TryOnViewScreen> {
  PageController? _pages;
  late String _id = widget.id;
  bool _busy = false;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/tryons');

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    await job();
    if (mounted) setState(() => _busy = false);
  }

  /// The same picture somewhere new: the photo studio, which comes with a
  /// plan. Said here, before they pick a scene they can't have.
  void _restage(TryOnJob j) {
    final plan = ref.read(accountProvider).value?.planId;
    if (plan == 'free') {
      showTryOnRefusal(
        context,
        ProviderScope.containerOf(context),
        const ApiException(403, 'Plan required', code: 'plan_required'),
      );
      return;
    }
    context.push('/photoshoot?gen=${j.id}');
  }

  Future<void> _delete(TryOnJob j) async {
    final yes = await showDripConfirm(
      context,
      title: 'Delete this picture?',
      message: "It's gone from Drip for good. Saved copies on your phone stay.",
      confirmLabel: 'Delete',
      cancelLabel: 'Keep it',
      destructive: true,
    );
    if (!yes || !mounted) return;
    await _run(() async {
      final ready = ref.read(tryOnQueueProvider).value?.ready ?? const [];
      final at = ready.indexWhere((r) => r.id == j.id);
      try {
        await ref.read(tryOnQueueProvider.notifier).remove(j.id);
        if (!mounted) return;
        if (ready.length <= 1) {
          _leave();
        } else {
          final next = at + 1 < ready.length ? ready[at + 1] : ready[at - 1];
          setState(() => _id = next.id);
        }
      } on ApiException catch (e) {
        if (mounted) {
          showDripToast(context, couldNotRemove(e.code, e.friendly));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(tryOnQueueProvider);
    final ready = queue.value?.ready ?? const <TryOnJob>[];
    final at = ready.indexWhere((j) => j.id == _id);
    final p = context.palette;
    if (at < 0) {
      return Scaffold(
        backgroundColor: p.ground,
        body: SafeArea(
          child: queue.isLoading
              ? const LoadingState(label: 'Finding your picture')
              : EmptyState(
                  title: "It isn't here any more",
                  message: 'That picture was deleted, or is still being made.',
                  actionLabel: 'Your try-ons',
                  onAction: () => context.go('/tryons'),
                ),
        ),
      );
    }
    final job = ready[at];
    final pages = _pages ??= PageController(initialPage: at);
    // A deleted picture moves the ones after it up a place.
    if (pages.hasClients && (pages.page ?? at).round() != at) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pages.hasClients) pages.jumpToPage(at);
      });
    }
    return Scaffold(
      backgroundColor: p.ground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: pages,
                  itemCount: ready.length,
                  onPageChanged: (i) => setState(() => _id = ready[i].id),
                  itemBuilder: (context, i) => _Picture(job: ready[i]),
                ),
              ),
              _Foot(
                job: job,
                busy: _busy,
                onSave: () => _run(() => savePicture(context, job.outputUrl!)),
                onShare: () => _run(
                  () => sharePicture(
                    context,
                    job.outputUrl!,
                    text: job.fitId == null
                        ? null
                        : 'Me in ${job.title ?? 'this fit'}. Shop it: '
                              '${fitLink(job.fitId!)}',
                  ),
                ),
                onRestage: () => _restage(job),
                onDelete: () => _delete(job),
              ),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.ground.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: BackGlyph(onTap: _leave),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.job});
  final TryOnJob job;

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      maxScale: 3,
      // One finger swipes between pictures until it's zoomed in.
      panEnabled: false,
      child: SizedBox.expand(
        child: DripImage(
          job.outputUrl!,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          semanticLabel: 'You in ${job.title ?? 'a fit'}',
        ),
      ),
    );
  }
}

class _Foot extends StatelessWidget {
  const _Foot({
    required this.job,
    required this.busy,
    required this.onSave,
    required this.onShare,
    required this.onRestage,
    required this.onDelete,
  });
  final TryOnJob job;
  final bool busy;
  final VoidCallback onSave;
  final VoidCallback onShare;
  final VoidCallback onRestage;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (job.title != null)
              Text(
                job.title!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.display(20, lineHeight: 25),
              ),
            if (job.fitId != null)
              TextAction(
                'Shop this fit',
                padding: EdgeInsets.zero,
                onTap: () => context.push('/outfit/${job.fitId}'),
              )
            else
              const SizedBox(height: 14),
            AnimatedOpacity(
              opacity: busy ? 0.45 : 1,
              duration: Motion.dur(context, Motion.quick),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (icon, label, act) in [
                    (Icons.file_download_outlined, 'Save', onSave),
                    (Icons.ios_share_rounded, 'Share', onShare),
                    (Icons.photo_camera_back_outlined, 'New scene', onRestage),
                    (Icons.delete_outline_rounded, 'Delete', onDelete),
                  ])
                    Expanded(
                      child: Tap(
                        onTap: busy ? null : act,
                        scale: 0.94,
                        semanticLabel: label,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              Icon(icon, size: 25, color: AppColors.cream),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.manrope(
                                  12.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
