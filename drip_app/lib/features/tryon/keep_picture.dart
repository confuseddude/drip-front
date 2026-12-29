import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/widgets/overlays.dart';

/// Fetches a try-on's bytes. Tests hand back their own.
final pictureBytesProvider = Provider<Future<List<int>> Function(String url)>(
  (ref) => (url) async {
    if (!url.startsWith('http')) return File(url).readAsBytes();
    final client = HttpClient();
    try {
      final response = await (await client.getUrl(Uri.parse(url))).close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('${response.statusCode}');
      }
      return [await for (final part in response) ...part];
    } finally {
      client.close();
    }
  },
);

Future<File> _file(ProviderContainer c, String url) async {
  final bytes = await c.read(pictureBytesProvider)(url);
  final dir = await getTemporaryDirectory();
  // The server sends WebP or JPEG; the name only has to be right enough for
  // other apps to open it.
  final webp = bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45;
  final png = bytes.isNotEmpty && bytes[0] == 0x89;
  final ext = webp ? 'webp' : (png ? 'png' : 'jpg');
  final file = File('${dir.path}/drip-try-on.$ext');
  return file.writeAsBytes(bytes, flush: true);
}

/// Saves a picture to the phone's gallery and says so.
Future<void> savePicture(BuildContext context, String url) async {
  final c = ProviderScope.containerOf(context, listen: false);
  try {
    final file = await _file(c, url);
    await Gal.putImage(file.path);
    file.deleteSync();
    if (context.mounted) showDripToast(context, 'Saved to your photos.');
  } on GalException catch (e) {
    if (!context.mounted) return;
    showDripToast(
      context,
      e.type == GalExceptionType.permissionDenied
          ? "Drip isn't allowed to save photos. Turn it on in settings."
          : e.type == GalExceptionType.notEnoughSpace
          ? 'Your phone is out of space.'
          : "That didn't save. Try again.",
    );
  } catch (_) {
    if (context.mounted) {
      showDripToast(context, "That didn't save. Check your connection.");
    }
  }
}

/// Sends a picture through the phone's share sheet.
Future<void> sharePicture(
  BuildContext context,
  String url, {
  String? text,
}) async {
  final c = ProviderScope.containerOf(context, listen: false);
  try {
    final file = await _file(c, url);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: text),
    );
  } catch (_) {
    if (context.mounted) {
      showDripToast(context, "Couldn't share that. Check your connection.");
    }
  }
}
