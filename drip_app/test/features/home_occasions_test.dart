import 'package:drip/features/home/occasion_card.dart';
import 'package:drip/routing/app_router.dart';
import 'package:flutter/material.dart';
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
    await scrollHomeTo(t, find.text('SHOP BY OCCASION'));
    final cards = t.widgetList<OccasionCard>(find.byType(OccasionCard));
    expect(
      {
        for (final c in cards)
          if (c.forYou) c.occasion.id,
      },
      {'clubs', 'golf'},
    );
    // The two picked lead the row of posters, in their usual order.
    Rect at(String id) => t.getRect(
      find.byWidgetPredicate((w) => w is OccasionCard && w.occasion.id == id),
    );
    final clubs = at('clubs'), golf = at('golf'), date = at('date-night');
    expect(clubs.left, lessThan(golf.left));
    expect(golf.left, lessThan(date.left));
    expect(find.text('YOURS FIRST'), findsOneWidget);
  });
}
