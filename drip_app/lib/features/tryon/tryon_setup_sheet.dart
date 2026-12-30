import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/providers.dart';
import '../../routing/app_router.dart';
import '../wardrobe/import/photo_check.dart';

/// A photo of the user, ready to upload.
typedef TryOnPhoto = ({String path, Uint8List bytes, String? type});

/// Opens the camera or the phone's photo picker. Null when they changed their
/// mind. Tests hand back a picture of their own.
final tryOnPhotoPickerProvider =
    Provider<Future<TryOnPhoto?> Function(ImageSource)>(
      (ref) => (source) async {
        final file = await ImagePicker().pickImage(
          source: source,
          // Plenty for a full-body picture, and quick to send on mobile data.
          maxWidth: 1600,
          maxHeight: 2000,
          imageQuality: 90,
        );
        if (file == null) return null;
        return (
          path: file.path,
          bytes: await file.readAsBytes(),
          type: file.mimeType,
        );
      },
    );

/// A look at the photo on the phone, before anything is sent.
final tryOnPhotoCheckProvider =
    Provider<Future<PhotoVerdict> Function(TryOnPhoto)>(
      (ref) => (photo) async {
        final checker = PhotoChecker();
        try {
          return judge(
            await checker.inspect(photo.path, photo.bytes),
            const [],
          );
        } finally {
          unawaited(checker.close());
        }
      },
    );

/// Asks once for what a try-on needs: a photo, being 18, and it being their
/// own. True when the user's model is being built.
Future<bool> showTryOnSetup(
  BuildContext context, {
  bool consented = false,
}) async {
  final done = await showDripSheet<bool>(
    context,
    builder: (_) => TryOnSetupSheet(consented: consented),
  );
  return done ?? false;
}

class TryOnSetupSheet extends ConsumerStatefulWidget {
  const TryOnSetupSheet({super.key, this.consented = false});

  /// They've said yes before (they're changing the photo).
  final bool consented;

  @override
  ConsumerState<TryOnSetupSheet> createState() => _TryOnSetupSheetState();
}

class _TryOnSetupSheetState extends ConsumerState<TryOnSetupSheet> {
  TryOnPhoto? _photo;
  PhotoVerdict _verdict = PhotoVerdict.pending;
  late bool _adult = widget.consented;
  late bool _mine = widget.consented;

  /// What's going on, while it is.
  String? _doing;
  String? _problem;

  /// The photo the server already has, so trying again doesn't resend it.
  TryOnPhoto? _sent;

  bool get _ready =>
      _photo != null &&
      _adult &&
      _mine &&
      _verdict != PhotoVerdict.pending &&
      _verdict != PhotoVerdict.unreadable;

  Future<void> _pick(ImageSource source) async {
    try {
      final photo = await ref.read(tryOnPhotoPickerProvider)(source);
      if (photo == null || !mounted) return;
      setState(() {
        _photo = photo;
        _verdict = PhotoVerdict.pending;
        _problem = null;
      });
      PhotoVerdict verdict;
      try {
        verdict = await ref.read(tryOnPhotoCheckProvider)(photo);
      } catch (_) {
        verdict = PhotoVerdict.unreadable;
      }
      if (mounted && identical(_photo, photo)) {
        setState(() => _verdict = verdict);
      }
    } on PlatformException {
      if (!mounted) return;
      setState(
        () => _problem = source == ImageSource.camera
            ? "The camera didn't open. Allow it in your phone's settings, or "
                  'choose a photo instead.'
            : "Your photos didn't open. Try once more.",
      );
    }
  }

