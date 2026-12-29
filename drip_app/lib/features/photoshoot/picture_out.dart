import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/widgets/overlays.dart';

/// Getting a finished picture off the app: into the phone's gallery, or into
/// another app. Tests swap it out.
abstract interface class PictureOut {
  /// Throws [PictureOutException] with something to tell the user.
  Future<void> save(Uint8List png, {required String name});
  Future<void> share(
    Uint8List png, {
    required String name,
    String? text,
    Rect? origin,
  });
}

class PictureOutException implements Exception {
  const PictureOutException(this.message);
  final String message;
}

class PhonePictureOut implements PictureOut {
  const PhonePictureOut();

  @override
  Future<void> save(Uint8List png, {required String name}) async {
    try {
      if (!await Gal.hasPermission() && !await Gal.requestPermission()) {
        throw const PictureOutException(
          'Drip needs your OK to add photos. You can allow it in Settings.',
        );
      }
      await Gal.putImageBytes(png, name: name);
    } on GalException catch (e) {
      throw PictureOutException(switch (e.type) {
        GalExceptionType.permissionDenied =>
          'Drip needs your OK to add photos. You can allow it in Settings.',
        GalExceptionType.notEnoughSpace => "Your phone's full. Free some space",
        _ => "Couldn't save it. Try again",
      });
    }
  }

  @override
  Future<void> share(
    Uint8List png, {
    required String name,
    String? text,
    Rect? origin,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name.png');
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: text,
        sharePositionOrigin: origin,
      ),
    );
  }
}

final pictureOutProvider = Provider<PictureOut>((_) => const PhonePictureOut());

/// What's drawn under [boundary], [width] pixels wide, as a PNG.
Future<Uint8List?> capture(GlobalKey boundary, {double width = 1080}) async {
  final render = boundary.currentContext?.findRenderObject();
  if (render is! RenderRepaintBoundary) return null;
  final image = await render.toImage(pixelRatio: width / render.size.width);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Where a share sheet should point on a tablet.
Rect? shareOrigin(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
}

/// Runs [work], saying so if the picture couldn't get out.
Future<bool> pictureOut(
  BuildContext context,
  Future<void> Function() work, {
  String? done,
}) async {
  try {
    await work();
    if (done != null && context.mounted) showDripToast(context, done);
    return true;
  } on PictureOutException catch (e) {
    if (context.mounted) showDripToast(context, e.message);
  } catch (_) {
    if (context.mounted) showDripToast(context, "That didn't work. Try again");
  }
  return false;
}
