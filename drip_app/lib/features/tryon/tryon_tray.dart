import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/tryon.dart';
import '../../routing/app_router.dart';
import 'start_tryon.dart';
import 'tryon_queue.dart';
import 'tryon_words.dart';

/// What the tray is saying.
@immutable
class TrayLine {
  const TrayLine({
    required this.title,
    this.detail,
    this.image,
    this.job,
    this.busy = false,
    this.failed = false,
  });

  /// "Putting you in Olive cargos".
  final String title;
  final String? detail;
  final String? image;

  /// The finished picture it's about.
  final TryOnJob? job;
  final bool busy;
  final bool failed;
}

/// Pictures that finished while the user was looking elsewhere, newest last.
/// Each is said once, then let go.
class TryOnNews extends Notifier<List<TryOnJob>> {
  static const sayFor = Duration(seconds: 7);
  Timer? _timer;

  @override
  List<TryOnJob> build() {
    ref
      ..onDispose(() => _timer?.cancel())
      ..listen(tryOnQueueProvider, (was, now) {
        final before = {for (final j in was?.value?.waiting ?? const []) j.id};
        final fresh = [
          for (final j in now.value?.jobs ?? const <TryOnJob>[])
            if (before.contains(j.id) && j.isFinished) j,
        ];
        if (fresh.isEmpty) return;
        Haptics.commit();
        state = [...state, ...fresh.reversed];
        _tick();
      });
    return const [];
  }

  void _tick() {
    if (_timer?.isActive ?? false) return;
    _timer = Timer(sayFor, () {
      dismiss();
      if (state.isNotEmpty) _tick();
    });
  }

  void dismiss() {
    if (state.isNotEmpty) state = state.sublist(1);
    _timer?.cancel();
    _timer = null;
    if (state.isNotEmpty) _tick();
  }
}

final tryOnNewsProvider = NotifierProvider<TryOnNews, List<TryOnJob>>(
  TryOnNews.new,
);

String _named(String? title) =>
    title == null || title.trim().isEmpty ? 'your fit' : title.trim();

/// The tray's line, or null when there's nothing to say.
final trayLineProvider = Provider<TrayLine?>((ref) {
  final news = ref.watch(tryOnNewsProvider);
  final queue = ref.watch(tryOnQueueProvider).value;
  if (news.isNotEmpty) {
    final j = news.first;
    if (j.isReady) {
      final title = _named(j.title);
      return TrayLine(
        title: "You're in",
        detail: title[0].toUpperCase() + title.substring(1),
        image: j.outputUrl,
        job: j,
      );
    }
    return TrayLine(
      title: "Couldn't make ${_named(j.title)}",
      detail: '${whyNot(j.errorCode).$1} Your try-on is back.',
      image: j.outfitImage,
      job: j,
      failed: true,
    );
  }
  if (queue == null || !queue.busy) return null;
  final waiting = queue.waiting;
  if (waiting.isEmpty) {
    return TrayLine(
      title: 'Building your model',
      detail: 'Then ${_named(queue.held.first.title)}. Keep scrolling.',
      image: queue.held.first.image,
      busy: true,
    );
  }
  final next = waiting.last; // The queue is newest first.
  final more = waiting.length - 1 + queue.held.length;
  return TrayLine(
    title: 'Putting you in ${_named(next.title)}',
    detail: more == 0
        ? '$aboutHowLong. Keep scrolling.'
        : '$aboutHowLong, then $more more.',
    image: next.outfitImage,
    busy: true,
  );
});

/// Whether the tray takes up room above the navigation.
final trayShownProvider = Provider<bool>(
  (ref) => ref.watch(trayLineProvider.select((l) => l != null)),
);

/// A slim bar resting on the navigation while pictures of the user are being
/// made. It never blocks anything: the user keeps scrolling and adds more.
class TryOnTray extends ConsumerWidget {
  const TryOnTray({super.key});

