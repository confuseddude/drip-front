import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/notification.dart';
import '../../routing/main_shell.dart';
import '../profile/page_kit.dart';
import '../profile/profile_view.dart';
import '../social/followers_screen.dart';
import 'activity_controller.dart';

/// What's been going on: who followed, who liked a fit, who's asking to
/// follow, new fits from people the user follows.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  /// What was new when the page opened, so it stays marked while it's read.
  Set<String>? _new;

  @override
  Widget build(BuildContext context) {
    final load = ref.watch(activityProvider);
    final feed = load.value;
    if (feed != null && _new == null) {
      _new = {
        for (final a in feed.items)
          if (!a.isRead) a.id,
      };
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(activityProvider.notifier).seen();
      });
    }
    return ShellPage(
      child: RefreshIndicator(
        color: context.palette.accent,
        backgroundColor: AppColors.surface,
        onRefresh: () async {
          _new = null;
          ref.invalidate(activityProvider);
          try {
            await ref.read(activityProvider.future);
          } catch (_) {
            // The page says so.
          }
        },
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) {
              ref.read(activityProvider.notifier).loadMore();
            }
            return false;
          },
          child: LayoutBuilder(
            builder: (context, box) {
              final side = profileSide(box.maxWidth);
              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverToBoxAdapter(
                    child: PageHead('Activity', back: true),
                  ),
                  if (feed == null)
                    SliverToBoxAdapter(
                      child: load.hasError
                          ? Trouble(
                              'Check your connection and give it another go.',
                              onRetry: () => ref.invalidate(activityProvider),
                            )
                          : const PeopleWaiting(),
                    )
                  else if (feed.items.isEmpty)
                    SliverToBoxAdapter(
                      child: Blank(
                        title: 'All quiet',
                        body:
                            'Likes, new followers and fits from people you '
                            'follow turn up here.',
                        action: 'Build a fit',
                        onAction: () => context.push('/studio/builder'),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      sliver: SliverList.builder(
                        itemCount: feed.items.length,
                        itemBuilder: (context, i) => _Line(
                          item: feed.items[i],
                          isNew: _new?.contains(feed.items[i].id) ?? false,
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// "2h", "3 days", said short.
String since(DateTime? t, {DateTime? now}) {
  if (t == null) return '';
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'yesterday';
  if (d.inDays < 14) return '${d.inDays} days ago';
  return '${d.inDays ~/ 7} weeks ago';
}

class _Line extends ConsumerWidget {
  const _Line({required this.item, required this.isNew});
  final ActivityItem item;
  final bool isNew;

  static String _words(ActivityItem a) => switch (a.type) {
    ActivityType.newFit => 'put up a new fit',
    ActivityType.liked => 'likes your fit',
    ActivityType.followed => 'follows you now',
    ActivityType.followRequest =>
      a.requestPending ? 'wants to follow you' : 'asked to follow you',
    ActivityType.followAccepted => 'said yes. You can see their fits',
    ActivityType.milestone => switch (a.data['likes'] ?? a.data['count']) {
      final num n => 'Your fit reached ${n.toInt()} likes',
      _ => 'Your fit is doing well',
    },
    ActivityType.other => '',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = _words(item);
    final who = item.actor;
    // A kind this build doesn't know: nothing sensible to say.
    if (words.isEmpty) return const SizedBox.shrink();
    final to = item.fitId != null && item.type != ActivityType.followed
        ? '/outfit/${item.fitId}'
        : who == null
        ? null
        : '/u/${who.handle}';
    final when = since(item.createdAt);
    // With large text the two answers go under the words.
    final under = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Flex(
      direction: under ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: under
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.center,
      mainAxisSize: under ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Flexible(
          flex: under ? 0 : 1,
          fit: FlexFit.tight,
          child: Tap(
            onTap: to == null ? null : () => context.push(to),
            scale: 0.99,
            semanticLabel:
                '${isNew ? 'New. ' : ''}${who?.name ?? ''} $words. $when',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    child: isNew
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: context.palette.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                        : null,
                  ),
                  if (who != null)
                    Avatar(who, size: 48)
                  else
                    const SizedBox.square(
                      dimension: 48,
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 26,
                        color: AppColors.cream,
                      ),
                    ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              if (who != null)
                                TextSpan(
                                  text: '${who.name} ',
                                  style: AppText.manrope(
                                    15,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              TextSpan(text: words),
                            ],
                          ),
                          style: AppText.manrope(15, lineHeight: 20),
                        ),
                        if (when.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              when,
                              style: AppText.manrope(
                                13,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (item.fitImage != null) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 46,
                      height: 58,
                      child: FitPicture(image: item.fitImage!, radius: 9),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (item.requestPending && who != null)
          RequestButtons(
            who,
            onDone: () => ref.read(activityProvider.notifier).answered(item.id),
          ),
      ],
    );
  }
}
