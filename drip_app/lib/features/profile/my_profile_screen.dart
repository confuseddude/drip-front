import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/skeleton.dart';
import '../../data/models/studio.dart';
import '../../data/models/tryon.dart';
import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../routing/main_shell.dart';
import '../activity/activity_controller.dart';
import '../outfits/outfit_controller.dart';
import '../photoshoot/photo_tile.dart';
import '../photoshoot/picture_out.dart';
import '../social/social_controller.dart';
import '../studio/studio_home_screen.dart';
import '../tryon/tryon_queue.dart';
import 'page_kit.dart';
import 'profile_edit.dart';
import 'profile_view.dart';
import 'wishlist_section.dart';

/// The user's own profile, the way others see it, plus what only they do:
/// their unpublished fits, their pictures, and the way to change things.
class MyProfileScreen extends ConsumerStatefulWidget {
  const MyProfileScreen({super.key});

  @override
  ConsumerState<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends ConsumerState<MyProfileScreen> {
  int _tab = 0;

  Future<void> _refresh() async {
    ref
      ..invalidate(accountProvider)
      ..invalidate(libraryProvider)
      ..invalidate(wishlistProvider)
      ..invalidate(activityProvider);
    try {
      await ref.read(myProfileProvider.future);
    } catch (_) {
      // The page says so.
    }
  }

  Future<void> _share(DripUser me) async {
    if (ref.read(accountProvider).value?.username == null) {
      // Without one there's no page to send.
      await showUsernameSheet(context, ref);
      return;
    }
    final origin = shareOrigin(context);
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'My fits on Drip\n${profileUrl(me.handle)}',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) showDripToast(context, "Couldn't open sharing");
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);
    final unread = (ref.watch(activityProvider).value?.unread ?? 0) > 0;
    final me = profile.value;

    return ShellPage(
      child: RefreshIndicator(
        color: context.palette.accent,
        backgroundColor: AppColors.surface,
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = profileSide(box.maxWidth);
            final width = box.maxWidth - side * 2;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageHead(
                    'You',
                    actions: [
                      IconAction(
                        Icons.notifications_none_rounded,
                        label: unread ? 'Activity, something new' : 'Activity',
                        dot: unread,
                        onTap: () => context.push('/activity'),
                      ),
                      IconAction(
                        Icons.settings_outlined,
                        label: 'Settings',
                        onTap: () => context.push('/settings'),
                      ),
                    ],
                  ),
                ),
                if (me == null)
                  SliverToBoxAdapter(
                    child: profile.hasError
                        ? Trouble(
                            'Check your connection and give it another go.',
                            onRetry: () => ref.invalidate(myProfileProvider),
                          )
                        : const ProfileWaiting(),
                  )
                else ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 8, side, 0),
                    sliver: SliverToBoxAdapter(
                      child: ProfileHeader(
                        user: me,
                        onAvatar: () => showProfilePhotoSheet(context, ref),
                        onStyle: () => context.push('/me/style'),
                        onPalette: () => context.push('/me/colour-theory'),
                        onFollowers: () => context.push('/followers'),
                        onFollowing: () => context.push('/following'),
                        actions: Row(
                          children: [
                            Expanded(
                              child: PillButton(
                                'Edit profile',
                                expand: true,
                                onTap: () => showEditProfileSheet(context, ref),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: PillButton(
                                'Share it',
                                expand: true,
                                onTap: () => _share(me),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 8),
                      child: TextTabs(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        labels: const ['Fits', 'Wishlist', 'Pictures'],
                        index: _tab,
                        onChanged: (i) => setState(() => _tab = i),
                      ),
                    ),
                  ),
                  switch (_tab) {
                    0 => _MyFits(side: side, width: width),
                    1 => MyWishlist(side: side),
                    _ => _MyPictures(side: side, width: width),
                  },
                ],
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 28 + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A person's public page on the web.
String profileUrl(String handle) {
  const base = Env.shareBaseUrl;
  final root = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  return '$root/u/$handle';
}

/// Every fit the user has made. The ones on their profile carry a globe.
class _MyFits extends ConsumerWidget {
  const _MyFits({required this.side, required this.width});
  final double side;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final fits = lib.value?.mine;
    if (fits == null) {
      return SliverToBoxAdapter(
        child: lib.hasError
            ? Trouble(
                'Check your connection and give it another go.',
                onRetry: () => ref.invalidate(libraryProvider),
              )
            : GridWaiting(side: side),
      );
    }
    if (fits.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side - kGutter),
        sliver: SliverToBoxAdapter(
          child: Blank(
            title: 'Your fits go here',
            body: 'Build one in the Studio and put it on your profile. This '
                'is what people see when they look you up.',
            action: 'Build a fit',
            onAction: () => context.push('/studio/builder'),
          ),
        ),
      );
    }
    // What others can see comes first.
    final sorted = <UserFit>[
      ...fits.where((f) => f.published),
      ...fits.where((f) => !f.published),
    ];
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 8, side, 0),
      sliver: StudioFitGrid(fits: sorted, width: width),
    );
  }
}

/// Try-ons and photo-studio pictures. Only ever shown to the user.
class _MyPictures extends ConsumerWidget {
  const _MyPictures({required this.side, required this.width});
  final double side;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(tryOnQueueProvider);
    final jobs = queue.value?.jobs ?? const <TryOnJob>[];
    if (!queue.hasValue) {
      return SliverToBoxAdapter(
        child: queue.hasError
            ? Trouble(
                'Check your connection and give it another go.',
                onRetry: () => ref.invalidate(tryOnQueueProvider),
              )
            : GridWaiting(side: side),
      );
    }
    if (jobs.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side - kGutter),
        sliver: SliverToBoxAdapter(
          child: Blank(
            title: 'No pictures of you yet',
            body: 'Try a fit on, or take one to the photo studio. Only you '
                'can see what lands here.',
            action: 'Open the photo studio',
            onAction: () => context.push('/photoshoot'),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 8, side, 0),
      sliver: PhotoGrid(jobs: jobs, width: width),
    );
  }
}

/// The shape of a profile while it loads.
class ProfileWaiting extends StatelessWidget {
  const ProfileWaiting({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(kGutter, 12, kGutter, 0),
    child: ShimmerScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Skeleton(width: 88, height: 88, radius: 44),
              SizedBox(width: 16),
              Skeleton(width: 150, height: 26, radius: 8),
            ],
          ),
          SizedBox(height: 24),
          Skeleton(height: 30, radius: 8),
          SizedBox(height: 18),
          Skeleton(height: 46, radius: 12),
          SizedBox(height: 18),
          Skeleton(height: 120, radius: 22),
        ],
      ),
    ),
  );
}

/// Two fit-shaped blocks while a grid loads.
class GridWaiting extends StatelessWidget {
  const GridWaiting({super.key, this.side = kGutter});
  final double side;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(side, 8, side, 0),
    child: const ShimmerScope(
      child: Row(
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 0.68,
              child: Skeleton(radius: 18),
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: AspectRatio(
              aspectRatio: 0.68,
              child: Skeleton(radius: 18),
            ),
          ),
        ],
      ),
    ),
  );
}
