import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/stylist.dart';
import 'colour_theory.dart';

/// Colours read from the pieces' own pictures as the canvas draws them, for
/// pieces the server didn't send a colour for. By image, for this session.
class PieceColours extends Notifier<Map<String, Color>> {
  static final _seen = <String, Color>{};
  static final _added = StreamController<void>.broadcast();

  /// The canvas has read [image]'s main colour.
  static void learned(String image, Color c) {
    if (_seen[image] == c) return;
    _seen[image] = c;
    _added.add(null);
  }

  @override
  Map<String, Color> build() {
    final sub = _added.stream.listen((_) => state = {..._seen});
    ref.onDispose(sub.cancel);
    return {..._seen};
  }
}

final pieceColoursProvider = NotifierProvider<PieceColours, Map<String, Color>>(
  PieceColours.new,
);

/// The piece's main colour: the server's, else a colour word it sent, else
/// the one read from its picture, else one in its name. Null when none of
/// those say.
Color? colourOf(StudioPiece p, Map<String, Color> read) {
  if (p.hex != null) return Color(p.hex!);
  return (p.colour == null ? null : colourFromWords(p.colour!)) ??
      read[p.image] ??
      colourFromWords(p.name);
}

/// The main colour of a cut-out from its RGBA pixels: the commonest shade,
/// ignoring see-through pixels and, on a photo without a cut-out, whatever
/// its corners are.
Color? mainColour(ByteData rgba, int w, int h) {
  int at(int x, int y) => (y * w + x) * 4;
  final corner = rgba.getUint8(at(1, 1) + 3) > 200
      ? (
          rgba.getUint8(at(1, 1)),
          rgba.getUint8(at(1, 1) + 1),
          rgba.getUint8(at(1, 1) + 2),
        )
      : null;
  final step = math.max(1, math.min(w, h) ~/ 64);
  final sums = <int, (int, int, int, int)>{};
  for (var y = 0; y < h; y += step) {
    for (var x = 0; x < w; x += step) {
      final i = at(x, y);
      if (rgba.getUint8(i + 3) < 200) continue;
      final r = rgba.getUint8(i),
          g = rgba.getUint8(i + 1),
          b = rgba.getUint8(i + 2);
      if (corner != null &&
          (r - corner.$1).abs() +
                  (g - corner.$2).abs() +
                  (b - corner.$3).abs() <
              42) {
        continue;
      }
      final key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5);
      final s = sums[key] ?? (0, 0, 0, 0);
      sums[key] = (s.$1 + r, s.$2 + g, s.$3 + b, s.$4 + 1);
    }
  }
  if (sums.isEmpty) return null;
  final top = sums.values.reduce((a, b) => a.$4 >= b.$4 ? a : b);
  return Color.fromARGB(
    255,
    top.$1 ~/ top.$4,
    top.$2 ~/ top.$4,
    top.$3 ~/ top.$4,
  );
}
