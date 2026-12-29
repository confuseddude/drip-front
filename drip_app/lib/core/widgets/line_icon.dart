import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Drip's own line icons for acting on a fit. One pen and one size: each is
/// drawn on a 24 grid, 20 units across its longest side, so a row or column
/// of them lines up and none looks bigger than its neighbour (the stock icons
/// each fill their box differently).
enum LineIcon {
  hanger(
    'M9.4 6.4a2.6 2.6 0 1 1 3.7 2.35c-.7.35-1.1.9-1.1 1.65v.6L21.4 17a1.1 '
    '1.1 0 0 1-.6 2H3.2a1.1 1.1 0 0 1-.6-2L12 11',
  ),
  heart(_heart),
  heartOn(_heart, filled: true),
  bookmark(_bookmark),
  bookmarkOn(_bookmark, filled: true),

  /// The paper plane: send it to someone.
  share('M21.6 2.4 10.6 13.4M21.6 2.4l-6.9 19.2-4.1-8.2-8.2-4.1z'),
  flag('M5 22V3.2M5 3.6c4.6-2.4 8.6 2 14.4-.2v10.8c-5.8 2.2-9.8-2.2-14.4.2'),
  bag('M4.6 7.6h14.8L20.6 22H3.4zM8.4 10.4V6.2a3.6 3.6 0 0 1 7.2 0v4.2'),

  /// Turn the picture over.
  turn(
    'M3 11a9 9 0 0 1 15.6-5.2L21 8.2M21 2.8v5.4h-5.4M21 13a9 9 0 0 1-15.6 '
    '5.2L3 15.8M3 21.2v-5.4h5.4',
  );

  const LineIcon(this.path, {this.filled = false});
  final String path;
  final bool filled;

  static const _heart =
      'M12 21.2C5.6 16.6 2 13.2 2 8.8 2 5.6 4.4 3.2 7.4 3.2c1.9 0 3.6 1 4.6 '
      '2.6 1-1.6 2.7-2.6 4.6-2.6 3 0 5.4 2.4 5.4 5.6 0 4.4-3.6 7.8-10 12.4z';
  static const _bookmark = 'M5.4 2.4h13.2V21.6L12 16.4l-6.6 5.2z';
}

class DripIcon extends StatelessWidget {
  const DripIcon(
    this.icon, {
    super.key,
    this.size = 24,
    required this.color,
    this.outlined = false,
  });
  final LineIcon icon;
  final double size;
  final Color color;

  /// A soft dark edge, for sitting on a picture of any colour. Part of the
  /// drawing rather than a blur, so it costs nothing while a page moves.
  final bool outlined;

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final pen = 'stroke-linecap="round" stroke-linejoin="round"';
    final fill = icon.filled ? _hex(color) : 'none';
    final edge = outlined
        ? '<path d="${icon.path}" fill="none" stroke="#000" '
              'stroke-opacity=".34" stroke-width="4" $pen/>'
        : '';
    return Opacity(
      opacity: color.a,
      child: SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$edge'
        '<path d="${icon.path}" fill="$fill" stroke="${_hex(color)}" '
        'stroke-width="1.9" $pen/></svg>',
        width: size,
        height: size,
        excludeFromSemantics: true,
      ),
    );
  }
}
