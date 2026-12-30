import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scrolls Home down until [target] is built and on screen. Home builds its
/// sections lazily, so the tools, the occasions and the board below today's
/// pick only exist once scrolled to. [at] is where it ends up: 0 the top, 1 the
/// bottom.
Future<void> scrollHomeTo(
  WidgetTester t,
  Finder target, {
  double at = 0,
}) async {
  final home = find.byType(CustomScrollView).first;
  for (var i = 0; i < 14 && target.evaluate().isEmpty; i++) {
    await t.drag(home, const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 250));
  }
  // Home finishes a page by itself, also after this: let it, or it moves
  // under the test.
  Future<void> rest() async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  await rest();
  await Scrollable.ensureVisible(target.evaluate().first, alignment: at);
  await rest();
}
