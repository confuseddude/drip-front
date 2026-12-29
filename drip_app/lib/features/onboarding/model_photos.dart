import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/providers.dart';
import '../tryon/tryon_queue.dart';
import '../wardrobe/wardrobe_controller.dart' show imageContentType;
import 'onboarding_widgets.dart';

typedef PhotoPicker = Future<XFile?> Function(ImageSource source);

/// Opens the camera or gallery for a try-on photo (faked in tests).
final modelPhotoPickerProvider = Provider<PhotoPicker>(
  (ref) =>
      (source) => ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 2400,
        imageQuality: 90,
      ),
);

class ModelPhoto {
  const ModelPhoto(this.bytes, this.contentType, {this.sent = false});
  final Uint8List bytes;
  final String contentType;
  final bool sent;
}

class ModelPhotosState {
  const ModelPhotosState({
    this.photos = const [],
    this.agreed = false,
    this.sending = false,
    this.error,
  });
  final List<ModelPhoto> photos;

  /// 18 or over, their own photos, and fine with how they're used.
  final bool agreed;
  final bool sending;
  final String? error;

  bool get ready => photos.isNotEmpty && agreed && !sending;
}

/// Photos the user is about to hand over for try-ons. They stay in memory
/// until [send]; only then is consent recorded and anything uploaded.
class ModelPhotosController extends Notifier<ModelPhotosState> {
  static const max = 3;

  @override
  ModelPhotosState build() => const ModelPhotosState();

  void _set({
    List<ModelPhoto>? photos,
    bool? agreed,
    bool? sending,
    String? error,
  }) => state = ModelPhotosState(
    photos: photos ?? state.photos,
    agreed: agreed ?? state.agreed,
    sending: sending ?? state.sending,
    error: error,
  );

  Future<void> add(ImageSource source) async {
    try {
      final file = await ref.read(modelPhotoPickerProvider)(source);
      if (file == null || !ref.mounted) return;
      final bytes = await file.readAsBytes();
      if (!ref.mounted || state.photos.length >= max) return;
      final type =
          imageContentType(file.name) ??
          imageContentType(file.path) ??
          'image/jpeg';
      _set(photos: [...state.photos, ModelPhoto(bytes, type)]);
    } on PlatformException {
      _set(
        error: source == ImageSource.camera
            ? 'The camera wouldn’t open. Check Drip’s permissions, or pick '
                  'a photo instead.'
            : 'Your photos wouldn’t open. Check Drip’s permissions.',
      );
    }
  }

  void removeAt(int i) => _set(photos: [...state.photos]..removeAt(i));
  void agree(bool v) => _set(agreed: v);

  /// Consent, then the photos, then the model. True when it's being made.
  Future<bool> send() async {
    if (!state.ready) return false;
    _set(sending: true);
    final repo = ref.read(tryOnRepositoryProvider);
    try {
      await repo.giveConsent();
      // Last to first: the account lists the newest first, so the front
      // photo ends up leading.
      for (var i = state.photos.length - 1; i >= 0; i--) {
        final p = state.photos[i];
        // A retry doesn't upload what already arrived.
        if (p.sent) continue;
        await repo.addPhoto(p.bytes, contentType: p.contentType);
        if (!ref.mounted) return false;
        _set(
          sending: true,
          photos: [...state.photos]
            ..[i] = ModelPhoto(p.bytes, p.contentType, sent: true),
        );
      }
      await repo.buildModel();
      if (!ref.mounted) return false;
      ref
        ..invalidate(userModelProvider)
        ..invalidate(accountProvider);
      state = const ModelPhotosState();
      return true;
    } on ApiException catch (e) {
      // With a code the server has said something exact ("3 a month").
      final said = e.code == null ? e.friendly : e.message;
      if (ref.mounted) _set(sending: false, error: said);
      return false;
    } catch (_) {
      if (ref.mounted) {
        _set(
          sending: false,
          error: 'That didn’t go through. Check your connection and try again.',
        );
      }
      return false;
    }
  }
}

final modelPhotosProvider =
    NotifierProvider.autoDispose<ModelPhotosController, ModelPhotosState>(
      ModelPhotosController.new,
    );

