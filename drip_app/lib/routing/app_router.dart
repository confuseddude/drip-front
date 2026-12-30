import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/quiz/style_quiz.dart';
import '../features/activity/activity_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../core/motion.dart';
import '../features/home/home_screen.dart';
import '../features/home/ootd_viewer_screen.dart';
import '../features/home/piece_shelf.dart';
import '../data/models/worn.dart';
import '../data/providers.dart';
import '../features/onboarding/onboarding_flow.dart';
import '../features/onboarding/style_editor_screen.dart';
import '../features/scroll/fashion_scroll_screen.dart';
import '../features/scroll/piece_scroll_screen.dart';
import '../features/outfits/outfit_detail_screen.dart';
import '../features/photoshoot/photo_edit_screen.dart';
import '../features/selfie/selfie_gallery_screen.dart';
import '../features/selfie/selfie_screen.dart';
import '../features/photoshoot/photoshoot_screen.dart';
import '../features/profile/colour_theory_profile_screen.dart';
import '../features/profile/my_profile_screen.dart';
import '../features/profile/public_profile_screen.dart';
import '../features/profile/wishlist_screen.dart';
import '../features/search/search_results_screen.dart';
import '../features/search/search_screen.dart';
import '../features/session/session_controller.dart';
import '../features/admin/review_screen.dart';
import '../features/settings/my_model_screen.dart';
import '../features/settings/plans_screen.dart';
import '../features/settings/privacy_policy_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/theme_picker_screen.dart';
import '../features/social/followers_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/studio/outfit_builder_screen.dart';
import '../features/studio/studio_home_screen.dart';
import '../features/stylist/taylor_result_screen.dart';
import '../features/stylist/taylor_screen.dart';
import '../features/wardrobe/add_to_wardrobe_screen.dart';
import '../features/tryon/tryon_view_screen.dart';
import '../features/tryon/tryons_screen.dart';
import '../features/wardrobe/calendar_screen.dart';
import '../features/wardrobe/import/wardrobe_import_screen.dart';
import '../features/wardrobe/item_detail_screen.dart';
import '../features/wardrobe/log_fit_screen.dart';
import '../features/wardrobe/wardrobe_screen.dart';
import 'main_shell.dart';

/// Route paths.
abstract final class Routes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const signIn = '/signin';
  static const home = '/home';

  /// Signed in: the rest of onboarding for a new account, straight through to
  /// Home for a returning one.
  static const start = '/start';

  /// Readable before signing in, so it's outside the bottom-nav shell.
  static const privacy = '/privacy';
}

