import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion.dart';
import '../../core/widgets/overlays.dart';
import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import '../../data/providers.dart';
import 'tryon_queue.dart';
import 'tryon_refusal.dart';
import 'tryon_setup_sheet.dart';
import 'tryon_words.dart';

/// The one way to put the user in clothes, from any screen: a feed fit, a
/// Studio fit, loose pieces, or an earlier picture in a new scene.
///
/// It takes care of what may be missing (consent, a photo, try-ons left) and
/// queues the picture. The user stays where they are.
Future<void> startTryOn(
  BuildContext context,
  WidgetRef ref,
  TryOnRequest request,
) {
  // The screen that asked may be gone by the time the server answers (a
  // swiped-away reel page), so everything after this runs on the app itself.
  final app = Navigator.of(context, rootNavigator: true).context;
  return beginTryOn(app, ProviderScope.containerOf(context), request);
}

/// [startTryOn] for code that isn't on a screen of its own.
Future<void> beginTryOn(
  BuildContext app,
  ProviderContainer c,
  TryOnRequest request,
) async {
  Haptics.commit();
  if (c.read(tryOnQueueProvider).value?.isWaitingFor(request) ?? false) {
    showDripToast(app, "That one's already on its way.");
    return;
  }
  // Known to be missing a photo or a yes: ask straight away instead of
  // waiting for the server to say so.
  if (await _needsSetup(c)) {
    if (app.mounted) await _setUp(app, c, request);
    return;
  }
  try {
    await c.read(tryOnQueueProvider.notifier).enqueue(request);
  } on ApiException catch (e) {
    if (app.mounted) await explainRefusal(app, c, request, e);
  }
}

Future<bool> _needsSetup(ProviderContainer c) async {
  final account = c.read(accountProvider).value;
  bool missing(UserModel? m) {
    if (m == null) return false; // Not known: the server decides.
    if (m.isReady || m.isBuilding) return false;
    return m.photoCount == 0 || !(account?.hasConsented ?? true);
  }

  final known = c.read(userModelProvider).value;
  if (known != null) return missing(known);
  if (!missing(account?.model)) return false;
  // The account was read at launch, and a photo may have been added since:
  // make sure before asking for one.
  try {
    return missing(await c.read(userModelProvider.future));
  } catch (_) {
    return true;
  }
}

Future<void> _setUp(
  BuildContext app,
  ProviderContainer c,
  TryOnRequest? request,
) async {
  final done = await showTryOnSetup(app, consented: _consented(c));
  if (!done) return;
  c
    ..invalidate(accountProvider)
    ..invalidate(userModelProvider);
  if (request == null) return;
  final queue = c.read(tryOnQueueProvider.notifier);
  try {
    await queue.enqueue(request);
  } on ApiException catch (e) {
    // The model is still being built and this server waits for it: hold on to
    // the fit and send it the moment it's ready.
    if (e.code == 'no_photo') {
      queue.hold(request);
    } else if (app.mounted) {
      await explainRefusal(app, c, request, e);
    }
  }
}

bool _consented(ProviderContainer c) =>
    c.read(accountProvider).value?.hasConsented ?? false;

/// Adds or changes the photos the user's model is built from.
Future<void> changeTryOnPhoto(BuildContext context, WidgetRef ref) {
  final app = Navigator.of(context, rootNavigator: true).context;
  return _setUp(app, ProviderScope.containerOf(context), null);
}

/// Says why a try-on didn't start and offers the way on.
Future<void> explainRefusal(
  BuildContext app,
  ProviderContainer c,
  TryOnRequest request,
  ApiException e,
) async {
  switch (e.code) {
    case 'no_photo' || 'consent_required':
      return _setUp(app, c, request);
    case 'model_failed':
      final retry = await showTryOnRefusal(app, c, e);
      if (retry && app.mounted) return _setUp(app, c, request);
    case 'quota' || 'queue_full' || 'plan_required':
      await showTryOnRefusal(app, c, e);
    case 'not_everyday_wear':
      showDripToast(app, whyNot(e.code).$1);
    case 'bad_scene':
      showDripToast(app, "That scene isn't there any more. Pick another.");
    case 'gen_unavailable':
      showDripToast(
        app,
        'Try-ons are taking a break. You still have this one.',
        action: 'Try again',
        onAction: () => beginTryOn(app, c, request),
      );
    default:
      showDripToast(
        app,
        e.isNetwork
            ? "You're offline, so that didn't start."
            : e.isRateLimited
            ? 'Too many at once. Give it a few seconds.'
            : e.status == 404
            ? "That fit isn't on Drip any more."
            : "That didn't start. No try-on was used.",
        action: e.status == 404 ? null : 'Try again',
        onAction: () => beginTryOn(app, c, request),
      );
  }
}
