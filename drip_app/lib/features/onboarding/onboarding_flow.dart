import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/drip_image.dart';
import '../../core/widgets/overlays.dart';
import '../../core/widgets/tap.dart';
import '../../data/providers.dart';
import '../auth/sign_in_screen.dart';
import '../home/feed_controller.dart';
import '../session/session_controller.dart';
import 'first_fits.dart';
import 'model_photos.dart';
import 'onboarding_widgets.dart';
import 'question_steps.dart';
import 'taste.dart';

/// Onboarding, one idea a screen.
///
/// Four picture questions first (about twenty seconds, and enough to show the
/// user their taste taking shape), then sign-in to keep them, then the ones
/// that need an account or more patience, then the first fits. Asking for
/// Google before any of that asks for something before giving anything;
/// leaving it to the end throws a minute of answers at a wall.
enum OnboardStep {
  welcome,
  who('WHO ARE WE DRESSING?', 'Sets whose clothes lead your feed.'),
  style('HOW DO YOU DRESS?', 'Tap everything you’d actually wear out.'),
  colours('YOUR COLOURS', 'Tap to love it. Tap again to ban it for good.'),
  occasions('WHERE TO?', 'Pick what you get dressed for most.'),
  keep,
  brands('WHO DO YOU WEAR?', 'Fits with these come up first.'),
  spend('ONE PIECE, HOW MUCH?', 'What you’re usually fine paying.'),
  apps(
    'WHERE DO YOU SHOP?',
    'Fits you can buy there come up more, and pieces open in the store’s '
        'app when you have it.',
  ),
  sizes('YOUR SIZE', 'How you like it to sit, and what you know by heart.'),
  skin(
    'YOUR SKIN TONE',
    'Some shades light you up, some wash you out. Tap the one closest to '
        'you and we’ll work out which.',
  ),
  photos(
    'SEE IT ON YOU',
    'Add a photo and you can try any fit on before you buy it. Without one, '
        'Drip still works, just not on you.',
  ),
  fits;

  const OnboardStep([this.title = '', this.body = '']);
  final String title;
  final String body;

  bool get isQuestion => title.isNotEmpty;

  static const questions = [
    who, style, colours, occasions, //
    brands, spend, apps, sizes, skin, photos,
  ];

  /// Asked before there's an account.
  static const taste = [who, style, colours, occasions];

  /// Where someone who was part-way through an older version picks up.
  static const _older = {
    'dressFor': who,
    'gender': who,
    'eras': style,
    'genres': style,
    'labels': keep,
    'fit': keep,
    'clothes': keep,
    'accessories': keep,
    'budget': keep,
    'selfie': keep,
    'name': keep,
    'build': keep,
    'ticket': keep,
    'join': keep,
  };

  static OnboardStep? parse(String? name) =>
      values.where((s) => s.name == name).firstOrNull ?? _older[name];
}

/// Where a signed-in user lands from the sign-in: it waits for the account,
/// then opens the rest of onboarding (new), asks about picks that clash with
/// saved ones, or gets out of the way (returning).
class StartScreen extends ConsumerStatefulWidget {
  const StartScreen({super.key});

  @override
  ConsumerState<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends ConsumerState<StartScreen> {
  bool _left = false;

  void _home() {
    if (_left) return;
    _left = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/home');
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(picksSyncProvider);
    if (sync == PicksSync.syncing) return const _Moment();
    if (sync == PicksSync.conflict) return const SavedPicksScreen();
    if (!ref.watch(localStoreProvider).firstRunPending) {
      _home();
      return const _Moment();
    }
    return const OnboardingFlow();
  }
}

/// Between Google and the app: a second, usually.
class _Moment extends StatelessWidget {
  const _Moment();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.base,
    body: Center(
      child: Semantics(
        label: 'Opening your Drip',
        child: const DripWordmark(height: 96),
      ),
    ),
  );
}

