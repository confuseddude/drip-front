import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../onboarding/onboarding_widgets.dart';
import '../onboarding/taste.dart';
import '../session/session_controller.dart';

/// "I already have an account", from the welcome.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.base,
    body: SignInView(
      title: 'WELCOME BACK.',
      body:
          'Use the Google account you signed up with. New here after all? '
          'Signing in makes your account.',
      onBack: () => context.canPop() ? context.pop() : context.go('/welcome'),
    ),
  );
}

/// The wall: nothing past the first questions without an account. Google only
/// for the beta; phone and Apple slot in as more buttons later.
///
/// Google opens in the browser and comes back through the
/// `com.drip.drip://login-callback` deep link; the router then moves on by
/// itself as soon as the session exists.
class SignInView extends ConsumerStatefulWidget {
  const SignInView({
    super.key,
    required this.title,
    required this.body,
    required this.onBack,
    this.showTaste = false,
  });

  final String title;
  final String body;
  final VoidCallback onBack;

  /// Says back what they've just told us.
  final bool showTaste;

  @override
  ConsumerState<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends ConsumerState<SignInView> {
  bool _waiting = false;
  late final AppLifecycleListener _lifecycle;
  Timer? _resumeTimer;

  @override
  void initState() {
    super.initState();
    // Back from the browser without a session (closed, or cancelled): give
    // the deep link a moment to land, then let the user try again.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!_waiting) return;
        _resumeTimer?.cancel();
        _resumeTimer = Timer(const Duration(seconds: 3), () {
          if (mounted && !ref.read(sessionProvider).signedIn) {
            setState(() => _waiting = false);
          }
        });
      },
    );
  }

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    Haptics.commit();
    setState(() => _waiting = true);
    try {
      await ref.read(sessionProvider.notifier).signInWithGoogle();
    } catch (_) {
      if (!mounted) return;
      setState(() => _waiting = false);
      showDripToast(context, 'Couldn’t open Google sign-in. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final picks = ref.watch(onboardingProvider);
    final line = widget.showTaste ? tasteLine(picks) : null;
    final photos = MoodPhotos.forPicks(picks);
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: SafeArea(bottom: false, child: _Fan(photos: photos)),
                ),
              ),
              SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 560,
                      maxHeight: box.maxHeight * 0.78,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BigTitle(widget.title, size: 34),
                          const SizedBox(height: 10),
                          if (line != null) ...[
                            // Already large: it leaves room for the button.
                            MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.4,
                              child: Text(
                                '$line.',
                                style: AppText.manrope(
                                  18,
                                  weight: FontWeight.w700,
                                  lineHeight: 25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            widget.body,
                            style: AppText.manrope(
                              15,
                              color: AppColors.muted,
                              lineHeight: 22,
                            ),
                          ),
                          const SizedBox(height: 22),
                          BigButton(
                            'Continue with Google',
                            leading: const GoogleMark(),
                            fill: AppColors.cream,
                            ink: AppColors.base,
                            loading: _waiting,
                            onPressed: _google,
                          ),
                          AnimatedSize(
                            duration: Motion.dur(context, Motion.quick),
                            child: _waiting
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Text(
                                      'Finish with Google in your browser, '
                                      'then come back here.',
                                      textAlign: TextAlign.center,
                                      style: AppText.manrope(
                                        13,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          QuietAction(
                            'What Drip does with your data',
                            onTap: () => context.push('/privacy'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 0, 0),
              child: Tap(
                onTap: widget.onBack,
                semanticLabel: 'Back',
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 24,
                    color: AppColors.cream,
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

/// Three photos held like a hand of cards: the closest to what they picked
/// in front.
class _Fan extends StatelessWidget {
  const _Fan({required this.photos});
  final List<MoodPhoto> photos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final h = math.min(box.maxHeight * 0.8, 380.0);
      if (h < 90) return const SizedBox.shrink();
      final w = h * 0.7;
      Widget card(int i) => SizedBox(
        width: w,
        height: h,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x80000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: DripImage(photos[i].image, logicalWidth: w),
          ),
        ),
      );
      Widget held(int i, double turn, double dx) => Transform.translate(
        offset: Offset(dx * w, 0),
        child: Transform.rotate(
          angle: turn,
          alignment: Alignment.bottomCenter,
          child: card(i),
        ),
      );
      return Center(
        child: Enter(
          dy: 30,
          duration: const Duration(milliseconds: 420),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              held(2, -0.16, -0.34),
              held(1, 0.16, 0.34),
              held(0, 0, 0),
            ],
          ),
        ),
      );
    },
  );
}
