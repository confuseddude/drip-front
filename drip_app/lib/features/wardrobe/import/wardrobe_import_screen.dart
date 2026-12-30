import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/overlays.dart';
import '../../../core/widgets/tap.dart';
import '../../onboarding/onboarding_widgets.dart' show Enter;
import '../../profile/page_kit.dart';
import 'import_art.dart';
import 'import_controller.dart';
import 'photo_check.dart';

/// "Welcome to your wardrobe": the user shares outfit photos and Drip builds
/// the wardrobe they already own. One screen walks the whole way: what
/// photos work best → pick (the system picker, up to 50) → the phone's
/// checks → upload → "we're on it, keep exploring" → done. No review step:
/// the pieces land in the wardrobe by themselves, and a bad cut-out can be
/// reported from its page.
class WardrobeImportScreen extends ConsumerWidget {
  const WardrobeImportScreen({super.key});

  void _close(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/wardrobe');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(wardrobeImportProvider);
    final ctrl = ref.read(wardrobeImportProvider.notifier);
    ref.listen(wardrobeImportProvider.select((r) => r.error), (_, error) {
      if (error != null && run.phase == ImportPhase.idle) {
        showDripToast(context, error);
      }
    });

    final Widget body = switch (run.phase) {
      ImportPhase.idle => _Welcome(onPick: ctrl.pick),
      ImportPhase.checking || ImportPhase.ready => _Checking(
        run: run,
        onSend: () => ctrl.start(),
        onRepick: ctrl.pick,
      ),
      ImportPhase.uploading => _Uploading(run: run),
      ImportPhase.processing => _Working(run: run),
      ImportPhase.done => _Finished(run: run, onAgain: ctrl.dismiss),
      ImportPhase.failed || ImportPhase.unavailable => _Problem(
        run: run,
        onRetry: () => ctrl.start(),
        onPreview: () => ctrl.start(preview: true),
        onReset: ctrl.dismiss,
      ),
    };

    return Scaffold(
      backgroundColor: AppColors.base,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
              child: Row(
                children: [
                  Tap(
                    semanticLabel: 'Close',
                    scale: 0.9,
                    onTap: () => _close(context),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: AppColors.cream,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (run.preview)
                    Text(
                      'Preview, nothing is added',
                      style: AppText.manrope(13, color: AppColors.muted),
                    ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.dur(context, Motion.content),
                switchInCurve: Motion.out,
                child: KeyedSubtree(
                  key: ValueKey(_stage(run.phase)),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Checking and ready share a page (the grid just settles).
  static String _stage(ImportPhase p) => switch (p) {
    ImportPhase.checking || ImportPhase.ready => 'check',
    ImportPhase.failed || ImportPhase.unavailable => 'problem',
    _ => p.name,
  };
}

/// A scrolling page with its actions pinned at the bottom.
class _Page extends StatelessWidget {
  const _Page({required this.content, required this.actions});
  final List<Widget> content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            children: content,
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottom > 0 ? 8 : 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: actions),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.body});
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppText.display(26, lineHeight: 31)),
        ),
        if (body != null) ...[
          const SizedBox(height: 10),
          Text(
            body!,
            style: AppText.manrope(15, color: AppColors.muted, lineHeight: 22),
          ),
        ],
      ],
    );
  }
}

