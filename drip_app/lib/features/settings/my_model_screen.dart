import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../onboarding/model_photos.dart';
import '../onboarding/onboarding_widgets.dart';
import '../tryon/tryon_queue.dart';

/// Settings → My photos and model (`/me/model`): the picture every try-on
/// dresses, how many photos it was made from, making a new one, and deleting
/// all of it.
class MyModelScreen extends ConsumerStatefulWidget {
  const MyModelScreen({super.key});

  @override
  ConsumerState<MyModelScreen> createState() => _MyModelScreenState();
}

class _MyModelScreenState extends ConsumerState<MyModelScreen> {
  static const _pollEvery = Duration(seconds: 4);
  Timer? _poll;
  bool _redo = false;
  bool _deleting = false;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _watch(UserModel m) {
    _poll?.cancel();
    if (!m.isBuilding) return;
    _poll = Timer(_pollEvery, () {
      if (mounted) ref.invalidate(userModelProvider);
    });
  }

  Future<void> _send() async {
    Haptics.commit();
    if (!await ref.read(modelPhotosProvider.notifier).send()) return;
    if (mounted) setState(() => _redo = false);
  }

  Future<void> _delete() async {
    final ok = await showDripConfirm(
      context,
      title: 'DELETE YOUR PHOTOS?',
      message:
          'This deletes the photos you gave Drip for try-ons and the model '
          'made from them, and takes back your permission to use them. '
          'Try-ons stop until you add new ones.',
      confirmLabel: 'DELETE',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref.read(tryOnRepositoryProvider).deleteModel();
      ref
        ..invalidate(userModelProvider)
        ..invalidate(accountProvider);
      if (mounted) showDripToast(context, 'Your photos and model are gone');
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    } catch (_) {
      if (mounted) showDripToast(context, 'That didn’t go through. Try again');
    }
    if (mounted) setState(() => _deleting = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(userModelProvider, (_, next) {
      final m = next.value;
      if (m != null && !next.isLoading) _watch(m);
    }, );
    final model = ref.watch(userModelProvider);
    return ShellPage(
      child: Column(
        children: [
          const DripTopBar(title: 'MY PHOTOS AND MODEL', leading: BackGlyph()),
          Expanded(
            child: switch (model) {
              AsyncValue(:final value?) => ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  28 + MediaQuery.paddingOf(context).bottom,
                ),
                children: value.status == 'none' || _redo
                    ? _form(value)
                    : _made(value),
              ),
              AsyncError() => ErrorState(
                message: 'Couldn’t load your model. Try again.',
                onRetry: () => ref.invalidate(userModelProvider),
              ),
              _ => const LoadingState(),
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _form(UserModel m) {
    final photos = ref.watch(modelPhotosProvider);
    return [
      _title(_redo ? 'START OVER' : 'SEE IT ON YOU'),
      _text(
        _redo
            ? 'New photos replace your model. You can do this three times a '
                  'month.'
            : 'Add a photo and Drip can dress you in any fit before you buy '
                  'it.',
      ),
      const SizedBox(height: 20),
      const ModelPhotosForm(),
      const SizedBox(height: 22),
      BigButton(
        'Use these photos',
        loading: photos.sending,
        onPressed: photos.ready ? _send : null,
      ),
      if (_redo) ...[
        const SizedBox(height: 10),
        BigButton(
          'Keep the one I have',
          quiet: true,
          onPressed: photos.sending
              ? null
              : () => setState(() => _redo = false),
        ),
      ],
    ];
  }

  List<Widget> _made(UserModel m) {
    final n = m.photoCount;
    return [
      if (m.isReady)
        ClipRRect(
          borderRadius: BorderRadius.circular(
            (22 * context.palette.roundness).clamp(6, 32),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.52,
            ),
            child: AspectRatio(
              aspectRatio: 0.72,
              child: DripImage(
                m.imageUrl!,
                alignment: Alignment.topCenter,
                semanticLabel: 'Your model',
              ),
            ),
          ),
        ),
      if (m.isReady && m.views.isNotEmpty) ...[
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, v) in m.views.take(3).indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 0.72,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: DripImage(
                      v,
                      logicalWidth: 140,
                      semanticLabel: 'Your model, view ${i + 1}',
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
      const SizedBox(height: 20),
      _title(switch (m.status) {
        'ready' => 'THIS IS YOUR MODEL',
        'building' => 'MAKING YOUR MODEL',
        _ => 'THAT ONE DIDN’T WORK',
      }),
      _text(switch (m.status) {
        'ready' =>
          'Every try-on dresses this picture. '
              '${n == 1 ? 'It was made from the photo you added.' : 'It was made from the $n photos you added.'} '
              'Only you can see it.',
        'building' =>
          'It takes a minute or so. You can leave this screen and carry on.',
        _ =>
          'We couldn’t make a good picture from those. A full-length photo '
              'in daylight, with nobody else in it, works best.',
      }),
      const SizedBox(height: 22),
      if (!m.isBuilding) ...[
        BigButton(
          m.isReady ? 'Use different photos' : 'Try other photos',
          quiet: m.isReady,
          onPressed: _deleting ? null : () => setState(() => _redo = true),
        ),
        const SizedBox(height: 10),
      ],
      Center(
        child: TextAction(
          _deleting ? 'Deleting…' : 'Delete my photos and model',
          color: AppColors.red,
          onTap: _deleting ? null : _delete,
        ),
      ),
    ];
  }

  Widget _title(String t) => Semantics(
    header: true,
    child: Text(t, style: AppText.display(28, lineHeight: 32)),
  );

  Widget _text(String t) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      t,
      style: AppText.manrope(15, color: AppColors.muted, lineHeight: 22),
    ),
  );
}
