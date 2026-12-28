import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/tap.dart';
import '../../data/models/user.dart';
import '../hints/hints.dart';
import '../studio/colour_theory.dart';
import 'page_kit.dart';

/// The top of a profile, the user's own or anyone's: who they are, and at a
/// glance how they dress. Name, their style said in a sentence, their colours
/// as a strip of cloth, the drip score, who follows them.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.user,
    required this.actions,
    this.onAvatar,
    this.onStyle,
    this.onPalette,
    this.onFollowers,
    this.onFollowing,
    this.onFits,
  });
  final DripUser user;

  /// Edit and share, or follow.
  final Widget actions;
  final VoidCallback? onAvatar;
  final VoidCallback? onStyle;
  final VoidCallback? onPalette;
  final VoidCallback? onFollowers;
  final VoidCallback? onFollowing;
  final VoidCallback? onFits;

  @override
  Widget build(BuildContext context) {
    final style = user.styleLine;
    final sees = user.canViewFits || user.isMe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Face(user: user, onTap: onAvatar),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.display(
                      user.name.length > 14 ? 20 : 25,
                      lineHeight: user.name.length > 14 ? 24 : 29,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          user.at,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.manrope(
                            14.5,
                            color: AppColors.muted,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (user.isPrivate) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 15,
                          color: AppColors.muted,
                          semanticLabel: 'Private account',
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (style.isNotEmpty || user.isMe) ...[
          const SizedBox(height: 22),
          HintAnchor(
            id: user.isMe ? 'me.style' : 'them.style',
            child: Tap(
              onTap: onStyle,
              scale: 0.99,
              semanticLabel: style.isEmpty
                  ? 'Say what you wear'
                  : onStyle == null
                  ? style
                  : '$style. Tap to change your style',
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      style.isEmpty ? 'What do you wear? Tell us' : style,
                      style: AppText.manrope(
                        24,
                        weight: FontWeight.w800,
                        lineHeight: 30,
                        letterSpacing: -0.4,
                        color: style.isEmpty
                            ? AppColors.muted
                            : AppColors.cream,
                      ),
                    ),
                  ),
                  if (onStyle != null)
                    const SizedBox.square(
                      dimension: 48,
                      child: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (user.bio.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            user.bio,
            style: AppText.manrope(
              15,
              color: AppColors.cream.withValues(alpha: 0.82),
              lineHeight: 22,
            ),
          ),
        ],
        if (user.palette.isNotEmpty) ...[
          const SizedBox(height: 16),
          Palette(colours: user.palette, onTap: onPalette),
        ],
        const SizedBox(height: 20),
        if (sees && (user.styleScore > 0 || user.isMe)) _Score(user: user),
        const SizedBox(height: 4),
        Row(
          children: [
            _Count(user.followers, 'follower', 'followers', onFollowers),
            _Count(user.following, 'following', 'following', onFollowing),
            _Count(user.fitsCount, 'fit made', 'fits made', onFits),
          ],
        ),
        const SizedBox(height: 10),
        actions,
      ],
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.user, this.onTap});
  final DripUser user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    semanticLabel: onTap == null ? null : 'Change your profile photo',
    child: Avatar(user, size: 88),
  );
}

/// Someone's picture, or their initial on a colour of theirs.
class Avatar extends StatelessWidget {
  const Avatar(this.user, {super.key, this.size = 48});
  final DripUser user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ground = user.palette
        .where((c) => c.computeLuminance() > 0.03)
        .firstOrNull;
    final fill = ground ?? AppColors.elevated;
    final initial = user.name.isEmpty ? '?' : user.name.characters.first;
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: user.avatar.isEmpty
              ? ColoredBox(
                  color: fill,
                  child: Center(
                    child: Text(
                      initial.toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: AppText.display(
                        size * 0.42,
                        color: fill.computeLuminance() > 0.35
                            ? const Color(0xFF0E1018)
                            : AppColors.cream,
                      ),
                    ),
                  ),
                )
              : DripImage(user.avatar, logicalWidth: size),
        ),
      ),
    );
  }
}

/// Someone's colours as a strip of cloth, edge to edge, no labels.
class Palette extends StatelessWidget {
  const Palette({
    super.key,
    required this.colours,
    this.onTap,
    this.height = 46,
  });
  final List<Color> colours;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final names = {for (final c in colours.take(6)) NamedColour.of(c).name}
        .join(', ');
    return Tap(
      onTap: onTap,
      scale: 0.99,
      semanticLabel: onTap == null
          ? 'Colours: $names'
          : 'Your colours: $names. Tap for colour help',
      child: Container(
        height: math.max(height, onTap == null ? 0 : 48),
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12 * context.palette.roundness),
          border: Border.all(color: AppColors.cream.withValues(alpha: 0.12)),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12 * context.palette.roundness),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, c) in colours.take(6).indexed)
              // The first is the one they wear most.
              Expanded(
                flex: math.max(2, 6 - i * 2),
                child: ColoredBox(color: c),
              ),
          ],
        ),
      ),
    );
  }
}

/// The drip score, loud: it's the one number on the page that's earned.
class _Score extends StatelessWidget {
  const _Score({required this.user});
  final DripUser user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final none = user.styleScore == 0;
    if (none) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          'No drip score yet. Put a fit on your profile: likes on it make '
          'your score.',
          style: AppText.manrope(14.5, color: AppColors.muted, lineHeight: 21),
        ),
      );
    }
    final ink = p.onAccent;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(20, 14, 18, 16),
      decoration: BoxDecoration(
        color: p.accent,
        borderRadius: BorderRadius.circular(22 * p.roundness),
      ),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatThousands(user.styleScore),
                      style: AppText.display(54, color: ink, lineHeight: 60),
                    ),
                  ),
                ),
                if (user.rank != null)
                  Transform.rotate(
                    angle: -0.07,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#${formatThousands(user.rank!)} on Drip',
                        style: AppText.manrope(
                          14,
                          weight: FontWeight.w800,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              'Drip score',
              style: AppText.manrope(16, weight: FontWeight.w800, color: ink),
            ),
            if (user.isMe)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Likes on your fits make it. Recent ones count more.',
                  style: AppText.manrope(
                    13.5,
                    weight: FontWeight.w600,
                    lineHeight: 19,
                    color: ink.withValues(alpha: 0.82),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.n, this.one, this.many, this.onTap);
  final int n;
  final String one;
  final String many;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final word = n == 1 ? one : many;
    return Expanded(
      child: Tap(
        onTap: onTap,
        semanticLabel: '$n $word',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatCount(n),
                maxLines: 1,
                style: AppText.manrope(
                  21,
                  weight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  word,
                  maxLines: 1,
                  style: AppText.manrope(
                    13.5,
                    color: AppColors.muted,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Side margin that keeps a profile readable on a tablet.
double profileSide(double width) => width > 760 ? (width - 720) / 2 : kGutter;