  Future<void> _go() async {
    final photo = _photo;
    if (photo == null || _doing != null) return;
    Haptics.commit();
    final repo = ref.read(tryOnRepositoryProvider);
    setState(() {
      _problem = null;
      _doing = 'Sending your photo';
    });
    try {
      if (!widget.consented) await repo.giveConsent();
      if (!identical(_sent, photo)) {
        final (bytes, type) = await uploadable(photo.bytes, _typeOf(photo));
        await repo.addPhoto(bytes, contentType: type);
        _sent = photo;
      }
      if (!mounted) return;
      setState(() => _doing = 'Starting your model');
      await repo.buildModel();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _doing = null;
        _problem = switch (e) {
          _ when e.isNetwork =>
            "We couldn't reach Drip. Your photo wasn't lost, just try again.",
          _ when e.isRateLimited =>
            "That's three models this month, which is the limit. Your last "
                'one still works.',
          _ when e.code == 'gen_unavailable' =>
            'Try-ons are taking a break. Your photo is in, so come back in a '
                'bit.',
          _ when e.isNotFound =>
            "Try-ons aren't switched on yet. Give it a day or two.",
          _ when e.status >= 500 => 'That broke on our side. Try again.',
          _ => e.message,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _doing = null;
        _verdict = PhotoVerdict.unreadable;
      });
    }
  }

  static String? _typeOf(TryOnPhoto p) {
    if (p.type != null) return p.type;
    final path = p.path.toLowerCase();
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.webp')) return 'image/webp';
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    return null;
  }

  /// What the phone made of the photo. Only a warning: people know their
  /// photos better than a detector does.
  String? get _advice => switch (_verdict) {
    PhotoVerdict.group =>
      'There seem to be two people here. One of just you works best.',
    PhotoVerdict.noPerson =>
      "We can't quite see you in this one. Head to toe works best.",
    PhotoVerdict.dark => "It's a bit dark. Somewhere brighter works better.",
    PhotoVerdict.unreadable => "That photo wouldn't open. Pick another one.",
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final busy = _doing != null;
    final photo = _photo;
    final body = AppText.manrope(14, lineHeight: 21);
    return PopScope(
      canPop: !busy,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.consented ? 'A new photo' : 'See it on you',
                style: AppText.display(24, lineHeight: 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.consented
                  ? 'Your next try-ons will use this one.'
                  : 'One photo, once. After that, trying on is a single tap.',
              style: body.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PhotoFrame(photo: photo),
                const SizedBox(width: 18),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.dur(context, Motion.quick),
                    child: photo == null
                        ? const _Tips(key: ValueKey('tips'))
                        : _Verdict(
                            key: const ValueKey('verdict'),
                            checking: _verdict == PhotoVerdict.pending,
                            advice: _advice,
                            onChange: busy
                                ? null
                                : () => _pick(ImageSource.gallery),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (photo == null) ...[
              AppButton(
                label: 'Choose a photo',
                caps: false,
                icon: Icons.photo_library_outlined,
                onPressed: () => _pick(ImageSource.gallery),
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Take one now',
                caps: false,
                icon: Icons.photo_camera_outlined,
                style: AppButtonStyle.subtle,
                onPressed: () => _pick(ImageSource.camera),
              ),
            ] else ...[
              if (!widget.consented) ...[
                _Check(
                  label: "I'm 18 or over",
                  on: _adult,
                  onTap: busy ? null : () => setState(() => _adult = !_adult),
                ),
                _Check(
                  label: 'This is a photo of me',
                  on: _mine,
                  onTap: busy ? null : () => setState(() => _mine = !_mine),
                ),
                const SizedBox(height: 12),
              ],
              AppButton(
                label: _doing ?? 'Make my model',
                caps: false,
                loading: busy,
                onPressed: _ready || busy ? _go : null,
              ),
              if (busy)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Center(
                      child: Text(
                        '$_doing…',
                        style: AppText.manrope(13, color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
            ],
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _problem!,
                    style: body.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            const _WhatHappens(),
          ],
        ),
      ),
    );
  }
}

/// The photo, or a viewfinder with someone standing in it.
class _PhotoFrame extends StatelessWidget {
  const _PhotoFrame({required this.photo});
  final TryOnPhoto? photo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(16 * p.roundness);
    return SizedBox(
      width: 126,
      height: 176,
      child: photo == null
          ? CustomPaint(
              painter: _Finder(AppColors.cream.withValues(alpha: 0.7)),
              child: Center(
                child: Icon(
                  Icons.accessibility_new_rounded,
                  size: 112,
                  color: AppColors.cream.withValues(alpha: 0.26),
                ),
              ),
            )
          : ClipRRect(
              borderRadius: radius,
              child: Semantics(
                image: true,
                label: 'The photo you picked',
                child: Image.memory(
                  photo!.bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 400,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      ColoredBox(color: AppColors.elevated),
                ),
              ),
            ),
    );
  }
}

