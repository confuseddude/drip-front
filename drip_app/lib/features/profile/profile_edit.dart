import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/account.dart';
import '../../data/providers.dart';
import '../../data/repositories/account_repository.dart';
import '../wardrobe/wardrobe_controller.dart' show imageContentType;
import 'page_kit.dart';

/// Editing the public profile: the picture, the username and the name. These
/// live on the account (`/me`), unlike selfies, which stay on the phone.

/// "Edit profile": picture, name, username, a line about you.
Future<void> showEditProfileSheet(BuildContext context, WidgetRef ref) async {
  final me = ref.read(accountProvider).value;
  final bio = me?.bio ?? '';
  final pick = await showDripSheet<String>(
    context,
    scrollable: true,
    builder: (ctx) => SheetBody(
      title: 'Edit profile',
      children: [
        for (final (id, icon, label, detail) in [
          ('photo', Icons.person_outline_rounded, 'Picture', null),
          ('name', Icons.badge_outlined, 'Name', me?.displayName),
          (
            'username',
            Icons.alternate_email_rounded,
            'Username',
            me?.username == null
                ? 'Pick one so people can find you'
                : me!.username,
          ),
          (
            'bio',
            Icons.edit_note_rounded,
            'About you',
            bio.isEmpty ? 'A line on how you dress' : bio,
          ),
        ])
          ActionRow(
            icon: icon,
            label: label,
            detail: detail,
            onTap: () => Navigator.of(ctx).pop(id),
          ),
      ],
    ),
  );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'photo':
      await showProfilePhotoSheet(context, ref);
    case 'name':
      await showDisplayNameSheet(context, ref);
    case 'username':
      await showUsernameSheet(context, ref);
    case 'bio':
      await showBioSheet(context, ref);
  }
}

/// Picks a gallery photo or takes one, and makes it the profile picture.
/// Tests replace it.
typedef ProfilePhotoPicker = Future<XFile?> Function(ImageSource source);

final profilePhotoPickerProvider = Provider<ProfilePhotoPicker>(
  (ref) =>
      (source) => ImagePicker().pickImage(
        source: source,
        // A profile picture is shown small: 800 px is plenty, and quick to send.
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      ),
);

