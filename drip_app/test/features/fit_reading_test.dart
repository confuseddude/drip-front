import 'package:drip/data/models/outfit.dart';
import 'package:drip/features/scroll/fit_reading.dart';
import 'package:flutter_test/flutter_test.dart';

/// Why a fit works, in words: the right idea is named, and it never says
/// something the pieces don't.
void main() {
  Outfit fit(
    List<(String slot, String kind, String hex, String name)> pieces, {
    String? description,
    List<(String, String)> palette = const [],
  }) => Outfit.fromJson({
    'id': 'f1',
    'title': 'A fit',
    'image': 'x.webp',
    'description': description,
    'palette': [
      for (final (hex, name) in palette) {'hex': hex, 'name': name},
    ],
    'pieces': [
      for (final (slot, kind, hex, name) in pieces)
        {'category': slot, 'subcategory': kind, 'hex': hex, 'name': name},
    ],
  });

  test('names the colour theory the fit runs on', () {
    String theory(List<(String, String, String, String)> p) =>
        FitReading.of(fit(p))!.theory;
    expect(
      theory([
        ('top', 'tee', '#c62b2b', 'Tee'),
        ('bottom', 'trousers', '#15151a', 'Trousers'),
        ('shoes', 'sneakers', '#f7f7f5', 'Sneakers'),
      ]),
      'One colour on neutrals',
    );
    expect(
      theory([
        ('top', 'shirt', '#2f5fb3', 'Shirt'),
        ('bottom', 'trousers', '#e0762a', 'Trousers'),
      ]),
      'Complementary',
    );
    expect(
      theory([
        ('top', 'shirt', '#1f7a78', 'Shirt'),
        ('bottom', 'trousers', '#2f7a45', 'Trousers'),
      ]),
      'Analogous',
    );
    expect(
      theory([
        ('top', 'shirt', '#15151a', 'Shirt'),
        ('bottom', 'trousers', '#f7f7f5', 'Trousers'),
      ]),
      'Light on dark',
    );
    expect(
      theory([
        ('top', 'sweater', '#b08b5e', 'Knit'),
        ('bottom', 'chinos', '#6b4a30', 'Chinos'),
      ]),
      'Earth tones',
    );
    expect(
      theory([
        ('top', 'tee', '#15151a', 'Tee'),
        ('bottom', 'jeans', '#16161a', 'Jeans'),
      ]),
      'Monochrome',
    );
  });

  test('blue denim is a neutral, unless the shirt is blue as well', () {
    final red = FitReading.of(
      fit([
        ('top', 'tee', '#c62b2b', 'Tee'),
        ('bottom', 'jeans', '#506c95', 'Jeans'),
      ]),
    )!;
    expect(red.theory, 'One colour on neutrals');
    final blue = FitReading.of(
      fit([
        ('top', 'shirt', '#4f7fd0', 'Shirt'),
        ('bottom', 'jeans', '#506c95', 'Jeans'),
      ]),
    )!;
    expect(blue.theory, 'Monochromatic');
  });

  test("uses the server's colour names, and paints them", () {
    final r = FitReading.of(
      fit(
        [
          ('top', 'shirt', '#ea8e61', 'Shirt'),
          ('bottom', 'trousers', '#4a4a50', 'Trousers'),
        ],
        palette: [('#ea8e61', 'burnt orange'), ('#4a4a50', 'charcoal')],
      ),
    )!;
    expect(r.colours, contains('burnt orange shirt'));
    expect(r.names.keys, containsAll(['burnt orange', 'charcoal']));
  });

  test("only names a cut the piece's own name has", () {
    final plain = FitReading.of(
      fit([
        ('top', 'tee', '#15151a', 'Black tee'),
        ('bottom', 'jeans', '#506c95', 'Blue jeans'),
      ]),
    )!;
    expect(plain.shape, isNot(matches(RegExp('roomy|slim|loose|fitted'))));
    final cut = FitReading.of(
      fit([
        ('top', 'hoodie', '#15151a', 'OVERSIZED HOODIE'),
        ('bottom', 'jeans', '#506c95', 'Slim Fit Jeans'),
      ]),
    )!;
    expect(cut.shape, startsWith('A roomy hoodie over slim jeans'));
  });

  test("keeps the server's line on where to wear it", () {
    final r = FitReading.of(
      fit([
        ('top', 'tee', '#15151a', 'Tee'),
        ('bottom', 'jeans', '#506c95', 'Jeans'),
      ], description: 'Black tee, blue jeans. Good for a chai run.'),
    )!;
    expect(r.place, 'Good for a chai run.');
  });

  test('says nothing when there is too little to go on', () {
    expect(FitReading.of(fit([])), isNull);
    expect(
      FitReading.of(fit([('dress', 'dress', '#c62b2b', 'Dress')])),
      isNull,
    );
  });
}
