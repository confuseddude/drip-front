import 'theme_bar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/platform/shop_link.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../core/widgets/top_bar.dart';
import '../../data/api/api_client.dart';
import '../../data/models/account.dart';
import '../../data/providers.dart';
import '../profile/profile_edit.dart';
import '../../routing/main_shell.dart';
import '../session/reset_app_state.dart';
import '../session/session_controller.dart';
import '../social/social_controller.dart';
import '../onboarding/onboarding_widgets.dart';
import '../onboarding/style_editor_screen.dart';
import '../report/report_bug_sheet.dart';
import 'settings_controller.dart';
import '../hints/hints.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Deleting the account is permanent (the backend removes every row and
  /// private file), so it asks twice in plain words.
  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await showDripConfirm(
      context,
      title: 'DELETE YOUR ACCOUNT?',
      message:
          'This permanently deletes your Drip account: your wardrobe, saved '
          'and liked fits, Studio fits, wishlist, your photos and model, and '
          'every try-on. It can\'t be undone.',
      confirmLabel: 'DELETE FOREVER',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(sessionProvider.notifier).deleteAccount();
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
      return;
    }
    resetAppState(ref);
    if (context.mounted) {
      showDripToast(context, 'Your account has been deleted');
      context.go('/welcome');
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDripConfirm(
      context,
      title: 'LOG OUT?',
      message:
          'You\'ll need to sign in again to see your feed and wardrobe. '
          'Selfies kept on this phone are deleted.',
      confirmLabel: 'LOG OUT',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(sessionProvider.notifier).logout();
    resetAppState(ref);
    if (context.mounted) context.go('/welcome');
  }

  static const _audiences = [
    ('everyone', 'Everyone', 'Anyone on Drip, unless your account is private.'),
    ('followers', 'Followers', 'People who follow you.'),
    ('private', 'Only me', 'Nobody else, not even as a hint.'),
  ];

  Future<void> _wishlist(
    BuildContext context,
    WidgetRef ref,
    String now,
  ) async {
    final pick = await showDripSheet<String>(
      context,
      builder: (ctx) => SheetContent(
        title: 'WHO SEES MY WISHLIST',
        children: [
          for (final (id, label, note) in _audiences)
            Tap(
              onTap: () => Navigator.of(ctx).pop(id),
              semanticLabel: '$label. $note${id == now ? ' Picked' : ''}',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: AppText.manrope(
                                16,
                                weight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              note,
                              style: AppText.manrope(
                                13,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (id == now)
                        Icon(
                          Icons.check_rounded,
                          color: context.palette.accent,
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (pick == null || pick == now || !context.mounted) return;
    await _patch(
      context,
      ref,
      () => ref
          .read(accountRepositoryProvider)
          .updateProfile(wishlistVisibility: pick),
    );
  }

  /// Saves a privacy choice; the row shows the account's own answer, so a
  /// failed save never looks like it worked.
  Future<void> _patch(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() save,
  ) async {
    try {
      await save();
      ref.invalidate(accountProvider);
      if (context.mounted) showDripToast(context, 'Saved');
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final me = ref.watch(myProfileProvider).value;
    final email = ref.watch(sessionProvider.select((s) => s.user?.email));
    final picks = ref.watch(onboardingProvider);
    final account = ref.watch(accountProvider).value;
    final apps = [
      for (final a in ref.watch(shoppingAppOptionsProvider)) (a.id, a.label),
    ];
    final wishlist = account?.wishlistVisibility;

    Widget part(StylePart p, String label) => SettingsRow(
      label: label,
      value: stylePartSummary(p, picks, apps: apps),
      onTap: () => context.push('/style/${p.name}'),
    );

    return ShellPage(
      child: Column(
        children: [
          DripTopBar(
            title: 'SETTINGS',
            height: 56,
            leading: BackGlyph(
              onTap: () => context.canPop() ? context.pop() : context.go('/me'),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                bottom: 24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _Me(
                  name: me?.name ?? '',
                  handle: me == null ? '' : '@${me.handle}',
                  avatar: me?.avatar ?? '',
                  onTap: () => context.go('/me'),
                  onPhoto: () => showProfilePhotoSheet(context, ref),
                ),
                const SizedBox(height: 16),
                _PlanRow(account: account),
                const _Section('How you dress'),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'Your style',
                      value: stylePartSummary(StylePart.style, picks),
                      onTap: () => context.push('/me/style'),
                    ),
                    part(StylePart.sizes, 'Sizes'),
                    part(StylePart.brands, 'Brands'),
                    SettingsRow(
                      label: 'Shopping apps',
                      value: stylePartSummary(
                        StylePart.apps,
                        picks,
                        apps: apps,
                      ),
                      last: true,
                      onTap: () => context.push('/style/apps'),
                    ),
                  ],
                ),
                const _Section('Photos of you'),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'My photos and model',
                      value: switch (account?.model.status) {
                        'ready' => 'Ready',
                        'building' => 'Being made',
                        'failed' => 'Needs a new photo',
                        'none' => 'None yet',
                        _ => null,
                      },
                      onTap: () => context.push('/me/model'),
                    ),
                    SettingsRow(
                      label: 'Selfies on this phone',
                      last: true,
                      onTap: () => context.push('/selfies'),
                    ),
                  ],
                ),
                const _Section('Who sees what'),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'My wishlist',
                      value: _audiences
                          .where((a) => a.$1 == wishlist)
                          .firstOrNull
                          ?.$2,
                      onTap: account == null
                          ? null
                          : () => _wishlist(context, ref, wishlist!),
                    ),
                    SettingsRow(
                      label: 'Private account',
                      note: 'Only followers you accept see your fits.',
                      checked: account?.isPrivate ?? false,
                      onTap: account == null
                          ? null
                          : () => _patch(
                              context,
                              ref,
                              () => ref
                                  .read(accountRepositoryProvider)
                                  .updateProfile(isPrivate: !account.isPrivate),
                            ),
                    ),
                    SettingsRow(
                      label: 'Privacy policy',
                      last: true,
                      onTap: () => context.push('/privacy'),
                    ),
                  ],
                ),
                const _Section('Look'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: ThemeBar(),
                ),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'Match the app icon',
                      note:
                          'Your home-screen icon changes the next time you '
                          'leave Drip.',
                      last: true,
                      checked: s.matchAppIcon,
                      onTap: () => notifier.setMatchAppIcon(!s.matchAppIcon),
                    ),
                  ],
                ),
                const _Section('Account'),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'Name',
                      value: me?.name ?? '',
                      onTap: () => showDisplayNameSheet(context, ref),
                    ),
                    SettingsRow(
                      label: 'Username',
                      value: me == null ? '' : '@${me.handle}',
                      onTap: () => showUsernameSheet(context, ref),
                    ),
                    SettingsRow(
                      label: 'Google account',
                      value: email ?? '',
                      last: true,
                    ),
                  ],
                ),
                const _Section('Help'),
                SettingsGroup(
                  children: [
                    SettingsRow(
                      label: 'Report a problem',
                      onTap: () => showReportBug(context, screen: 'settings'),
                    ),
                    SettingsRow(
                      label: 'Show the tips again',
                      last: !(account?.isAdmin ?? false),
                      onTap: () async {
                        await ref.read(hintsProvider.notifier).reset();
                        if (context.mounted) {
                          showDripToast(
                            context,
                            'Tips will pop up again as you explore',
                          );
                        }
                      },
                    ),
                    if (account?.isAdmin ?? false)
                      SettingsRow(
                        label: 'Review imported pieces',
                        last: true,
                        onTap: () => context.push('/admin/review'),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 4),
                  child: BigButton(
                    'Log out',
                    quiet: true,
                    onPressed: () => _logout(context, ref),
                  ),
                ),
                Center(
                  child: QuietAction(
                    'Delete my account',
                    color: AppColors.red,
                    onTap: () => _deleteAccount(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Who's signed in: tap through to the profile, or the photo to change it.
class _Me extends StatelessWidget {
  const _Me({
    required this.name,
    required this.handle,
    required this.avatar,
    required this.onTap,
    required this.onPhoto,
  });
  final String name;
  final String handle;
  final String avatar;
  final VoidCallback onTap;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Row(
      children: [
        Tap(
          onTap: onPhoto,
          semanticLabel: 'Change your profile photo',
          child: SizedBox(
            width: 68,
            height: 68,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipOval(
                  child: avatar.isEmpty
                      ? ColoredBox(color: AppColors.elevated)
                      : DripImage(avatar, logicalWidth: 68),
                ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: AppColors.cream,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.edit_rounded,
                      size: 13,
                      color: AppColors.base,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Tap(
            onTap: onTap,
            semanticLabel: '$name, $handle. Open your profile',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.display(20),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    handle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(15, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The plan and what's left of it this month.
class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.account});
  final Account? account;

  @override
  Widget build(BuildContext context) {
    final a = account?.tryOns;
    final left = a?.remaining;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LabelledTap(
        onTap: () => context.push('/plans'),
        semanticLabel:
            'Your plan, ${account?.planName ?? 'Drip'}'
            '${left == null ? '' : '. $left try-ons left this month'}',
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          decoration: BoxDecoration(
            color: p.accent,
            borderRadius: BorderRadius.circular(
              (20 * p.roundness).clamp(6, 30),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      switch (left) {
                        null => 'Your plan',
                        0 => 'No try-ons left',
                        1 => '1 try-on left',
                        _ => '$left try-ons left',
                      },
                      style: AppText.manrope(
                        18,
                        weight: FontWeight.w800,
                        color: p.onAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'You’re on the ${account?.planName ?? 'Drip'} plan',
                      style: AppText.manrope(
                        14,
                        weight: FontWeight.w600,
                        color: p.onAccent,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.onAccent),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
    child: Semantics(
      header: true,
      child: Text(text, style: AppText.manrope(17, weight: FontWeight.w800)),
    ),
  );
}

/// A rounded group of [SettingsRow]s (also used by the Your style screen).
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 2),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20 * context.palette.roundness),
      ),
      child: Column(children: children),
    );
  }
}

/// One settings line: label, optional value, chevron when it opens something.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    this.value,
    this.checked,
    this.onTap,
    this.last = false,
    this.note,
  });
  final String label;
  final String? value;

  /// A line under the label, when it needs explaining.
  final String? note;

  /// Set for an on/off setting: the row shows a switch, and a tap anywhere on
  /// it flips it.
  final bool? checked;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final row = Tap(
      onTap: onTap,
      scale: 1,
      child: Container(
        margin: const EdgeInsets.only(left: 16),
        padding: const EdgeInsets.fromLTRB(0, 12, 14, 12),
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(
                  bottom: BorderSide(
                    color: AppColors.cream.withValues(alpha: 0.07),
                  ),
                ),
        ),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final name = Text(
                    label,
                    style: AppText.manrope(15, weight: FontWeight.w600),
                  );
                  final small = AppText.manrope(
                    14,
                    color: AppColors.muted,
                    lineHeight: 19,
                  );
                  // Side by side, or the value under the name when the
                  // user's text is large.
                  if (value == null ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        if (note ?? value case final line?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2, right: 12),
                            child: Text(line, style: small),
                          ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * 0.64,
                        ),
                        child: name,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: small,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (checked != null)
              ExcludeSemantics(
                child: IgnorePointer(
                  child: DripSwitch(value: checked!, onChanged: (_) {}),
                ),
              )
            else if (onTap != null) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.dim,
              ),
            ],
          ],
        ),
      ),
    );
    return checked == null
        ? row
        : MergeSemantics(
            child: Semantics(toggled: checked, child: row),
          );
  }
}
