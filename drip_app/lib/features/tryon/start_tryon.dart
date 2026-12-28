import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/tryon.dart';
import 'tryon_queue.dart';

/// The one way to put the user in clothes, from any screen: a feed fit, a
/// Studio fit, loose pieces, or an earlier picture in a new scene.
///
/// It takes care of what may be missing (consent, a photo, try-ons left) and
/// queues the picture. The user stays where they are.
Future<void> startTryOn(
  BuildContext context,
  WidgetRef ref,
  TryOnRequest request,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ref.read(tryOnQueueProvider.notifier).enqueue(request);
  } on ApiException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.friendly)));
  }
}