/// Camera corners.
class _Finder extends CustomPainter {
  const _Finder(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const arm = 20.0;
    const r = 10.0;
    for (final (x, y) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
      final sx = x == 0 ? 1.0 : -1.0;
      final sy = y == 0 ? 1.0 : -1.0;
      final o = Offset(
        x == 0 ? 1 : size.width - 1,
        y == 0 ? 1 : size.height - 1,
      );
      canvas.drawPath(
        Path()
          ..moveTo(o.dx, o.dy + sy * arm)
          ..lineTo(o.dx, o.dy + sy * r)
          ..quadraticBezierTo(o.dx, o.dy, o.dx + sx * r, o.dy)
          ..lineTo(o.dx + sx * arm, o.dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Finder old) => old.color != color;
}

class _Tips extends StatelessWidget {
  const _Tips({super.key});

  static const _tips = [
    ('Head to toe', 'Shoes in the picture too.'),
    ('Plain light', 'Daylight, no filter.'),
    ('Only you', 'Nobody else in the frame.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (title, line) in _tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.manrope(16, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  line,
                  style: AppText.manrope(
                    13,
                    color: AppColors.muted,
                    lineHeight: 18,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({
    super.key,
    required this.checking,
    required this.advice,
    required this.onChange,
  });
  final bool checking;
  final String? advice;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            checking
                ? 'Having a look…'
                : advice == null
                ? "That'll work"
                : 'Maybe another one?',
            style: AppText.manrope(17, weight: FontWeight.w800, lineHeight: 23),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          checking ? '' : advice ?? 'You can change it whenever you like.',
          style: AppText.manrope(13, color: AppColors.muted, lineHeight: 19),
        ),
        const SizedBox(height: 4),
        TextAction('Change photo', padding: EdgeInsets.zero, onTap: onChange),
      ],
    );
  }
}

/// A line to agree to. The whole row is the target.
class _Check extends StatelessWidget {
  const _Check({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Semantics(
        checked: on,
        child: Tap(
          onTap: onTap == null
              ? null
              : () {
                  Haptics.tick();
                  onTap!();
                },
          scale: 0.99,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.dur(context, Motion.quick),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: on ? p.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(8 * p.roundness),
                    border: Border.all(
                      color: on
                          ? p.accent
                          : AppColors.cream.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: on
                      ? Icon(Icons.check_rounded, size: 18, color: p.onAccent)
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: AppText.manrope(15, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the photo goes, in plain words, before anything is sent.
class _WhatHappens extends ConsumerWidget {
  const _WhatHappens();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: AppColors.cream.withValues(alpha: 0.12), height: 1),
        const SizedBox(height: 14),
        Text(
          'Your photo is uploaded to Drip and processed on Google Cloud. Only '
          'you can see it, and only you see the pictures. Delete any of it, '
          'any time, in Your try-ons.',
          style: AppText.manrope(13, color: AppColors.muted, lineHeight: 20),
        ),
        TextAction(
          'Read the privacy policy',
          size: 13,
          padding: EdgeInsets.zero,
          onTap: () {
            Navigator.of(context).pop();
            ref.read(routerProvider).push('/privacy');
          },
        ),
      ],
    );
  }
}
