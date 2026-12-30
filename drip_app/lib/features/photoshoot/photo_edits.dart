import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The photo studio's edits. Everything the editor offers is listed here and
/// drawn by [paintPhoto], for the preview and the saved picture alike: to add
/// or drop a control, change [photoTools] and the drawing, and the screen
/// follows.

/// The shapes a picture can be cut to.
enum PhotoShape {
  post('Post', '4:5', 1080, 1350),
  square('Square', '1:1', 1080, 1080),
  story('Story', '9:16', 1080, 1920);

  const PhotoShape(this.label, this.ratio, this.width, this.height);
  final String label;
  final String ratio;

  /// Size of the saved picture, in pixels: what Instagram asks for.
  final int width;
  final int height;
  double get aspect => width / height;
}

class PhotoEdits {
  const PhotoEdits({
    this.shape = PhotoShape.post,
    this.values = const {},
    this.zoom = 1,
    this.pan = Offset.zero,
  });

  final PhotoShape shape;

  /// Slider positions by [PhotoTool.id]; absent = untouched.
  final Map<String, double> values;

  /// 1 fills the frame; up to [maxZoom].
  final double zoom;

  /// Where the frame sits over the picture: −1…1 each way.
  final Offset pan;

  static const maxZoom = 4.0;

  double operator [](String tool) => values[tool] ?? 0;

  bool get untouched =>
      zoom == 1 && pan == Offset.zero && values.values.every((v) => v == 0);

  PhotoEdits copyWith({PhotoShape? shape, double? zoom, Offset? pan}) =>
      PhotoEdits(
        shape: shape ?? this.shape,
        values: values,
        zoom: zoom ?? this.zoom,
        pan: pan ?? this.pan,
      );

  PhotoEdits set(String tool, double value) => PhotoEdits(
    shape: shape,
    values: {...values, tool: value},
    zoom: zoom,
    pan: pan,
  );

  /// The part of a [w]×[h] picture that shows.
  Rect crop(double w, double h) {
    final target = shape.aspect;
    var cw = w, ch = w / target;
    if (ch > h) {
      ch = h;
      cw = h * target;
    }
    cw /= zoom;
    ch /= zoom;
    return Rect.fromLTWH(
      (w - cw) / 2 * (1 + pan.dx),
      (h - ch) / 2 * (1 + pan.dy),
      cw,
      ch,
    );
  }
}

/// One slider in the editor.
class PhotoTool {
  const PhotoTool(this.id, this.label, this.icon, {this.oneWay = false});
  final String id;
  final String label;
  final IconData icon;

  /// 0…1 instead of −1…1.
  final bool oneWay;
}

const photoTools = [
  PhotoTool('brightness', 'Brightness', Icons.wb_sunny_outlined),
  PhotoTool('warmth', 'Warmth', Icons.thermostat_rounded),
  PhotoTool('grain', 'Grain', Icons.grain_rounded, oneWay: true),
];

/// Brightness and warmth as one colour matrix.
List<double> photoMatrix(PhotoEdits e) {
  final b = e['brightness'], w = e['warmth'];
  final gain = 1 + b * 0.38;
  final lift = b * 14;
  return [
    gain * (1 + w * 0.13), 0, 0, 0, lift + w * 5, //
    0, gain * (1 + w * 0.02), 0, 0, lift, //
    0, 0, gain * (1 - w * 0.17), 0, lift - w * 5, //
    0, 0, 0, 1, 0,
  ];
}

/// Draws [photo] with [edits] into [size]. [grain] is [filmGrain]'s tile.
void paintPhoto(
  Canvas canvas,
  Size size,
  ui.Image photo,
  PhotoEdits edits,
  ui.Image? grain,
) {
  final frame = Offset.zero & size;
  canvas
    ..save()
    ..clipRect(frame)
    ..drawImageRect(
      photo,
      edits.crop(photo.width.toDouble(), photo.height.toDouble()),
      frame,
      Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = ColorFilter.matrix(photoMatrix(edits)),
    );
  final g = edits['grain'];
  if (g > 0 && grain != null) {
    // The same coarseness whatever size it's drawn at.
    final s = size.width / 620;
    canvas.drawRect(
      frame,
      Paint()
        ..blendMode = BlendMode.overlay
        ..color = Color.fromRGBO(255, 255, 255, 0.1 + g * 0.5)
        ..shader = ui.ImageShader(
          grain,
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.identity()..scaleByDouble(s, s, 1, 1)).storage,
          filterQuality: FilterQuality.medium,
        ),
    );
  }
  canvas.restore();
}

/// A tile of film grain, the same every time.
Future<ui.Image> filmGrain() {
  const n = 256;
  final rng = math.Random(7);
  final px = Uint8List(n * n * 4);
  for (var i = 0; i < n * n; i++) {
    // Two throws lean towards the middle, like real grain.
    final v = (128 + (rng.nextDouble() + rng.nextDouble() - 1) * 118).round();
    px[i * 4] = px[i * 4 + 1] = px[i * 4 + 2] = v;
    px[i * 4 + 3] = 255;
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}

/// The finished picture at full size, as a PNG.
Future<Uint8List> renderPhoto(
  ui.Image photo,
  PhotoEdits edits,
  ui.Image? grain,
) async {
  final size = Size(
    edits.shape.width.toDouble(),
    edits.shape.height.toDouble(),
  );
  final recorder = ui.PictureRecorder();
  paintPhoto(Canvas(recorder), size, photo, edits, grain);
  final picture = recorder.endRecording();
  final image = await picture.toImage(edits.shape.width, edits.shape.height);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
