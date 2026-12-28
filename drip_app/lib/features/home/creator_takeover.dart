import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/fit_stage.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/outfit.dart';
import '../../data/models/stylist.dart';
import '../outfits/shop_sheet.dart';
import '../studio/studio_controller.dart';

/// The fit to give the frame to: the newest from someone the user follows,
/// else from anyone. Null when nobody has posted one, and Home shows nothing.
Outfit? creatorFit(List<Outfit> fits) {
  Outfit? any;
  for (final f in fits) {
    final c = f.creator;
    if (c == null) continue;
    if (c.isFollowing) return f;
    any ??= f;
  }
  return any;
}

/// Puts [fit]'s pieces on the Studio canvas and opens it. Pieces that belong
/// to its creator stay with them, and it says so.
void makeYourOwn(BuildContext context, WidgetRef ref, Outfit fit) {
  final studio = ref.read(studioProvider.notifier);
  final usable = [
    for (final p in fit.pieces)
      if (p.id != null && (p.image?.isNotEmpty ?? false)) p,
  ];
  if (usable.isEmpty) {
    showDripToast(
      context,
      "These pieces are all theirs, so there's nothing to start from.",
    );
    return;
  }
  studio.reset();
  for (final p in usable) {
    final category = StudioSlots.label(p.slot.toLowerCase());
    studio
      ..setCategory(category)
      ..select(
        StudioPiece(
          id: p.id!,
          name: p.name,
          category: category,
          image: p.image!,
          price: p.price,
          brand: p.brand.isEmpty ? null : p.brand,
          subcategory: p.subcategory,
          buyUrl: p.buyUrl,
        ),
      );
  }
  context.push('/studio/builder');
  if (usable.length < fit.pieces.length) {
    final n = fit.pieces.length - usable.length;
    showDripToast(
      context,
      n == 1
          ? "One piece is their own, so it isn't here. Swap in yours."
          : "$n pieces are their own, so they aren't here. Swap in yours.",
    );
  }
}

/// "New from your people": one creator's fit takes the whole frame. Who made
/// it, then make your own or shop it.
class CreatorTakeover extends ConsumerWidget {
  const CreatorTakeover({
    super.key,
    required this.fit,
    required this.height,
    required this.onOpen,
  });
  final Outfit fit;
  final double height;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final maker = fit.creator!;
    final tone = StageTone.of(p, tint: fit.tint);
    final photo = !fit.isCollage;
    final ink = photo ? AppColors.cream : tone.ink;
    final foot = photo ? p.ground : tone.ground;
    final width = MediaQuery.sizeOf(context).width;
    final line = fit.caption?.trim().isNotEmpty ?? false
        ? fit.caption!.trim()
        : fit.description;
    return SizedBox(
      height: height,
      child: StageGround(
        tone: tone,
        child: Stack(
          children: [
            Positioned.fill(
              top: photo ? 0 : 92,
              bottom: photo ? 0 : 190,
              child: Tap(
                onTap: onOpen,
                scale: 0.995,
                semanticLabel: '${fit.title}, by ${maker.name}. Open it',
                child: FitPicture(
                  fit,
                  logicalWidth: photo
                      ? width
                      : math.min(width, (height - 282) * 0.6),
                ),
              ),
            ),
            if (photo)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 150,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          foot.withValues(alpha: 0.8),
                          foot.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 20,
              right: 20,
              top: 20,
              child: Tap(
                onTap: () => context.push('/u/${maker.username}'),
                semanticLabel:
                    '${maker.isFollowing ? 'New from your people' : 'New on '
                              'Drip'}. ${maker.name} made this. Open their '
                    'profile',
                scale: 0.985,
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      if (maker.avatarUrl?.isNotEmpty ?? false)
                        DripAvatar(maker.avatarUrl!, size: 52)
                      else
                        _Initial(maker.name, ink: ink),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              maker.isFollowing
                                  ? 'New from your people'
                                  : 'New on Drip',
                              style: AppText.manrope(
                                13,
                                color: ink.withValues(alpha: 0.8),
                              ),
                            ),
                            Text(
                              '${maker.name} made this',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.manrope(
                                19,
                                weight: FontWeight.w800,
                                color: ink,
                                lineHeight: 24,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      foot.withValues(alpha: 0.97),
                      foot.withValues(alpha: 0),
                    ],
                    stops: const [0.6, 1],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 56, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fit.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(28, color: ink, lineHeight: 32),
                      ),
                      if (line != null && line != fit.title) ...[
                        const SizedBox(height: 6),
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.manrope(
                            15,
                            color: ink.withValues(alpha: 0.86),
                            lineHeight: 22,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: _TakeoverButton(
                              'Make your own',
                              ink: ink,
                              ground: foot,
                              filled: true,
                              onTap: () => makeYourOwn(context, ref, fit),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TakeoverButton(
                              'Shop this fit',
                              ink: ink,
                              ground: foot,
                              onTap: () => showShopSheet(
                                context,
                                fit,
                                onFullBreakdown: () =>
                                    context.push('/outfit/${fit.id}'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// The two ways on, in the frame's own ink so they belong to the picture
/// (the screen's one accent button is above, on today's pick).
class _TakeoverButton extends StatelessWidget {
  const _TakeoverButton(
    this.label, {
    required this.ink,
    required this.ground,
    required this.onTap,
    this.filled = false,
  });
  final String label;
  final Color ink;
  final Color ground;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: label,
      scale: 0.97,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? ink : null,
          borderRadius: BorderRadius.circular(16 * context.palette.roundness),
          border: Border.all(color: ink, width: 1.5),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppText.manrope(
            15,
            weight: FontWeight.w800,
            color: filled ? ground : ink,
          ),
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial(this.name, {required this.ink});
  final String name;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final letter = name.replaceFirst('@', '');
    return Container(
      width: 52,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Text(
        letter.isEmpty ? 'd' : letter[0].toUpperCase(),
        style: AppText.manrope(21, weight: FontWeight.w800, color: ink),
      ),
    );
  }
}
