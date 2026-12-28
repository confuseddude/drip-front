import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/tap.dart';
import '../../data/api/api_client.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import 'social_controller.dart';

/// Who follows the user, with anyone waiting to be let in at the top.
class FollowersScreen extends ConsumerWidget {
  const FollowersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(peopleProvider(PeopleList.requests)).value;
    return _PeoplePage(
      title: 'Followers',
      list: PeopleList.followers,
      above: [
        if (waiting != null && waiting.users.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              'Asking to follow you',
              style: AppText.manrope(17, weight: FontWeight.w800),
            ),
          ),
          for (final u in waiting.users)
            PersonRow(u, action: RequestButtons(u)),
          const SizedBox(height: 22),
        ],
      ],
      empty: const Blank(
        title: 'No followers yet',
        body:
            'Put a fit on your profile and send it to a friend. That '
            'usually starts it.',
      ),
      action: (user) => IconAction(
        Icons.more_horiz_rounded,
        label: 'More about ${user.name}',
        onTap: () => _remove(context, ref, user),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    DripUser user,
  ) async {
    final go = await showDripConfirm(
      context,
      title: 'Remove ${user.at}?',
      message: "They'll stop following you. They aren't told.",
      confirmLabel: 'Remove',
    );
    if (!go || !context.mounted) return;
    try {
      await ref.read(socialRepositoryProvider).removeFollower(user.handle);
      ref.read(peopleProvider(PeopleList.followers).notifier).drop(user.handle);
      ref.invalidate(accountProvider);
    } on ApiException catch (e) {
      if (context.mounted) showDripToast(context, e.friendly);
    }
  }
}

/// Who the user follows.
class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context) => _PeoplePage(
    title: 'Following',
    list: PeopleList.following,
    empty: Blank(
      title: 'Following nobody yet',
      body:
          "Tap the name on a fit you like in the Scroll. If their taste is "
          'yours, follow them and hear when the next one lands.',
      action: 'Open the Scroll',
      onAction: () => context.go('/scroll'),
    ),
    action: FollowButton.new,
  );
}

class _PeoplePage extends ConsumerWidget {
  const _PeoplePage({
    required this.title,
    required this.list,
    required this.empty,
    required this.action,
    this.above = const [],
  });
  final String title;
  final PeopleList list;
  final Widget empty;
  final Widget Function(DripUser) action;
  final List<Widget> above;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final load = ref.watch(peopleProvider(list));
    final people = load.value?.users;
    return ShellPage(
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) {
            ref.read(peopleProvider(list).notifier).loadMore();
          }
          return false;
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final side = profileSide(box.maxWidth);
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: PageHead(title, back: true)),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  sliver: SliverList.list(children: above),
                ),
                if (people == null)
                  SliverToBoxAdapter(
                    child: load.hasError
                        ? Trouble(
                            'Check your connection and give it another go.',
                            onRetry: () => ref.invalidate(peopleProvider(list)),
                          )
                        : const PeopleWaiting(),
                  )
                else if (people.isEmpty)
                  SliverToBoxAdapter(child: empty)
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: SliverList.builder(
                      itemCount: people.length,
                      itemBuilder: (context, i) =>
                          PersonRow(people[i], action: action(people[i])),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Someone in a list: face, name, username. Tap for their profile.
class PersonRow extends StatelessWidget {
  const PersonRow(this.user, {super.key, this.action});
  final DripUser user;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Tap(
          onTap: () => context.push('/u/${user.handle}'),
          scale: 0.99,
          semanticLabel: '${user.name}, ${user.at}',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Avatar(user, size: 52),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.manrope(16, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        user.at,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.manrope(14, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (action != null) ...[const SizedBox(width: 8), action!],
    ],
  );
}

/// Follow, asked, following: one tap either way.
class FollowButton extends ConsumerWidget {
  const FollowButton(this.user, {super.key});
  final DripUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (user.isMe) return const SizedBox.shrink();
    final now = ref.watch(followProvider)[user.handle] ?? user.followStatus;
    return PillButton(
      switch (now) {
        FollowStatus.accepted => 'Following',
        FollowStatus.pending => 'Asked',
        FollowStatus.none => 'Follow',
      },
      semanticLabel: switch (now) {
        FollowStatus.accepted => 'Unfollow ${user.name}',
        FollowStatus.pending => 'Take back your request to ${user.name}',
        FollowStatus.none => 'Follow ${user.name}',
      },
      kind: now == FollowStatus.none ? PillKind.solid : PillKind.quiet,
      onTap: () async {
        Haptics.commit();
        try {
          await ref.read(followProvider.notifier).toggle(user);
        } on ApiException catch (e) {
          if (context.mounted) showDripToast(context, e.friendly);
        }
      },
    );
  }
}

/// Lets someone follow the user, or doesn't.
class RequestButtons extends ConsumerStatefulWidget {
  const RequestButtons(this.user, {super.key, this.onDone});
  final DripUser user;
  final VoidCallback? onDone;

  @override
  ConsumerState<RequestButtons> createState() => _RequestButtonsState();
}

class _RequestButtonsState extends ConsumerState<RequestButtons> {
  bool _busy = false;

  Future<void> _answer({required bool accept}) async {
    setState(() => _busy = true);
    Haptics.commit();
    try {
      await answerFollowRequest(ref, widget.user.handle, accept: accept);
      widget.onDone?.call();
    } on ApiException catch (e) {
      if (mounted) showDripToast(context, e.friendly);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconAction(
        Icons.close_rounded,
        label: "Don't let ${widget.user.name} follow you",
        onTap: _busy ? null : () => _answer(accept: false),
      ),
      PillButton(
        'Let in',
        semanticLabel: 'Let ${widget.user.name} follow you',
        kind: PillKind.solid,
        busy: _busy,
        onTap: () => _answer(accept: true),
      ),
    ],
  );
}

/// A few blank rows while a list of people loads.
class PeopleWaiting extends StatelessWidget {
  const PeopleWaiting({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: kGutter),
    child: ShimmerScope(
      child: Column(
        children: [
          for (var i = 0; i < 5; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Skeleton(width: 52, height: 52, radius: 26),
                  SizedBox(width: 13),
                  Skeleton(width: 150, height: 18, radius: 6),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
