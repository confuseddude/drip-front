import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/providers.dart';

/// Picks the reference from the phone's photos. Tests replace it.
final referencePickerProvider = Provider<Future<XFile?> Function()>(
  (ref) =>
      () => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        maxHeight: 1400,
        imageQuality: 88,
      ),
);

/// The picture pinned beside the canvas while building: a look to work from.
/// It's a file on this phone and is never uploaded.
class ReferenceController extends Notifier<String?> {
  @override
  String? build() {
    final path = ref.watch(localStoreProvider).referencePath;
    if (path == null) return null;
    // The phone may have cleared it.
    if (path.startsWith('assets/')) return path;
    return File(path).existsSync() ? path : null;
  }

  Future<void> pin(String picked) async {
    final old = state;
    var path = picked;
    if (!picked.startsWith('assets/')) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final ext = picked.split('.').last;
        final name =
            'reference-${DateTime.now().millisecondsSinceEpoch}'
            '.${ext.length <= 4 ? ext : 'jpg'}';
        path = (await File(picked).copy('${dir.path}/$name')).path;
      } catch (_) {
        // No folder of its own: use it where it is for this session.
      }
    }
    await ref.read(localStoreProvider).setReferencePath(path);
    if (ref.mounted) state = path;
    if (old != path) _forget(old);
  }

  Future<void> unpin() async {
    final old = state;
    state = null;
    await ref.read(localStoreProvider).setReferencePath(null);
    _forget(old);
  }

  /// Only ever removes the copy this made.
  void _forget(String? path) {
    if (path == null || !path.contains('reference-')) return;
    File(path).delete().ignore();
  }
}

final referenceProvider = NotifierProvider<ReferenceController, String?>(
  ReferenceController.new,
);

/// Asks for a picture and pins it.
Future<void> pickReference(BuildContext context, WidgetRef ref) async {
  try {
    final file = await ref.read(referencePickerProvider)();
    if (file == null) return;
    await ref.read(referenceProvider.notifier).pin(file.path);
  } catch (_) {
    if (context.mounted) {
      showDripToast(context, "Can't open your photos. Allow it in Settings");
    }
  }
}

/// The pinned picture, floating over the canvas's side. Drag it out of the
/// way, tap to see it big, tap again to shrink it, the cross unpins it.
class PinnedReference extends StatefulWidget {
  const PinnedReference({super.key, required this.path, required this.onUnpin});
  final String path;
  final VoidCallback onUnpin;

  @override
  State<PinnedReference> createState() => _PinnedReferenceState();
}

class _PinnedReferenceState extends State<PinnedReference> {
  /// Its centre as a fraction of the space around it.
  Offset _at = const Offset(0, 0.02);
  bool _big = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = _big
            ? (box.maxWidth * 0.62).clamp(150.0, 320.0)
            : (box.maxWidth * 0.26).clamp(84.0, 132.0);
        final h = w * 4 / 3;
        final free = Size(
          (box.maxWidth - w).clamp(0, double.infinity),
          (box.maxHeight - h).clamp(0, double.infinity),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedPositioned(
              duration: _dragging
                  ? Duration.zero
                  : Motion.dur(context, Motion.nav),
              curve: Motion.out,
              left: _at.dx * free.width,
              top: _at.dy * free.height,
              width: w,
              height: h,
              child: GestureDetector(
                onPanStart: (_) => setState(() => _dragging = true),
                onPanUpdate: (d) => setState(() {
                  _at = Offset(
                    free.width == 0
                        ? 0
                        : (_at.dx + d.delta.dx / free.width).clamp(0.0, 1.0),
                    free.height == 0
                        ? 0
                        : (_at.dy + d.delta.dy / free.height).clamp(0.0, 1.0),
                  );
                }),
                // Let go: it tucks against the nearer side.
                onPanEnd: (_) => setState(() {
                  _dragging = false;
                  _at = Offset(_at.dx < 0.5 ? 0 : 1, _at.dy);
                }),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Tap(
                      onTap: () {
                        Haptics.tick();
                        setState(() => _big = !_big);
                      },
                      semanticLabel: _big
                          ? 'Your reference picture. Tap to shrink it.'
                          : 'Your reference picture. Tap to see it bigger.',
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: context.palette.ground,
                            width: 3,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x59000000),
                              blurRadius: 16,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: DripImage(widget.path, logicalWidth: 320),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -6,
                      top: -6,
                      child: Tap(
                        onTap: widget.onUnpin,
                        semanticLabel: 'Unpin the picture',
                        child: SizedBox.square(
                          dimension: 48,
                          child: Center(
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: const BoxDecoration(
                                color: AppColors.base,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: AppColors.cream,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  bool _dragging = false;
}
