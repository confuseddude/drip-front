import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/mock/mock_content.dart';
import '../../data/models/notice.dart';
import '../../data/providers.dart';
import '../bag/bag_controller.dart';
import '../bag/bag_sheet.dart';
import '../hints/hints.dart';
import '../tryon/tryon_queue.dart';
import '../tryon/tryon_tray.dart';

/// What's under the bell. Real activity only; an older server (or no signal)
/// simply has none.
final noticesProvider = FutureProvider<List<Notice>>((ref) async {
  try {
    return await ref.watch(feedRepositoryProvider).notices();
  } catch (_) {
    return const [];
  }
});

/// The bell at the top right of Home. It opens a menu of what's new and
/// every tool; a dot says there's something unread.
class BellButton extends ConsumerWidget {
  const BellButton({super.key});

  void _open(BuildContext context) {
    Haptics.tick();
    final box = context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(box.size.bottomRight(Offset.zero));
    final page = GoRouter.of(context);
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close the menu',
      barrierColor: const Color(0x73000000),
      transitionDuration: Motion.dur(context, Motion.nav),
      pageBuilder: (_, _, _) => _BellMenu(anchor: at, router: page),
      transitionBuilder: (ctx, a, _, child) {
        final t = CurvedAnimation(
          parent: a,
          curve: Motion.out,
          reverseCurve: Curves.easeIn,
        );
        final size = MediaQuery.sizeOf(ctx);
        return FadeTransition(
          opacity: t,
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(t),
            // It grows out of the bell.
            alignment: Alignment(
              at.dx / size.width * 2 - 1,
              at.dy / size.height * 2 - 1,
            ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      noticesProvider.select((n) => n.value?.any((x) => !x.read) ?? false),
    );
    final making = ref.watch(
      tryOnQueueProvider.select((q) => q.value?.busy ?? false),
    );
    return HintAnchor(
      id: 'home.tools',
      child: GlassIconButton(
        semanticLabel: unread
            ? 'Notifications and tools. Something new'
            : 'Notifications and tools',
        onTap: () => _open(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.notifications_none_rounded,
              size: 23,
              color: AppColors.cream,
            ),
            if (unread || making)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: context.palette.accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.palette.ground,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BellMenu extends ConsumerStatefulWidget {
  const _BellMenu({required this.anchor, required this.router});
  final Offset anchor;
  final GoRouter router;

  @override
  ConsumerState<_BellMenu> createState() => _BellMenuState();
}

class _BellMenuState extends ConsumerState<_BellMenu> {
  @override
  void initState() {
    super.initState();
    // Seen now: the dot goes the next time the list is read.
    final repo = ref.read(feedRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(noticesProvider).value?.any((n) => !n.read) ?? false) {
      repo
          .markNoticesRead()
          .then((_) => container.invalidate(noticesProvider))
          .ignore();
    }
  }

  void _go(String path) {
    Navigator.of(context).pop();
    widget.router.push(path);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = MediaQuery.sizeOf(context);
    final notices = ref.watch(noticesProvider).value ?? const <Notice>[];
    final queue = ref.watch(tryOnQueueProvider).value;
    final bag = ref.watch(bagProvider).length;
    final waiting = (queue?.waiting.length ?? 0) + (queue?.held.length ?? 0);
    final width = (size.width - 24).clamp(0.0, 372.0);
    final top = widget.anchor.dy + 8;
    return Stack(
      children: [
        Positioned(
          top: top,
          right: size.width - widget.anchor.dx,
          width: width,
          child: Material(
            type: MaterialType.transparency,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    size.height -
                    top -
                    MediaQuery.viewPaddingOf(context).bottom -
                    16,
              ),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(26 * p.roundness),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x80000000),
                      blurRadius: 40,
                      offset: Offset(0, 16),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (waiting > 0)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: _QueueLine(),
                        ),
                      if (notices.isEmpty && waiting == 0)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          child: Text(
                            'All quiet. News about your fits lands here.',
                            style: AppText.manrope(
                              14,
                              color: AppColors.muted,
                              lineHeight: 21,
                            ),
                          ),
                        ),
                      for (final n in notices.take(3))
                        _NoticeRow(
                          notice: n,
                          onTap: () => _go(n.path ?? '/activity'),
                        ),
                      if (notices.length > 3)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: TextAction(
                            'See everything',
                            onTap: () => _go('/activity'),
                          ),
                        ),
                      Divider(
                        height: 17,
                        indent: 20,
                        endIndent: 20,
                        color: AppColors.cream.withValues(alpha: 0.1),
                      ),
                      _Tool(
                        'Try-ons',
                        icon: Icons.checkroom_rounded,
                        trailing: waiting > 0
                            ? '$waiting on the way'
                            : (queue?.ready.isNotEmpty ?? false)
                            ? '${queue!.ready.length}'
                            : null,
                        onTap: () => _go('/tryons'),
                      ),
                      _Tool(
                        'Photo studio',
                        icon: Icons.photo_camera_back_outlined,
                        onTap: () => _go('/photoshoot'),
                      ),
                      _Tool(
                        'Taylor, your stylist',
                        image: MockContent.taylorAvatar,
                        onTap: () => _go('/stylist'),
                      ),
                      _Tool(
                        'Selfie coordinator',
                        icon: Icons.face_retouching_natural_outlined,
                        onTap: () => _go('/selfie'),
                      ),
                      _Tool(
                        'Colour theory',
                        icon: Icons.palette_outlined,
                        onTap: () => _go('/me/colour-theory'),
                      ),
                      _Tool(
                        'Shop list',
                        icon: Icons.shopping_bag_outlined,
                        trailing: bag > 0 ? '$bag' : null,
                        onTap: () {
                          final nav = Navigator.of(context);
                          final app = nav.context;
                          nav.pop();
                          showBagSheet(app);
                        },
                      ),
                      _Tool(
                        'Style quiz',
                        icon: Icons.style_outlined,
                        onTap: () => _go('/quiz'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The try-on being made, at the top of the menu.
class _QueueLine extends ConsumerWidget {
  const _QueueLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final line = ref.watch(trayLineProvider);
    if (line == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(16 * context.palette.roundness),
      child: ColoredBox(
        color: AppColors.elevated,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Text(
                line.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.manrope(14.5, weight: FontWeight.w700),
              ),
            ),
            if (line.busy) const WorkingLine(),
          ],
        ),
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.notice, required this.onTap});
  final Notice notice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final avatar = notice.avatar;
    return Tap(
      onTap: onTap,
      semanticLabel: notice.text,
      scale: 0.985,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
          child: Row(
            children: [
              if (avatar != null && avatar.isNotEmpty)
                DripAvatar(avatar, size: 40)
              else
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.elevated,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (notice.path?.startsWith('/u') ?? false) ||
                            notice.path == '/activity'
                        ? Icons.person_rounded
                        : Icons.checkroom_rounded,
                    size: 19,
                    color: AppColors.cream,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  notice.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.manrope(
                    14,
                    weight: notice.read ? FontWeight.w500 : FontWeight.w700,
                    lineHeight: 19,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatAgo(notice.at).toLowerCase(),
                style: AppText.manrope(12, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool(
    this.label, {
    required this.onTap,
    this.icon,
    this.image,
    this.trailing,
  });
  final String label;
  final IconData? icon;
  final String? image;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: trailing == null ? label : '$label, $trailing',
      scale: 0.985,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: image != null
                    ? DripAvatar(image!, size: 32)
                    : Icon(icon, size: 24, color: AppColors.cream),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: AppText.manrope(16, weight: FontWeight.w700),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: AppText.manrope(13, color: AppColors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