/// Page with the app's standard transition: a short fade + rise, on the
/// shared motion tokens (a fade only under reduced motion).
CustomTransitionPage<void> dripPage(
  GoRouterState state,
  Widget child, {
  bool fade = false,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.nav,
    reverseTransitionDuration: Motion.quick + const Duration(milliseconds: 40),
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Motion.out,
        reverseCurve: Curves.easeInCubic,
      );
      if (Motion.reduced(context)) {
        return FadeTransition(opacity: curved, child: child);
      }
      if (fade) return FadeTransition(opacity: curved, child: child);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// The camera's page: slides in from the left edge and leaves the same way.
CustomTransitionPage<void> cameraPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.page,
    reverseTransitionDuration: Motion.page,
    transitionsBuilder: (context, animation, secondary, child) {
      if (Motion.reduced(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Motion.drawer,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(-1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

/// Tab-root transition: a plain sideways push. The incoming page slides in
/// from the side the lens moved towards while the outgoing one slides out the
/// other way, so the two travel together like pages of a pager.
///
/// It deliberately animates position only. Fading a whole screen means
/// rendering it to an offscreen layer every frame (and these screens hold blur
/// and many images), which is exactly what made tab changes stutter on
/// mid-range phones; a translation is just a compositor offset.
CustomTransitionPage<void> tabPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.page,
    reverseTransitionDuration: Motion.page,
    transitionsBuilder: (context, animation, secondary, child) {
      // Not a tab move (opened from a card): the shared image carries the
      // transition, the page just fades in behind it.
      if (Motion.reduced(context) || TabDirection.value == 0) {
        return FadeTransition(opacity: animation, child: child);
      }
      final ease = CurvedAnimation(parent: animation, curve: Motion.drawer);
      final easeOut = CurvedAnimation(parent: secondary, curve: Motion.drawer);
      return AnimatedBuilder(
        animation: Listenable.merge([ease, easeOut]),
        child: child,
        builder: (context, child) {
          // Read the direction live: the outgoing page was built for an
          // earlier move, but must leave the way the *current* move goes.
          final dir = TabDirection.value.toDouble();
          // Entering runs 1 → 0 from the travel side; leaving (its animation
          // reverses) runs 0 → -1 the opposite way; a page covered by another
          // slides away via [secondary].
          final leaving = animation.status == AnimationStatus.reverse;
          final enter = (1 - ease.value) * (leaving ? -dir : dir);
          final covered = -dir * easeOut.value;
          return FractionalTranslation(
            translation: Offset(enter + covered, 0),
            child: child,
          );
        },
      );
    },
  );
}

class _SessionRefresh extends ChangeNotifier {
  _SessionRefresh(Ref ref) {
    ref.listen(sessionProvider, (_, _) => notifyListeners());
  }
}

GoRoute _page(
  String path,
  Widget Function(GoRouterState) build, {
  bool fade = false,
}) => GoRoute(
  path: path,
  pageBuilder: (context, state) => dripPage(state, build(state), fade: fade),
);

/// Someone who's been here before, with a feed already on the phone: there is
/// nothing to wait for, so the logo doesn't play and Home is the first thing.
bool _opensOnHome(Ref ref) {
  final store = ref.read(localStoreProvider);
  return ref.read(sessionProvider).signedIn &&
      store.lastFeed != null &&
      !store.firstRunPending &&
      !store.prefsPending;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: _opensOnHome(ref) ? Routes.home : Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final signedIn = ref.read(sessionProvider).signedIn;
      final loc = state.matchedLocation;
      final public =
          loc == Routes.splash ||
          loc == Routes.welcome ||
          loc == Routes.signIn ||
          loc == Routes.privacy;
      if (!signedIn && !public) return Routes.welcome;
      // The session just arrived (back from Google): `/start` finds out
      // whether this is a new account or a returning one.
      if (signedIn && (loc == Routes.welcome || loc == Routes.signIn)) {
        return Routes.start;
      }
      return null;
    },
    routes: [
      _page(Routes.splash, (_) => const SplashScreen(), fade: true),
      _page(Routes.welcome, (_) => const OnboardingFlow(), fade: true),
      _page(Routes.signIn, (_) => const SignInScreen()),
      _page(Routes.start, (_) => const StartScreen(), fade: true),
      _page(Routes.privacy, (_) => const PrivacyPolicyScreen()),
      // Editing one part of the user's style (full screen, its own SAVE).
      _page(
        '/style/:part',
        (s) => StylePartScreen(
          part: stylePartFrom(s.pathParameters['part']) ?? StylePart.style,
        ),
      ),

      // Full-screen (no bottom navigation).
      _page(
        '/ootd/:id',
        (s) => OotdViewerScreen(ootdId: s.pathParameters['id']!),
      ),
      _page(
        '/tryons/:id',
        (s) => TryOnViewScreen(id: s.pathParameters['id']!),
        fade: true,
      ),
      _page('/selfie', (_) => const SelfieScreen()),
      _page('/quiz', (_) => const StyleQuizScreen()),
      _page('/selfies', (_) => const SelfieGalleryScreen()),
      _page('/themes', (_) => const ThemePickerScreen(), fade: true),
      _page('/stylist', (_) => const TaylorScreen()),
      _page('/stylist/result', (_) => const TaylorResultScreen()),
      // Build the wardrobe from gallery photos (full screen, its own flow).
      _page('/wardrobe/import', (_) => const WardrobeImportScreen()),
      // The camera sits to the left of Home: it slides in from the left and
      // swiping left closes it (like Instagram).
      GoRoute(
        path: '/wardrobe/capture',
        pageBuilder: (context, state) =>
            cameraPage(state, const AddToWardrobeScreen()),
      ),

      // The Studio's canvas and the photo studio take the whole screen.
      _page('/studio/builder', (_) => const OutfitBuilderScreen()),
      _page(
        '/photoshoot',
        (s) => PhotoshootScreen(
          lookId: s.uri.queryParameters['look'],
          sceneId: s.uri.queryParameters['scene'],
        ),
      ),
      _page(
        '/photoshoot/edit/:id',
        (s) => PhotoEditScreen(jobId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/photoshoot/result', redirect: (_, _) => '/photoshoot'),
      // Older links: making a fit is the Studio, finding one is the Scroll.
      GoRoute(path: '/create', redirect: (_, _) => '/studio/builder'),
      GoRoute(path: '/saved', redirect: (_, _) => '/wardrobe?show=saved'),
      GoRoute(path: '/discover', redirect: (_, _) => '/scroll'),

      // Screens hosted inside the bottom-navigation shell.
      ShellRoute(
        builder: (context, state, child) =>
            MainShell(path: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) => tabPage(state, const HomeScreen()),
          ),
          GoRoute(
            path: '/scroll',
            pageBuilder: (context, state) => tabPage(
              state,
              FashionScrollScreen(
                // A new occasion or brand is a new feed: its own page.
                key: ValueKey((
                  state.uri.queryParameters['occasion'],
                  state.uri.queryParameters['brand'],
                )),
                startId: state.uri.queryParameters['id'],
                occasion: state.uri.queryParameters['occasion'],
                brand: state.uri.queryParameters['brand'],
              ),
            ),
          ),
          GoRoute(
            path: '/pieces/:kind',
            redirect: (_, s) =>
                PieceKind.values.any((k) => k.name == s.pathParameters['kind'])
                ? null
                : '/home',
            pageBuilder: (context, state) {
              final kind = PieceKind.values.byName(
                state.pathParameters['kind']!,
              );
              return tabPage(
                state,
                PieceScrollScreen(
                  key: ValueKey(kind),
                  kind: kind,
                  startId: state.uri.queryParameters['id'],
                ),
              );
            },
          ),
          _page('/tryons', (_) => const TryOnsScreen()),
          _page('/search', (_) => const SearchScreen()),
          _page(
            '/search/results',
            (s) => SearchResultsScreen(query: s.uri.queryParameters['q'] ?? ''),
          ),
          _page(
            '/outfit/:id',
            (s) => OutfitDetailScreen(outfitId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: '/studio',
            pageBuilder: (context, state) =>
                tabPage(state, const StudioHomeScreen()),
          ),
          GoRoute(
            path: '/wardrobe',
            pageBuilder: (context, state) => tabPage(
              state,
              WardrobeScreen(
                key: ValueKey(state.uri.queryParameters['show']),
                show: state.uri.queryParameters['show'],
              ),
            ),
          ),
          _page('/wardrobe/calendar', (_) => const CalendarScreen()),
          _page(
            '/wardrobe/calendar/:day',
            (s) => LogFitScreen(
              day: dayOf(
                DateTime.tryParse(s.pathParameters['day']!) ?? DateTime.now(),
              ),
            ),
          ),
          _page(
            '/wardrobe/item/:id',
            (s) => ItemDetailScreen(itemId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: '/me',
            pageBuilder: (context, state) =>
                tabPage(state, const MyProfileScreen()),
          ),
          _page('/me/colour-theory', (_) => const ColourTheoryProfileScreen()),
          _page('/me/style', (_) => const StyleScreen()),
          _page('/me/model', (_) => const MyModelScreen()),
          _page('/plans', (_) => const PlansScreen()),
          _page(
            '/u/:handle',
            (s) => PublicProfileScreen(handle: s.pathParameters['handle']!),
          ),
          _page(
            '/u/:handle/wishlist',
            (s) => PublicProfileScreen(
              handle: s.pathParameters['handle']!,
              wishlist: true,
            ),
          ),
          _page('/wishlist', (_) => const WishlistScreen()),
          _page('/followers', (_) => const FollowersScreen()),
          _page('/following', (_) => const FollowingScreen()),
          _page('/activity', (_) => const ActivityScreen()),
          _page('/settings', (_) => const SettingsScreen()),
          _page('/admin/review', (_) => const ReviewScreen()),
        ],
      ),
    ],
  );
});
