import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../photoshoot/picture_out.dart';
import '../social/social_controller.dart';
import 'my_profile_screen.dart';
import 'page_kit.dart';
import 'profile_view.dart';
import 'wishlist_section.dart';

/// Someone else's profile (`/u/:handle`): how they dress, all their fits
/// together, and what they'd like to be given.
class PublicProfileScreen extends ConsumerStatefulWidget {
  const PublicProfileScreen({
    super.key,
    required this.handle,
    this.wishlist = false,
  });
  final String handle;

  /// Opens on their wishlist.
  final bool wishlist;

  @override
  ConsumerState<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen> {
  late int _tab = widget.wishlist ? 1 : 0;

  Future<void> _follow(DripUser user, FollowStatus now) async {
    if (now == FollowStatus.accepted) {
      final sure = await showDripConfirm(
        context,
        title: 'Unfollow ${user.at}?',
        message: user.isPrivate
            ? "Their account is private, so you'd have to ask again."
            : 'Their new fits stop showing up in your activity.',
        confirmLabel: 'Unfollow',
      );
      if (!sure || !mounted) return;
    }
    Haptics.commit();
    try {
      await ref.read(followProvider.notifier).toggle(user);
      if (user.isPrivate) {
        ref
          ..invalidate(userProvider(user.handle))
          ..invalidate(profileFitsProvider(user.handle));
      }
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    }
  }

  Future<void> _more(DripUser user) async {
    final pick = await showDripSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: user.name,
        children: [
          ActionRow(
            icon: Icons.ios_share_rounded,
            label: 'Send this profile to someone',
            onTap: () => Navigator.of(ctx).pop('share'),
          ),
          ActionRow(
            icon: Icons.outlined_flag_rounded,
            label: 'Report',
            detail: "Tell us what's wrong. They won't know it was you",
            onTap: () => Navigator.of(ctx).pop('report'),
          ),
          ActionRow(
            icon: Icons.block_rounded,
            label: 'Block',
            detail: "You won't see each other on Drip",
            color: AppColors.red,
            onTap: () => Navigator.of(ctx).pop('block'),
          ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'share':
        final origin = shareOrigin(context);
        try {
          await SharePlus.instance.share(
            ShareParams(
              text: '${user.name} on Drip\n${profileUrl(user.handle)}',
              sharePositionOrigin: origin,
            ),
          );
        } catch (_) {
          if (mounted) showDripToast(context, "Couldn't open sharing");
        }
      case 'report':
        final text = await showDripSheet<String>(
          context,
          builder: (_) => _ReportSheet(name: user.name),
        );
        if (text == null || !mounted) return;
        await _run(
          () => ref.read(socialRepositoryProvider).report(user, text),
          "Thanks. We'll look into it",
        );
      case 'block':
        final sure = await showDripConfirm(
          context,
          title: 'Block ${user.at}?',
          message: "You'll stop following each other, and neither of you will "
              "see the other's profile or fits. They aren't told.",
          confirmLabel: 'Block',
          destructive: true,
        );
        if (!sure || !mounted) return;
        final ok = await _run(
          () => ref
              .read(socialRepositoryProvider)
              .setBlocked(user.handle, blocked: true),
          'Blocked ${user.at}',
        );
        if (!ok || !mounted) return;
        ref
          ..invalidate(accountProvider)
          ..invalidate(userProvider(user.handle));
        context.canPop() ? context.pop() : context.go('/home');
    }
  }

  Future<bool> _run(Future<void> Function() work, String done) async {
    try {
      await work();
      if (mounted) showDripToast(context, done);
      return true;
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final load = ref.watch(userProvider(widget.handle));
    final user = load.value;
    final mine = ref.watch(
      accountProvider.select((a) => a.value?.username),
    );
    if ((user?.isMe ?? false) || mine == widget.handle.toLowerCase()) {
      // It's the user: their own page does more.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/me');
      });
      return const ShellPage(child: SizedBox.shrink());
    }
    final status = user == null
        ? FollowStatus.none
        : ref.watch(followProvider)[user.handle] ?? user.followStatus;

    return ShellPage(
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (n) {
          if (_tab == 0 && n.metrics.extentAfter < 600) {
            ref.read(profileFitsProvider(widget.handle).notifier).loadMore();
          }
          return false;
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final side = profileSide(box.maxWidth);
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageHead(
                    '',
                    back: true,
                    actions: [
                      if (user != null)
                        IconAction(
                          Icons.more_horiz_rounded,
                          label: 'More about ${user.name}',
                          onTap: () => _more(user),
                        ),
                    ],
                  ),
                ),
                if (user == null)
                  SliverToBoxAdapter(
                    child: load.hasError
                        ? Trouble(
                            'Check your connection and give it another go.',
                            onRetry: () =>
                                ref.invalidate(userProvider(widget.handle)),
                          )
                        : load.isLoading
                        ? const ProfileWaiting()
                        : Blank(
                            title: "Can't find @${widget.handle}",
                            body: 'They may have changed their name, or left.',
                          ),
                  )
                else
                  ..._person(context, user, status, side, box.maxWidth),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _person(
    BuildContext context,
    DripUser user,
    FollowStatus status,
    double side,
    double width,
  ) {
    final open = user.canViewFits;
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 0, side, 0),
        sliver: SliverToBoxAdapter(
          child: ProfileHeader(
            user: user,
            actions: PillButton(
              switch (status) {
                FollowStatus.accepted => 'Following',
                FollowStatus.pending => 'Asked to follow',
                FollowStatus.none =>
                  user.isPrivate ? 'Ask to follow' : 'Follow',
              },
              semanticLabel: switch (status) {
                FollowStatus.accepted => 'Following. Tap to unfollow',
                FollowStatus.pending => 'Asked to follow. Tap to take it back',
                FollowStatus.none => null,
              },
              kind: status == FollowStatus.none
                  ? PillKind.solid
                  : PillKind.quiet,
              expand: true,
              onTap: () => _follow(user, status),
            ),
          ),
        ),
      ),
      if (!open)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side - kGutter),
          sliver: SliverToBoxAdapter(
            child: Blank(
              title: 'This one is private',
              body: status == FollowStatus.pending
                  ? "You've asked. If ${user.name} says yes, their fits show "
                        'up here.'
                  : 'Ask to follow ${user.name} to see their fits and '
                        'wishlist.',
            ),
          ),
        )
      else ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: TextTabs(
              padding: EdgeInsets.symmetric(horizontal: side),
              labels: const ['Fits', 'Wishlist'],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
          ),
        ),
        if (_tab == 0)
          _TheirFits(user: user, side: side, width: width - side * 2)
        else
          TheirWishlist(handle: user.handle, name: user.name, side: side),
      ],
    ];
  }
}

