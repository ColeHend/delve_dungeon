import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';

// The screen is built from the design kit only: no stock Material controls
// that the design replaces. Checked at phone and desktop density, with the
// whole list scrolled through so every item gets built.

void main() {
  setUpAll(loadBundledFonts);

  bool generic(Widget w, String name) =>
      w.runtimeType.toString().split('<').first == name;

  final banned = <String, Finder>{
    'SegmentedButton': find.byWidgetPredicate(
        (w) => generic(w, 'SegmentedButton') || generic(w, 'ButtonSegment')),
    'ChoiceChip': find.byType(ChoiceChip),
    'SwitchListTile': find.byType(SwitchListTile),
    'Card': find.byType(Card),
    'ListTile': find.byType(ListTile),
    'IconButton': find.byType(IconButton),
    'Switch': find.byWidgetPredicate((w) => generic(w, 'Switch')),
  };

  for (final size in const [Size(360, 800), Size(1280, 800)]) {
    testWidgets(
        'no stock widgets at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const DelveDemo());
      await tester.pumpAndSettle();
      // Open a room so the room detail is on screen too.
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('room-detail-1'), skipOffstage: false),
          findsOneWidget);

      void check(String where) {
        for (final entry in banned.entries) {
          expect(entry.value, findsNothing, reason: '${entry.key} $where');
        }
      }

      check('at the top');
      final scrollable = find
          .descendant(
              of: find.byKey(GeneratorScreen.listKey),
              matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      while (position.pixels < position.maxScrollExtent) {
        position.jumpTo(
            (position.pixels + 400).clamp(0.0, position.maxScrollExtent));
        await tester.pump();
        check('at ${position.pixels.toInt()} px');
      }
    });
  }
}
