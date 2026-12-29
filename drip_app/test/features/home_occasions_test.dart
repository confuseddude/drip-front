import 'package:drip/core/widgets/tap.dart';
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
    // The two picked lead the list, in their usual order.
    final names = [
      for (final w in t.widgetList<Tap>(find.byType(Tap)))
        if (w.semanticLabel?.startsWith('Fits for ') ?? false)
          w.semanticLabel!.substring('Fits for '.length),
    ];
    final picked = [
      for (final o in Occasions.all)
        if (o.id == 'clubs' || o.id == 'golf') o.label,
    ];
    expect(picked, hasLength(2));
    expect(names.take(2), picked);
    expect(names.toSet().length, names.length, reason: 'nothing twice');
  });
}