class _TheirFits extends ConsumerWidget {
  const _TheirFits({
    required this.user,
    required this.side,
    required this.width,
  });
  final DripUser user;
  final double side;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final load = ref.watch(profileFitsProvider(user.handle));
    final fits = load.value?.fits;
    if (fits == null) {
      return SliverToBoxAdapter(
        child: load.hasError
            ? Trouble(
                'Check your connection and give it another go.',
                onRetry: () =>
                    ref.invalidate(profileFitsProvider(user.handle)),
              )
            : GridWaiting(side: side),
      );
    }
    if (fits.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side - kGutter),
        sliver: SliverToBoxAdapter(
          child: Blank(
            title: 'No fits up yet',
            body: status(user),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 8, side, 0),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columnsFor(width, tile: 172),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.66,
        ),
        itemCount: fits.length,
        itemBuilder: (context, i) => Tap(
          onTap: () => context.push('/outfit/${fits[i].id}'),
          scale: 0.98,
          semanticLabel: fits[i].title,
          child: FitPicture.of(fits[i]),
        ),
      ),
    );
  }

  static String status(DripUser user) =>
      "Follow ${user.name} and you'll hear when one lands.";
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.name});
  final String name;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _text = TextEditingController();
  String? _reason;

  static const _reasons = [
    'Pretending to be someone',
    'Rude or hateful',
    'Not clothes at all',
    'Spam',
    'Something else',
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: 'Report ${widget.name}',
    lead: "What's wrong? They won't know it was you.",
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final r in _reasons)
            ChoicePill(
              r,
              selected: r == _reason,
              onTap: () => setState(() => _reason = r),
            ),
        ],
      ),
      const SizedBox(height: 12),
      DripField(
        controller: _text,
        hint: 'Anything else we should know (optional)',
        radius: 14,
        maxLines: 3,
        textStyle: AppText.manrope(15),
        padding: const EdgeInsets.all(14),
      ),
      const SizedBox(height: 16),
      PillButton(
        'Send report',
        kind: PillKind.accent,
        expand: true,
        onTap: _reason == null
            ? null
            : () => Navigator.of(context).pop(
                [
                  _reason!,
                  if (_text.text.trim().isNotEmpty) _text.text.trim(),
                ].join(': '),
              ),
      ),
    ],
  );
}