class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  /// A one-tap answer stays on screen this long before the next question.
  static const _beat = Duration(milliseconds: 260);

  late final bool _signedIn = ref.read(sessionProvider).signedIn;
  late OnboardStep _step = _resume();
  int _dir = 1;
  Timer? _next;

  /// Picks up where they left off, on whichever side of the sign-in that is.
  OnboardStep _resume() {
    final saved = OnboardStep.parse(ref.read(localStoreProvider).onboardingStep);
    if (saved == null) return _signedIn ? OnboardStep.who : OnboardStep.welcome;
    final asked = ref.read(onboardingProvider).gender != null;
    if (saved.index > OnboardStep.who.index && !asked) return OnboardStep.who;
    if (_signedIn) {
      if (saved == OnboardStep.welcome) return OnboardStep.who;
      return saved == OnboardStep.keep ? OnboardStep.brands : saved;
    }
    return saved.index > OnboardStep.keep.index ? OnboardStep.keep : saved;
  }

  List<OnboardStep> get _steps => [
    for (final s in OnboardStep.values)
      if (_signedIn
          ? s != OnboardStep.welcome && s != OnboardStep.keep
          : s.index <= OnboardStep.keep.index)
        s,
  ];

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  void _goTo(OnboardStep s) {
    _next?.cancel();
    setState(() {
      _dir = s.index > _step.index ? 1 : -1;
      _step = s;
    });
    unawaited(ref.read(localStoreProvider).setOnboardingStep(s.name));
    if (s == OnboardStep.keep) {
      unawaited(ref.read(sessionProvider.notifier).holdPicks());
    }
  }

  void _forward() {
    if (!mounted) return;
    final steps = _steps;
    final i = steps.indexOf(_step);
    if (i < steps.length - 1) _goTo(steps[i + 1]);
  }

  /// One tap answers the question: show it landing, then move on.
  void _forwardSoon() {
    _next?.cancel();
    _next = Timer(Motion.dur(context, _beat), _forward);
  }

  bool get _canGoBack =>
      _step != OnboardStep.fits && _steps.indexOf(_step) > 0;

  void _back() {
    if (!_canGoBack) return;
    Haptics.tick();
    final steps = _steps;
    _goTo(steps[steps.indexOf(_step) - 1]);
  }

  Future<void> _sendPhotos() async {
    Haptics.commit();
    if (await ref.read(modelPhotosProvider.notifier).send() && mounted) {
      _forward();
    }
  }

  Future<void> _enter({String? fitId}) async {
    Haptics.commit();
    await ref.read(sessionProvider.notifier).finishOnboarding();
    if (!mounted) return;
    context.go(
      fitId == null ? '/scroll' : '/scroll?id=${Uri.encodeComponent(fitId)}',
    );
  }

  bool _answered(OnboardingState p) => switch (_step) {
    OnboardStep.who => p.gender != null,
    OnboardStep.style => p.styleTags.isNotEmpty,
    OnboardStep.colours => p.paletteIds.isNotEmpty || p.avoidIds.isNotEmpty,
    OnboardStep.occasions => p.occasions.isNotEmpty,
    OnboardStep.brands => p.brands.isNotEmpty,
    OnboardStep.spend => p.budgetSet,
    OnboardStep.apps => p.shoppingApps.isNotEmpty,
    OnboardStep.sizes => !p.sizes.isEmpty || p.fit != 'regular',
    OnboardStep.skin => p.skinTone != null,
    _ => false,
  };

  Widget _body() => switch (_step) {
    OnboardStep.who => WhoStep(onPicked: _forwardSoon),
    OnboardStep.style => const StyleStep(),
    OnboardStep.colours => const ColoursStep(),
    OnboardStep.occasions => const OccasionsStep(),
    OnboardStep.brands => const BrandsStep(),
    OnboardStep.spend => SpendStep(onPicked: _forwardSoon),
    OnboardStep.apps => const AppsStep(),
    OnboardStep.sizes => const SizesStep(),
    OnboardStep.skin => const SkinStep(),
    OnboardStep.photos => const ModelPhotosForm(),
    _ => const SizedBox.shrink(),
  };

  Widget _screen() {
    switch (_step) {
      case OnboardStep.welcome:
        return _Welcome(
          onStart: () {
            Haptics.commit();
            _forward();
          },
          onSignIn: () => context.push('/signin'),
        );
      case OnboardStep.keep:
        return SignInView(
          title: 'KEEP THIS.',
          body:
              'Sign in and your picks are saved for good. Then a few more '
              'taps, and your first fits.',
          onBack: _back,
          showTaste: true,
        );
      case OnboardStep.fits:
        return SafeArea(child: FirstFits(onOpen: _enter));
      default:
        return _question();
    }
  }

  Widget _question() {
    final picks = ref.watch(onboardingProvider);
    final photos = ref.watch(modelPhotosProvider);
    final isPhotos = _step == OnboardStep.photos;
    final answered = _answered(picks);
    final at = OnboardStep.questions.indexOf(_step);
    final last = _step == OnboardStep.occasions;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              _TopBar(
                at: at,
                onBack: _canGoBack ? _back : null,
                // Whose clothes is the one thing the feed can't do without.
                onSkip: _step == OnboardStep.who || photos.sending
                    ? null
                    : answered
                    ? null
                    : _forward,
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: PageStorageKey(_step),
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          _step.title,
                          style: AppText.display(30, lineHeight: 34),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _step.body,
                        style: AppText.manrope(
                          15,
                          color: AppColors.muted,
                          lineHeight: 21,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _body(),
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: AppColors.cream.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isPhotos) TasteStrip(picks: picks),
                      if (isPhotos)
                        BigButton(
                          'Use these photos',
                          loading: photos.sending,
                          onPressed: photos.ready ? _sendPhotos : null,
                        )
                      else if (answered || _step != OnboardStep.who)
                        BigButton(
                          last && !_signedIn ? 'That’s me' : 'Next',
                          onPressed: answered
                              ? () {
                                  Haptics.tick();
                                  _forward();
                                }
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return PopScope(
      canPop: _step == OnboardStep.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: AnimatedSwitcher(
          duration: Motion.dur(context, Motion.nav),
          switchInCurve: Motion.out,
          switchOutCurve: Curves.easeOut,
          transitionBuilder: (child, a) {
            final incoming = child.key == ValueKey(_step);
            if (reduced) return FadeTransition(opacity: a, child: child);
            return FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: Offset((incoming ? _dir : -_dir) * 0.12, 0),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(key: ValueKey(_step), child: _screen()),
        ),
      ),
    );
  }
}

/// Back, how far along, and Skip where skipping is fair.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.at, required this.onBack, required this.onSkip});
  final int at;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final total = OnboardStep.questions.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 0),
      child: Row(
        children: [
          if (onBack != null)
            Tap(
              onTap: onBack,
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
            )
          else
            const SizedBox(width: 14, height: 48),
          Expanded(
            child: Semantics(
              label: 'Question ${at + 1} of $total',
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (at + 1) / total),
                duration: Motion.dur(context, Motion.content),
                curve: Motion.out,
                builder: (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 6,
                    child: ColoredBox(
                      color: AppColors.elevated,
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: v,
                        child: ColoredBox(color: context.palette.accent),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (onSkip != null)
            TextAction('Skip', onTap: onSkip)
          else
            const SizedBox(width: 14),
        ],
      ),
    );
  }
}

