import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import 'wardrobe_controller.dart';

/// Garment capture: pick a photo and send it. The upload goes straight to
/// storage; Drip then cuts the garment out and tags it in the background, so
/// the user never waits on a model. The item shows up in the wardrobe as
/// "processing" and fills itself in.
class AddToWardrobeScreen extends ConsumerStatefulWidget {
  const AddToWardrobeScreen({super.key});

  @override
  ConsumerState<AddToWardrobeScreen> createState() =>
      _AddToWardrobeScreenState();
}

class _AddToWardrobeScreenState extends ConsumerState<AddToWardrobeScreen> {
  final _picker = ImagePicker();
  XFile? _file;

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (file == null) return;
      _file = file;
      ref.read(captureProvider.notifier).pick(file.path);
    } catch (_) {
      if (mounted) {
        showDripToast(
          context,
          source == ImageSource.camera
              ? "Can't open the camera. Try your photos"
              : "Can't open your photos. Allow access in Settings",
        );
      }
    }
  }

  Future<void> _send() async {
    final file = _file;
    if (file == null) return;
    final type =
        imageContentType(file.name) ??
        imageContentType(file.path) ??
        file.mimeType;
    if (type == null ||
        !const {'image/jpeg', 'image/png', 'image/webp'}.contains(type)) {
      showDripToast(context, 'Use a JPG, PNG or WebP photo');
      return;
    }
    final bytes = await file.readAsBytes();
    final item = await ref.read(captureProvider.notifier).send(bytes, type);
    if (!mounted) return;
    if (item == null) {
      final err = ref.read(captureProvider).upload.error;
      showDripToast(
        context,
        err is ApiException ? err.friendly : 'Upload failed. Try again.',
      );
      return;
    }
    showDripToast(context, 'Uploaded. Drip is cutting it out now');
    context.go('/wardrobe');
  }

  @override
  Widget build(BuildContext context) {
    final capture = ref.watch(captureProvider);
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 8.0);
    final path = capture.imagePath;
    final sending = capture.upload.isLoading;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Swipe left to leave the camera, back to Home (like Instagram).
      onHorizontalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -500 && !sending && context.canPop()) {
          context.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageHead(
                'Snap one piece',
                back: true,
                onBack: () =>
                    context.canPop() ? context.pop() : context.go('/wardrobe'),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final side = profileSide(box.maxWidth);
                    return ListView(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      children: [
                        _Photo(
                          path: path,
                          sending: sending,
                          height: (box.maxHeight * 0.62).clamp(220.0, 560.0),
                          onTap: sending
                              ? null
                              : () => _pick(ImageSource.camera),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          path == null
                              ? 'Lay it flat in good light, one piece at a '
                                    'time.'
                              : 'Drip cuts it out and works out what it is. '
                                    'You can leave while it does.',
                          style: AppText.manrope(
                            15,
                            color: AppColors.muted,
                            lineHeight: 21,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(kGutter, 8, kGutter, bottom + 12),
                child: Column(
                  children: [
                    PillButton(
                      path == null ? 'Take a photo' : 'Add to my wardrobe',
                      kind: PillKind.accent,
                      expand: true,
                      busy: sending,
                      onTap: path == null
                          ? () => _pick(ImageSource.camera)
                          : _send,
                    ),
                    const SizedBox(height: 8),
                    PillButton(
                      path == null
                          ? 'Choose from my photos'
                          : 'Use another photo',
                      expand: true,
                      onTap: sending ? null : () => _pick(ImageSource.gallery),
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

class _Photo extends StatelessWidget {
  const _Photo({
    required this.path,
    required this.sending,
    required this.height,
    required this.onTap,
  });
  final String? path;
  final bool sending;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(24 * context.palette.roundness),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: path == null
            ? ColoredBox(
                color: AppColors.surface,
                child: const Icon(
                  Icons.photo_camera_outlined,
                  size: 44,
                  color: AppColors.muted,
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: AppColors.surface,
                    child: DripImage(
                      path!,
                      fit: BoxFit.contain,
                      semanticLabel: 'Your photo',
                    ),
                  ),
                  if (sending)
                    const ColoredBox(
                      color: Color(0x990E1018),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
    return path == null
        ? Tap(
            onTap: onTap,
            scale: 0.99,
            semanticLabel: 'Take a photo',
            child: box,
          )
        : box;
  }
}