  static const height = 56.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final line = ref.watch(trayLineProvider);
    return AnimatedSwitcher(
      duration: Motion.dur(context, Motion.content),
      reverseDuration: Motion.dur(context, Motion.quick),
      switchInCurve: Motion.out,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(a),
          child: child,
        ),
      ),
      child: line == null
          ? const SizedBox(width: double.infinity)
          : _Bar(
              key: ValueKey(line.job?.id ?? 'busy'),
              line: line,
              onTap: () => _open(ref, line),
              onRetry:
                  line.failed && whyNot(line.job!.errorCode).$2 != TryOnFix.none
                  ? () => _retry(context, ref, line)
                  : null,
            ),
    );
  }

  void _open(WidgetRef ref, TrayLine line) {
    final router = ref.read(routerProvider);
    if (line.job?.isReady ?? false) {
      ref.read(tryOnNewsProvider.notifier).dismiss();
      router.push('/tryons/${line.job!.id}');
    } else {
      router.push('/tryons');
    }
  }

  void _retry(BuildContext context, WidgetRef ref, TrayLine line) {
    ref.read(tryOnNewsProvider.notifier).dismiss();
    if (whyNot(line.job!.errorCode).$2 == TryOnFix.newPhoto) {
      changeTryOnPhoto(context, ref);
      return;
    }
    final request = requestFor(line.job!);
    if (request != null) startTryOn(context, ref, request);
  }
}

/// The same try-on again. Null for one made from another picture.
TryOnRequest? requestFor(TryOnJob j) => j.fitId != null
    ? TryOnRequest.fit(
        j.fitId!,
        title: j.title,
        image: j.outfitImage,
        sceneId: j.sceneId,
      )
    : j.userFitId != null
    ? TryOnRequest.userFit(
        j.userFitId!,
        title: j.title,
        image: j.outfitImage,
        sceneId: j.sceneId,
      )
    : j.garmentIds.isEmpty
    ? null
    : TryOnRequest.pieces(
        j.garmentIds,
        title: j.title,
        image: j.outfitImage,
        sceneId: j.sceneId,
      );

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.line,
    required this.onTap,
    required this.onRetry,
  });
  final TrayLine line;
  final VoidCallback onTap;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ready = line.job?.isReady ?? false;
    final action = ready
        ? 'See it'
        : onRetry == null
        ? null
        : whyNot(line.job?.errorCode).$2 == TryOnFix.newPhoto
        ? 'New photo'
        : 'Try again';
    final radius = 18 * p.roundness;
    return Semantics(
      liveRegion: ready || line.failed,
      child: Tap(
        onTap: onRetry ?? onTap,
        semanticLabel: [
          line.title,
          if (line.detail != null) line.detail,
          action ?? 'Open your try-ons',
        ].join('. '),
        scale: 0.985,
        child: ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Container(
              height: TryOnTray.height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(radius),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(radius - 6),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: ColoredBox(
                              color: AppColors.surface,
                              child: line.image == null || line.image!.isEmpty
                                  ? Icon(
                                      Icons.checkroom_rounded,
                                      size: 22,
                                      color: AppColors.cream.withValues(
                                        alpha: 0.7,
                                      ),
                                    )
                                  : DripImage(
                                      line.image!,
                                      logicalWidth: 44,
                                      alignment: Alignment.topCenter,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.manrope(
                                  14,
                                  weight: FontWeight.w800,
                                ),
                              ),
                              if (line.detail != null)
                                Text(
                                  line.detail!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.manrope(
                                    12,
                                    color: AppColors.cream.withValues(
                                      alpha: 0.72,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (action != null)
                          Container(
                            height: 36,
                            margin: const EdgeInsets.only(left: 10, right: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              borderRadius: BorderRadius.circular(
                                12 * p.roundness,
                              ),
                            ),
                            child: Text(
                              action,
                              style: AppText.manrope(
                                13,
                                weight: FontWeight.w800,
                                color: AppColors.base,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.cream.withValues(alpha: 0.6),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (line.busy)
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: WorkingLine(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin line that says "still going": no made-up percentages.
class WorkingLine extends StatefulWidget {
  const WorkingLine({super.key, this.height = 2});
  final double height;

  @override
  State<WorkingLine> createState() => _WorkingLineState();
}

class _WorkingLineState extends State<WorkingLine>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c
        ..stop()
        ..value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.palette.accent;
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        child: CustomPaint(painter: _LinePainter(_c, color)),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = Curves.easeInOut.transform(t.value);
    final w = size.width * 0.36;
    final left = -w + (size.width + w) * x;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Rect.fromLTWH(left, 0, w, size.height),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.color != color;
}
