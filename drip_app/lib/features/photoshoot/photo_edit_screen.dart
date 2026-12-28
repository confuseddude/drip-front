import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/tryon.dart';
import '../profile/page_kit.dart';
import '../tryon/tryon_queue.dart';
import 'photo_edits.dart';
import 'picture_out.dart';

/// One picture, made ready to post: cut to a post, a square or a story, a
/// few honest edits, then into the phone's gallery or another app. Nothing
/// here leaves the phone until the user shares it.
class PhotoEditScreen extends ConsumerWidget {
  const PhotoEditScreen({super.key, required this.jobId});
  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(tryOnQueueProvider);
    TryOnJob? job;
    for (final j in queue.value?.jobs ?? const <TryOnJob>[]) {
      if (j.id == jobId) job = j;
    }
    return Scaffold(
      backgroundColor: context.palette.ground,
      body: SafeArea(
        child: job != null && job.isReady
            ? _Editor(key: ValueKey(job.id), job: job)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PageHead('Your picture', back: true),
                  if (queue.isLoading && !queue.hasValue)
                    Expanded(
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: context.palette.accent,
                        ),
                      ),
                    )
                  else if (queue.hasError && !queue.hasValue)
                    Trouble(
                      'Check your connection and give it another go.',
                      onRetry: () => ref.invalidate(tryOnQueueProvider),
                    )
                  else if (job != null && !job.isFinished)
                    const Blank(
                      title: 'Still being made',
                      body: "It'll be here to edit as soon as it's done.",
                    )
                  else
                    const Blank(
                      title: "This picture's gone",
                      body: 'It may have been deleted.',
                    ),
                ],
              ),
      ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({super.key, required this.job});
  final TryOnJob job;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  PhotoEdits _edits = const PhotoEdits();
  String _tool = photoTools.first.id;
  ui.Image? _photo;
  ui.Image? _grain;
  bool _failed = false;
  bool _original = false;
  String? _busy;

  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (info, _) {
      if (!mounted) return info.dispose();
      setState(() {
        _photo?.dispose();
        _photo = info.image.clone();
        _failed = false;
      });
      info.dispose();
    },
    onError: (_, _) {
      if (mounted) setState(() => _failed = true);
    },
  );

  @override
  void initState() {
    super.initState();
    filmGrain().then((g) {
      if (mounted) {
        setState(() => _grain = g);
      } else {
        g.dispose();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream == null) _load();
  }

  @override
  void didUpdateWidget(_Editor old) {
    super.didUpdateWidget(old);
    if (_photo == null && old.job.outputUrl != widget.job.outputUrl) _load();
  }

  void _load() {
    _stream?.removeListener(_listener);
    _stream = dripImageProvider(
      widget.job.outputUrl!,
    ).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _photo?.dispose();
    _grain?.dispose();
    super.dispose();
  }

  /// The link lasts an hour: ask for a fresh one, then load it.
  Future<void> _again() async {
    setState(() => _failed = false);
    try {
      await ref.read(tryOnQueueProvider.notifier).refresh();
    } catch (_) {
      // Load what there is.
    }
    if (mounted) _load();
  }

  Future<void> _out({required bool share}) async {
    final photo = _photo;
    if (photo == null || _busy != null) return;
    Haptics.commit();
    setState(() => _busy = share ? 'share' : 'save');
    final out = ref.read(pictureOutProvider);
    final origin = shareOrigin(context);
    final name = 'drip-${widget.job.id}-${_edits.shape.name}';
    await pictureOut(context, () async {
      final png = await renderPhoto(photo, _edits, _grain);
      await (share
          ? out.share(png, name: name, origin: origin)
          : out.save(png, name: name));
    }, done: share ? null : 'Saved to your photos');
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final tool = photoTools.firstWhere((t) => t.id == _tool);
    final shown = _original
        ? PhotoEdits(shape: _edits.shape, zoom: _edits.zoom, pan: _edits.pan)
        : _edits;

    final stage = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Center(
        child: AnimatedSize(
          duration: Motion.dur(context, Motion.nav),
          curve: Motion.out,
          child: AspectRatio(
            aspectRatio: _edits.shape.aspect,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: _failed
                  ? ColoredBox(
                      color: AppColors.surface,
                      child: SingleChildScrollView(
                        child: Blank(
                          title: "Couldn't open it",
                          body: 'Check your connection and try again.',
                          action: 'Try again',
                          onAction: _again,
                        ),
                      ),
                    )
                  : photo == null
                  ? ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: context.palette.accent,
                        ),
                      ),
                    )
                  : _Frame(
                      photo: photo,
                      grain: _grain,
                      shown: shown,
                      edits: _edits,
                      onEdit: (e) => setState(() => _edits = e),
                      onOriginal: (v) => setState(() => _original = v),
                    ),
            ),
          ),
        ),
      ),
    );

    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PillRow(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final s in PhotoShape.values)
              ChoicePill(
                '${s.label}  ${s.ratio}',
                selected: s == _edits.shape,
                onTap: () =>
                    setState(() => _edits = _edits.copyWith(shape: s)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final t in photoTools)
              Expanded(
                child: _ToolButton(
                  tool: t,
                  selected: t.id == _tool,
                  touched: _edits[t.id] != 0,
                  onTap: () {
                    Haptics.tick();
                    setState(() => _tool = t.id);
                  },
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: tool.oneWay
                  ? context.palette.accent
                  : AppColors.elevated,
              inactiveTrackColor: AppColors.elevated,
              thumbColor: AppColors.cream,
              overlayColor: AppColors.cream.withValues(alpha: 0.12),
            ),
            child: Slider(
              value: _edits[_tool],
              min: tool.oneWay ? 0 : -1,
              label: tool.label,
              semanticFormatterCallback: (v) =>
                  '${tool.label} ${(v * 100).round()}',
              onChanged: (v) => setState(
                // The middle is easy to land on again.
                () => _edits = _edits.set(_tool, v.abs() < 0.04 ? 0 : v),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: PillButton(
                  'Save',
                  expand: true,
                  busy: _busy == 'save',
                  onTap: photo == null ? null : () => _out(share: false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PillButton(
                  'Share',
                  kind: PillKind.accent,
                  expand: true,
                  busy: _busy == 'share',
                  onTap: photo == null ? null : () => _out(share: true),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      children: [
        PageHead(
          'Edit',
          back: true,
          actions: [
            IconAction(
              Icons.restart_alt_rounded,
              label: 'Undo every edit',
              onTap: _edits.untouched
                  ? null
                  : () => setState(
                      () => _edits = PhotoEdits(shape: _edits.shape),
                    ),
            ),
          ],
        ),
        Expanded(child: stage),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kReadable),
          child: controls,
        ),
      ],
    );
  }
}

/// The picture in its frame. Pinch and drag to reframe it, hold to see it
/// without the edits.
class _Frame extends StatefulWidget {
  const _Frame({
    required this.photo,
    required this.grain,
    required this.shown,
    required this.edits,
    required this.onEdit,
    required this.onOriginal,
  });
  final ui.Image photo;
  final ui.Image? grain;
  final PhotoEdits shown;
  final PhotoEdits edits;
  final ValueChanged<PhotoEdits> onEdit;
  final ValueChanged<bool> onOriginal;

  @override
  State<_Frame> createState() => _FrameState();
}

class _FrameState extends State<_Frame> {
  double _from = 1;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onLongPressStart: (_) => widget.onOriginal(true),
        onLongPressEnd: (_) => widget.onOriginal(false),
        onLongPressCancel: () => widget.onOriginal(false),
        onDoubleTap: () =>
            widget.onEdit(widget.edits.copyWith(zoom: 1, pan: Offset.zero)),
        onScaleStart: (_) => _from = widget.edits.zoom,
        onScaleUpdate: (d) {
          final e = widget.edits;
          final zoom = (_from * d.scale).clamp(1.0, PhotoEdits.maxZoom);
          final w = widget.photo.width.toDouble();
          final h = widget.photo.height.toDouble();
          final crop = e.copyWith(zoom: zoom).crop(w, h);
          // A finger's width on the glass is that much of the picture.
          final per = crop.width / box.maxWidth;
          double moved(double now, double by, double spare) => spare < 0.5
              ? 0
              : (now - by * per / (spare / 2)).clamp(-1.0, 1.0);
          widget.onEdit(
            e.copyWith(
              zoom: zoom,
              pan: Offset(
                moved(e.pan.dx, d.focalPointDelta.dx, w - crop.width),
                moved(e.pan.dy, d.focalPointDelta.dy, h - crop.height),
              ),
            ),
          );
        },
        child: Semantics(
          image: true,
          label: 'Your picture. Pinch to reframe, hold to see it unedited.',
          child: CustomPaint(
            size: Size.infinite,
            painter: _PhotoPainter(widget.photo, widget.shown, widget.grain),
          ),
        ),
      ),
    );
  }
}

class _PhotoPainter extends CustomPainter {
  const _PhotoPainter(this.photo, this.edits, this.grain);
  final ui.Image photo;
  final PhotoEdits edits;
  final ui.Image? grain;

  @override
  void paint(Canvas canvas, Size size) =>
      paintPhoto(canvas, size, photo, edits, grain);

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      old.photo != photo || old.edits != edits || old.grain != grain;
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.selected,
    required this.touched,
    required this.onTap,
  });
  final PhotoTool tool;
  final bool selected;
  final bool touched;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? AppColors.cream : AppColors.muted;
    return Semantics(
      selected: selected,
      child: Tap(
        onTap: onTap,
        semanticLabel: '${tool.label}${touched ? ', changed' : ''}',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                tool.icon,
                size: 22,
                color: touched ? context.palette.accent : ink,
              ),
              const SizedBox(height: 5),
              Text(
                tool.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.manrope(
                  13,
                  weight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