/// The opening: a wall of people who dressed, and the brand's first line.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onStart, required this.onSignIn});
  final VoidCallback onStart;
  final VoidCallback onSignIn;

  static const _columns = [
    (['fit-08', 'style-y2k', 'fit-04'], -70.0),
    (['fit-01', 'fit-12', 'fit-09'], -20.0),
    (['style-indo-western', 'fit-02', 'fit-07'], -120.0),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 700;
      final columnWidth = (box.maxWidth - 16) / 3;
      final tile = columnWidth / 0.72;
      return Column(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    for (final (i, c) in _columns.indexed)
                      Positioned(
                        left: i * (columnWidth + 8),
                        top: c.$2 * (columnWidth / 125),
                        width: columnWidth,
                        child: Enter(
                          dy: i.isEven ? 60 : -60,
                          duration: const Duration(milliseconds: 700),
                          child: Column(
                            children: [
                              for (final name in c.$1)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: SizedBox(
                                    height: tile,
                                    width: columnWidth,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: DripImage(
                                        'assets/onboarding/$name.webp',
                                        logicalWidth: columnWidth,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 560,
                  // Large text scrolls instead of pushing the button away.
                  maxHeight: box.maxHeight * 0.72,
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, wide ? 32 : 22, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: DripWordmark(height: 34),
                      ),
                      const SizedBox(height: 14),
                      Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'OVERDRESSED',
                                style: TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  decorationColor: context.palette.accent,
                                  decorationThickness: 1.6,
                                ),
                              ),
                              const TextSpan(
                                text:
                                    ' IS A CONCEPT INVENTED BY PEOPLE WHO '
                                    'CAN’T DRESS.',
                              ),
                            ],
                          ),
                          style: AppText.display(24, lineHeight: 29),
                        ),
                      ),
                      const SizedBox(height: 18),
                      BigButton('Find my fits', onPressed: onStart),
                      TextAction(
                        'I already have an account',
                        color: AppColors.cream,
                        onTap: onSignIn,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Someone with a Drip answered the first questions again before signing in.
/// Nothing on their account changes until they say so.
class SavedPicksScreen extends ConsumerStatefulWidget {
  const SavedPicksScreen({super.key});

  @override
  ConsumerState<SavedPicksScreen> createState() => _SavedPicksScreenState();
}

class _SavedPicksScreenState extends ConsumerState<SavedPicksScreen> {
  bool _busy = false;

  Future<void> _resolve({required bool update}) async {
    if (_busy) return;
    Haptics.commit();
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).resolvePicks(update: update);
      ref.invalidate(scrollFeedProvider);
      if (mounted) context.go('/home');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDripToast(context, 'Couldn’t reach Drip. Check your connection');
    }
  }

  @override
  Widget build(BuildContext context) {
    final picks = ref.watch(onboardingProvider);
    final photo = MoodPhotos.forPicks(picks, n: 1).single;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: Column(
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: DripImage(photo.image, alignment: Alignment.topCenter),
              ),
            ),
            SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 560,
                    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'WE’VE MET',
                            style: AppText.display(32, lineHeight: 36),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'This account already has a style saved. Switch it '
                          'to what you just picked, or keep it as it was? '
                          'Everything you didn’t touch stays either way.',
                          style: AppText.manrope(
                            16,
                            color: AppColors.muted,
                            lineHeight: 23,
                          ),
                        ),
                        const SizedBox(height: 22),
                        BigButton(
                          'Use my new picks',
                          loading: _busy,
                          onPressed: () => _resolve(update: true),
                        ),
                        const SizedBox(height: 10),
                        BigButton(
                          'Keep what I had',
                          quiet: true,
                          onPressed: _busy
                              ? null
                              : () => _resolve(update: false),
                        ),
                      ],
                    ),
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