/// A quiet text button under the main one.
class _Secondary extends StatelessWidget {
  const _Secondary(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    semanticLabel: label,
    child: SizedBox(
      height: 48,
      child: Center(
        child: Text(label, style: AppText.manrope(15, weight: FontWeight.w700)),
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);
  final double value;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: AppColors.deep)),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.clamp(0.0, 1.0)),
              duration: Motion.dur(context, Motion.content),
              curve: Motion.out,
              builder: (_, v, _) => FractionallySizedBox(
                widthFactor: v,
                heightFactor: 1,
                child: ColoredBox(color: accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Welcome: what works best.
// ---------------------------------------------------------------------------

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onPick});
  final VoidCallback onPick;

  static const _tips = [
    (TipArt.solo, 'Just you', 'One person in the photo.'),
    (
      TipArt.mirror,
      'Head to toe',
      'Mirror selfies are perfect. Get the shoes in.',
    ),
    (TipArt.light, 'Good light', 'Daylight or a bright room.'),
    (TipArt.loved, 'Fits you love', 'The ones where you know you look good.'),
  ];

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return _Page(
      content: [
        const _Heading(
          title: 'Your clothes, off your camera roll',
          body:
              'Pick photos of your outfits. Drip cuts out every piece, sorts '
              'them, and lays out each fit you wore.',
        ),
        const SizedBox(height: 22),
        for (final (i, tip) in _tips.indexed)
          Enter(
            delay: Duration(milliseconds: 40 + i * 50),
            dy: 10,
            duration: const Duration(milliseconds: 320),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: TipDrawing(
                      tip.$1,
                      ink: AppColors.cream,
                      accent: accent,
                      height: 62,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tip.$2,
                          style: AppText.manrope(16, weight: FontWeight.w800),
                        ),
                        Text(
                          tip.$3,
                          style: AppText.manrope(
                            14,
                            color: AppColors.muted,
                            lineHeight: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Text(
          "Group shots, screenshots and heavy filters don't work. Drip sets "
          'those aside for you.',
          style: AppText.manrope(14, color: AppColors.muted, lineHeight: 20),
        ),
        const SizedBox(height: 12),
        Text(
          'Only your clothes are kept. Your photos are deleted once the '
          'pieces are cut out.',
          style: AppText.manrope(14, color: AppColors.muted, lineHeight: 20),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Tap(
            onTap: () => context.push('/privacy'),
            semanticLabel: 'Privacy policy',
            child: SizedBox(
              height: 48,
              child: Center(
                widthFactor: 1,
                child: Text(
                  'Privacy policy',
                  style: AppText.manrope(14, weight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ],
      actions: [
        PillButton(
          'Choose up to 50 photos',
          kind: PillKind.accent,
          expand: true,
          onTap: onPick,
        ),
        _Secondary(
          'Snap one piece instead',
          () => context.pushReplacement('/wardrobe/capture'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. The phone's checks, photo by photo.
// ---------------------------------------------------------------------------

class _Checking extends StatelessWidget {
  const _Checking({
    required this.run,
    required this.onSend,
    required this.onRepick,
  });
  final ImportRun run;
  final VoidCallback onSend;
  final VoidCallback onRepick;

  @override
  Widget build(BuildContext context) {
    final checking = run.phase == ImportPhase.checking;
    final kept = run.kept.length;
    final total = run.photos.length;
    final skipped = run.skipped;
    final groups = skipped.any((s) => s.$1 == PhotoVerdict.group);

    final (title, body) = checking
        ? (
            'Looking at your photos',
            'Setting aside group shots, repeats and anything we can\'t '
                'read. This stays on your phone.',
          )
        : kept == 0
        ? (
            'None of these will work',
            'Try mirror selfies or full-body shots of just you, in good '
                'light.',
          )
        : (
            kept == total ? 'All set' : '$kept of $total are good',
            '$kept photo${kept == 1 ? '' : 's'} ready. We\'ll find every '
                'piece in them and fold the repeats together.',
          );

    return _Page(
      content: [
        _Heading(title: title, body: body),
        if (!checking && skipped.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (verdict, n) in skipped)
                _Chip('$n ${verdict.reason.toLowerCase()}'),
            ],
          ),
          if (groups) ...[
            const SizedBox(height: 10),
            Text(
              "Drip can't tell who's who in a group yet.",
              style: AppText.manrope(12, color: AppColors.dim),
            ),
          ],
        ],
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 4,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final p in run.photos) _Thumb(photo: p)],
        ),
      ],
      actions: [
        PillButton(
          kept == 0
              ? 'Build my wardrobe'
              : 'Build it from $kept photo${kept == 1 ? '' : 's'}',
          kind: PillKind.accent,
          expand: true,
          onTap: !checking && kept > 0 ? onSend : null,
        ),
        _Secondary('Pick different photos', onRepick),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.elevated),
    ),
    child: Text(label, style: AppText.manrope(12, color: AppColors.cream)),
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.photo});
  final PickedPhoto photo;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final v = photo.verdict;
    final pending = v == PhotoVerdict.pending;
    final skipped = !pending && !v.kept;
    final quick = Motion.dur(context, Motion.quick);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(photo.path),
            fit: BoxFit.cover,
            cacheWidth: 240,
            errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.deep),
          ),
          AnimatedOpacity(
            duration: quick,
            opacity: pending || skipped ? 1 : 0,
            child: ColoredBox(
              color: AppColors.base.withValues(alpha: skipped ? 0.72 : 0.45),
            ),
          ),
          if (pending)
            const Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.cream,
                ),
              ),
            ),
          if (skipped)
            Padding(
              padding: const EdgeInsets.all(5),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Text(
                  v.reason,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: AppText.manrope(
                    10.5,
                    weight: FontWeight.w700,
                    lineHeight: 13,
                  ),
                ),
              ),
            ),
          Positioned(
            right: 5,
            top: 5,
            child: AnimatedScale(
              duration: quick,
              curve: Motion.out,
              scale: v.kept ? 1 : 0,
              child: Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: context.palette.onAccent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Uploading.
// ---------------------------------------------------------------------------

class _Uploading extends StatelessWidget {
  const _Uploading({required this.run});
  final ImportRun run;

  @override
  Widget build(BuildContext context) {
    final total = run.kept.length;
    return _Page(
      content: [
        _Heading(
          title: 'Sending your photos',
          body:
              'This part needs a connection. You can switch apps, it keeps '
              'going in the background.',
        ),
        const SizedBox(height: 24),
        _Bar(total == 0 ? 0 : run.uploaded / total),
      ],
      actions: [
        PillButton(
          'Keep browsing',
          expand: true,
          onTap: () => context.go('/home'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 4. The hand-off: it takes a while, go and explore.
// ---------------------------------------------------------------------------

class _Working extends StatelessWidget {
  const _Working({required this.run});
  final ImportRun run;

  @override
  Widget build(BuildContext context) {
    final s = run.server;
    final line = s == null
        ? 'Getting started'
        : s.grouping
        ? 'Sorting out repeats'
        : '${s.photosDone} of ${s.photosTotal} photos done';
    return _Page(
      content: [
        const _Heading(
          title: 'This takes a few minutes',
          body:
              'Cutting out every piece takes a little while. Keep exploring '
              'Drip, or switch to another app. We\'ll send you a notification '
              'when your wardrobe is ready, and your pieces will start '
              'showing up in your feed.',
        ),
        const SizedBox(height: 24),
        Text(line, style: AppText.manrope(14, color: AppColors.muted)),
        const SizedBox(height: 8),
        _Bar(s?.progress ?? 0),
      ],
      actions: [
        PillButton(
          'Keep browsing',
          kind: PillKind.accent,
          expand: true,
          onTap: () => context.go('/home'),
        ),
        _Secondary('See my wardrobe', () => context.go('/wardrobe')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Done.
// ---------------------------------------------------------------------------

class _Finished extends StatelessWidget {
  const _Finished({required this.run, required this.onAgain});
  final ImportRun run;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final s = run.server;
    return _Page(
      content: [
        _Heading(
          title: 'Your wardrobe is ready',
          body: s == null ? null : importSummary(s),
        ),
        const SizedBox(height: 24),
        Text(
          'Something cut out wrong? Open the piece and say so. '
          'We\'ll fix it.',
          style: AppText.manrope(12, color: AppColors.dim, lineHeight: 17),
        ),
      ],
      actions: [
        PillButton(
          'See my wardrobe',
          kind: PillKind.accent,
          expand: true,
          onTap: () {
            onAgain();
            context.go('/wardrobe');
          },
        ),
        _Secondary('Add more photos', onAgain),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Failed, or the server isn't ready for imports yet.
// ---------------------------------------------------------------------------

class _Problem extends StatelessWidget {
  const _Problem({
    required this.run,
    required this.onRetry,
    required this.onPreview,
    required this.onReset,
  });
  final ImportRun run;
  final VoidCallback onRetry;
  final VoidCallback onPreview;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final unavailable = run.phase == ImportPhase.unavailable;
    final canRetry = run.kept.isNotEmpty;
    return _Page(
      content: [
        _Heading(
          title: unavailable ? 'Not switched on yet' : "That didn't work",
          body: unavailable
              ? 'Your photos passed the checks. The part of Drip that cuts '
                    'clothes out of photos goes live with our next server '
                    'update. Try again soon.'
              : run.error ?? 'Something went wrong. Try again.',
        ),
      ],
      actions: [
        if (unavailable && kDebugMode)
          PillButton('Preview the rest', expand: true, onTap: onPreview)
        else if (!unavailable && canRetry)
          PillButton(
            'Try again',
            kind: PillKind.accent,
            expand: true,
            onTap: onRetry,
          ),
        _Secondary(
          unavailable ? 'Back to the wardrobe' : 'Start over',
          unavailable
              ? () {
                  onReset();
                  context.go('/wardrobe');
                }
              : onReset,
        ),
      ],
    );
  }
}
