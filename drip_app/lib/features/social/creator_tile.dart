import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import 'social_controller.dart';

/// One person in a list of results: picture, handle, and a line about their
/// style when they've written one.
class CreatorTile extends ConsumerWidget {
  const CreatorTile({super.key, required this.handle});
  final String handle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider(handle)).value;
    final line = user?.tagline ?? '';
    return Tap(
      onTap: () => context.push('/u/$handle'),
      semanticLabel: '@$handle',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: [
            ClipOval(
              child: SizedBox.square(
                dimension: 46,
                child: (user?.avatar ?? '').isEmpty
                    ? ColoredBox(
                        color: AppColors.elevated,
                        child: Center(
                          child: Text(
                            handle.isEmpty ? '' : handle[0].toUpperCase(),
                            textScaler: TextScaler.noScaling,
                            style: AppText.manrope(18, weight: FontWeight.w800),
                          ),
                        ),
                      )
                    : DripImage(user!.avatar, logicalWidth: 46),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '@$handle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.manrope(15, weight: FontWeight.w700),
                  ),
                  if (line.isNotEmpty)
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.manrope(13, color: AppColors.muted),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
