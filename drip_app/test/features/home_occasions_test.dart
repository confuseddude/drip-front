import 'package:drip/features/home/occasions.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/home_scroll.dart';
import '../support/onboarding.dart';
import '../test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Home leads "shop by occasion" with the ones picked', (t) async {
    await boot(
      t,
      signedIn: true,
      prefs: {
        'session.onboarded': true,
        'onboarding.flow': '{"occasions":["clubs","golf"]}',
      },
    );
    container.read(routerProvider).go('/home');
    await settle(t, 1500);
    await scrollHomeTo(t, find.text('Shop by occasion'));
    // The two picked come round first, in their usual order.
    final picked = [
      for (final o in Occasions.all)
        if (o.id == 'clubs' || o.id == 'golf') o.label,
    ];
    expect(picked, hasLength(2));
    bool showing(String label) => t
        .getRect(find.text(label).first)
        .overlaps(
          Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio),
        );
    expect(showing(picked.first), isTrue);
    // By itself, a few seconds later.
    for (var i = 0; i < 60 && find.text(picked[1]).evaluate().isEmpty; i++) {
      await settle(t, 200);
    }
    await settle(t, 1500);
    expect(showing(picked[1]), isTrue);
  });
}