/// Picking photos for try-ons, and saying yes to what happens to them. Used
/// in onboarding and in Settings.
class ModelPhotosForm extends ConsumerWidget {
  const ModelPhotosForm({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final source = await showDripSheet<ImageSource>(
      context,
      builder: (ctx) => SheetContent(
        title: 'ADD A PHOTO',
        subtitle:
            'Standing up, head to toe, plain background, normal clothes. '
            'Just you in it.',
        children: [
          BigButton(
            'Choose from my photos',
            onPressed: () => Navigator.of(ctx).pop(ImageSource.gallery),
          ),
          const SizedBox(height: 10),
          BigButton(
            'Take one now',
            quiet: true,
            onPressed: () => Navigator.of(ctx).pop(ImageSource.camera),
          ),
        ],
      ),
    );
    if (source != null) {
      await ref.read(modelPhotosProvider.notifier).add(source);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(modelPhotosProvider);
    final n = ref.read(modelPhotosProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < ModelPhotosController.max; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 0.7,
                  child: i < s.photos.length
                      ? _Photo(
                          s.photos[i].bytes,
                          index: i,
                          onRemove: s.sending ? null : () => n.removeAt(i),
                        )
                      : _EmptySlot(
                          first: i == 0,
                          hint: const ['Front', 'Side', 'Back'][i],
                          onTap: s.sending || i > s.photos.length
                              ? null
                              : () => _add(context, ref),
                        ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'One full-length photo is enough. Side and back make it sharper.',
          style: AppText.manrope(13, color: AppColors.muted, lineHeight: 19),
        ),
        const SizedBox(height: 20),
        _Agree(on: s.agreed, onChanged: s.sending ? null : n.agree),
        if (s.error != null) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(
              s.error!,
              style: AppText.manrope(
                14,
                weight: FontWeight.w600,
                color: context.palette.accent,
                lineHeight: 20,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo(this.bytes, {required this.index, required this.onRemove});
  final Uint8List bytes;
  final int index;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.memory(
          bytes,
          fit: BoxFit.cover,
          cacheWidth: 400,
          semanticLabel: 'Your photo ${index + 1}',
          errorBuilder: (_, _, _) => ColoredBox(color: AppColors.elevated),
        ),
      ),
      Positioned(
        top: 0,
        right: 0,
        child: Tap(
          onTap: onRemove,
          semanticLabel: 'Remove photo ${index + 1}',
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xCC0E1018),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(5),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: AppColors.cream,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({
    required this.first,
    required this.hint,
    required this.onTap,
  });
  final bool first;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return LabelledTap(
      onTap: onTap,
      semanticLabel: 'Add a photo, ${hint.toLowerCase()}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.elevated.withValues(alpha: on ? 1 : 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_rounded,
              size: 30,
              color: on ? context.palette.accent : AppColors.dim,
            ),
            const SizedBox(height: 6),
            FittedBox(
              child: Text(
                hint,
                style: AppText.manrope(
                  14,
                  weight: FontWeight.w700,
                  color: on ? AppColors.cream : AppColors.dim,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Agree extends StatelessWidget {
  const _Agree({required this.on, required this.onChanged});
  final bool on;
  final ValueChanged<bool>? onChanged;

  static const text =
      'I’m 18 or older and these are photos of me. Drip can store them '
      'privately and use Google Cloud’s AI to make my try-on pictures.';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          checked: on,
          child: LabelledTap(
            onTap: onChanged == null ? null : () => onChanged!(!on),
            semanticLabel: text,
            selects: true,
            scale: 0.99,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: Motion.dur(context, Motion.quick),
                    width: 26,
                    height: 26,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: on ? p.accent : AppColors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: on ? p.accent : AppColors.muted,
                        width: 2,
                      ),
                    ),
                    child: on
                        ? Icon(Icons.check_rounded, size: 18, color: p.onAccent)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: AppText.manrope(14, lineHeight: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              QuietAction(
                'How we treat your photos',
                color: AppColors.cream,
                onTap: () => context.push('/privacy'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
