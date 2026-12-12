import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import 'a11y_support.dart';

// Layout regressions found in the Phase 6 review: the phone House rules
// tables keep text cells beside their column label at normal size, the
// loot peek never breaks "Loot", and the New dungeon title is never cut.

void _scale(WidgetTester tester, double scale) {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('phone rules tables: text cells sit beside their label at 1.0',
      (tester) async {
    await pumpDelve(tester, size: const Size(390, 844));
    openHouseRules(tester.element(find.byType(Navigator).first));
    await tester.pumpAndSettle();
    final cell = find.text("The band's rarity, in the ending room");
    await tester.ensureVisible(cell);
    await tester.pumpAndSettle();
    // The RARITY label of the same stacked row is on the cell's line.
    final labels = find.text('RARITY');
    final cellRect = tester.getRect(cell);
    final beside = labels.evaluate().any((e) {
      final r = tester.getRect(find.byWidget(e.widget));
      return r.right <= cellRect.left &&
          r.center.dy > cellRect.top &&
          r.center.dy < cellRect.bottom;
    });
    expect(beside, isTrue);
  });

  testWidgets('loot peek keeps "Loot" on one line at 2.0', (tester) async {
    _scale(tester, 2.0);
    await pumpDelve(tester, size: const Size(360, 640));
    final loot = find.text('Loot');
    expect(loot, findsOneWidget);
    final para = tester.renderObject<RenderParagraph>(loot);
    final oneLine = para.text.style!.fontSize! * 2.0 * 1.6;
    expect(para.size.height, lessThan(oneLine));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the New dungeon title is not cut at 2.0', (tester) async {
    _scale(tester, 2.0);
    final session = await pumpDelve(tester, size: const Size(360, 800));
    // The form: back from the map.
    expect(session.started, isTrue);
    await tester.tap(find.bySemanticsLabel('Back to settings'));
    await tester.pumpAndSettle();
    final title =
        tester.renderObject<RenderParagraph>(find.text('New dungeon'));
    expect(title.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
