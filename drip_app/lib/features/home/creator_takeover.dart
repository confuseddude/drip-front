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
    // What's left of the frame once the words are in.
    final picture = (height - 300).clamp(240.0, 640.0);
    return StageGround(
      tone: tone,
      child: Stack(
        children: [
          if (photo) ...[
            Positioned.fill(child: FitPicture(fit, logicalWidth: width)),
            StageShade(colour: foot),
          ],
          Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Maker(maker: maker, ink: ink),
                      const SizedBox(height: 14),
                      Tap(
                        onTap: onOpen,
                        scale: 0.99,
                        semanticLabel:
                            '${fit.title}, by ${maker.name}. Open it',
                        child: SizedBox(
                          height: picture,
                          width: double.infinity,
                          child: photo
                              ? null
                              : FitPicture(
                                  fit,
                                  logicalWidth: math.min(width, picture * 0.6),
                                ),
                        ),
                      ),
                      const SizedBox(height: 14),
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
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.manrope(
                            15,
                            color: ink.withValues(alpha: 0.86),
                            lineHeight: 22,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: StageButton(
                                'Make your own',
                                tone: tone,
                                ink: ink,
                                onTap: () => makeYourOwn(context, ref, fit),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: StageButton(
                                'Shop this fit',
                                tone: tone,
                                ink: ink,
                                quiet: true,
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
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who made it; opens their profile.
class _Maker extends StatelessWidget {
  const _Maker({required this.maker, required this.ink});
  final FitCreator maker;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final news = maker.isFollowing ? 'New from your people' : 'New on Drip';
    return Tap(
      onTap: () => context.push('/u/${maker.username}'),
      semanticLabel: '$news. ${maker.name} made this. Open their profile',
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
                    news,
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