/// "Change profile photo": gallery, camera or remove. Uploads straight away.
Future<void> showProfilePhotoSheet(BuildContext context, WidgetRef ref) async {
  final hasPhoto = ref.read(accountProvider).value?.photoUrl != null;
  final choice = await showDripSheet<String>(
    context,
    builder: (ctx) => SheetBody(
      title: 'Your picture',
      lead: 'Anyone who opens your profile sees it.',
      children: [
        for (final (id, icon, label) in [
          ('gallery', Icons.photo_library_outlined, 'Choose from my photos'),
          ('camera', Icons.photo_camera_outlined, 'Take one now'),
          if (hasPhoto)
            ('remove', Icons.delete_outline_rounded, 'Remove this one'),
        ])
          ActionRow(
            icon: icon,
            label: label,
            onTap: () => Navigator.of(ctx).pop(id),
          ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  final repo = ref.read(accountRepositoryProvider);
  try {
    if (choice == 'remove') {
      await repo.removePhoto();
      ref.invalidate(accountProvider);
      if (context.mounted) showDripToast(context, 'Profile photo removed');
      return;
    }
    final XFile? file;
    try {
      file = await ref.read(profilePhotoPickerProvider)(
        choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
    } catch (_) {
      if (context.mounted) {
        showDripToast(
          context,
          choice == 'camera'
              ? 'Can’t open the camera. Try your gallery'
              : 'Can’t open your photos. Allow access in Settings',
        );
      }
      return;
    }
    if (file == null || !context.mounted) return;
    showDripToast(context, 'Updating your photo…');
    await repo.uploadPhoto(
      await file.readAsBytes(),
      contentType:
          imageContentType(file.name) ??
          imageContentType(file.path) ??
          'image/jpeg',
    );
    ref.invalidate(accountProvider);
    if (context.mounted) showDripToast(context, 'Profile photo updated');
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}

/// Change the username, checking availability as the user types.
Future<void> showUsernameSheet(BuildContext context, WidgetRef ref) async {
  final current = ref.read(accountProvider).value?.username;
  final saved = await showDripSheet<String>(
    context,
    builder: (_) => _UsernameSheet(initial: current ?? ''),
  );
  if (saved != null && context.mounted) {
    showDripToast(context, 'You’re @$saved now');
  }
}

class _UsernameSheet extends ConsumerStatefulWidget {
  const _UsernameSheet({required this.initial});
  final String initial;

  @override
  ConsumerState<_UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends ConsumerState<_UsernameSheet> {
  late final _text = TextEditingController(text: widget.initial);
  Timer? _debounce;
  UsernameCheck? _check;
  bool _checking = false;
  bool _saving = false;
  String? _error;

  String get _value => _text.text.trim().toLowerCase();

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    final u = _value;
    final local = usernameProblem(u);
    setState(() {
      _error = u.isEmpty ? null : local;
      _check = null;
      _checking = local == null && u != widget.initial;
    });
    if (local != null || u == widget.initial) return;
    // Ask the server once typing pauses.
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final check = await ref
            .read(accountRepositoryProvider)
            .usernameAvailable(u);
        if (!mounted || check.username != _value) return;
        setState(() {
          _check = check;
          _checking = false;
          _error = check.available ? null : check.reason;
        });
      } on ApiException {
        if (mounted) setState(() => _checking = false);
      }
    });
  }

  Future<void> _save() async {
    final u = _value;
    final problem = usernameProblem(u);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(accountRepositoryProvider).setUsername(u);
      ref.invalidate(accountProvider);
      if (mounted) Navigator.of(context).pop(u);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.status == 409 ? 'That username is taken' : e.friendly;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _value;
    final unchanged = u == widget.initial;
    final ok =
        !unchanged &&
        usernameProblem(u) == null &&
        _error == null &&
        (_check?.available ?? false);
    final status = _error != null
        ? (_error!, AppColors.red)
        : _checking
        ? ('Checking…', AppColors.muted)
        : ok
        ? ('@$u is free', AppColors.cyan)
        : ('Letters, numbers, dots and underscores', AppColors.muted);
    return SheetBody(
      title: 'Username',
      lead: 'How people find you on Drip.',
      children: [
        DripField(
          controller: _text,
          hint: 'yourname',
          autofocus: true,
          radius: 14,
          leading: Text(
            '@',
            style: AppText.manrope(16, color: AppColors.muted),
          ),
          textInputAction: TextInputAction.done,
          onChanged: _changed,
          onSubmitted: (_) => ok ? _save() : null,
        ),
        const SizedBox(height: 8),
        Text(status.$1, style: AppText.manrope(13, color: status.$2)),
        const SizedBox(height: 16),
        PillButton(
          'Save',
          kind: PillKind.accent,
          expand: true,
          busy: _saving,
          onTap: ok && !_saving ? _save : null,
        ),
      ],
    );
  }
}

/// One line of text in a sheet. Pops what was typed, or null when dismissed.
Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String lead,
  required String hint,
  required String initial,
  required int max,
  int lines = 1,
}) => showDripSheet<String>(
  context,
  builder: (_) => _TextSheet(
    title: title,
    lead: lead,
    hint: hint,
    initial: initial,
    max: max,
    lines: lines,
  ),
);

class _TextSheet extends StatefulWidget {
  const _TextSheet({
    required this.title,
    required this.lead,
    required this.hint,
    required this.initial,
    required this.max,
    required this.lines,
  });
  final String title;
  final String lead;
  final String hint;
  final String initial;
  final int max;
  final int lines;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final over = _text.text.trim().length - widget.max;
    return SheetBody(
      title: widget.title,
      lead: widget.lead,
      children: [
        DripField(
          controller: _text,
          hint: widget.hint,
          autofocus: true,
          radius: 14,
          maxLines: widget.lines,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Text(
          over > 0
              ? '$over over. Keep it to ${widget.max} characters'
              : 'Up to ${widget.max} characters',
          style: AppText.manrope(
            13,
            color: over > 0 ? AppColors.red : AppColors.muted,
          ),
        ),
        const SizedBox(height: 16),
        PillButton(
          'Save',
          kind: PillKind.accent,
          expand: true,
          onTap: over > 0
              ? null
              : () => Navigator.of(context).pop(_text.text.trim()),
        ),
      ],
    );
  }
}

/// Change the name shown on the profile (empty: back to the Google name).
Future<void> showDisplayNameSheet(BuildContext context, WidgetRef ref) async {
  final Account? account = ref.read(accountProvider).value;
  final name = await _askText(
    context,
    title: 'Name',
    lead: 'Shown on your profile. Leave it empty to use your Google name.',
    hint: 'Your name',
    initial: account?.displayName ?? '',
    max: 40,
  );
  if (name == null || !context.mounted) return;
  try {
    await ref
        .read(accountRepositoryProvider)
        .setDisplayName(name.isEmpty ? null : name);
    ref.invalidate(accountProvider);
    if (context.mounted) showDripToast(context, 'Name updated');
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}

/// A line under the name: how you dress, in your words.
Future<void> showBioSheet(BuildContext context, WidgetRef ref) async {
  final bio = await _askText(
    context,
    title: 'About you',
    lead: 'A line under your name. How you dress, what you hunt for.',
    hint: 'Thrift first, then the good shoes.',
    initial: ref.read(accountProvider).value?.bio ?? '',
    max: 150,
    lines: 3,
  );
  if (bio == null || !context.mounted) return;
  try {
    await ref.read(socialRepositoryProvider).setBio(bio);
    ref.invalidate(accountProvider);
    if (context.mounted) showDripToast(context, 'Saved');
  } on ApiException catch (e) {
    if (context.mounted) showDripToast(context, e.friendly);
  }
}
