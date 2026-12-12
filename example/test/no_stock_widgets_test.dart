import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';

// The screens are built from the design kit only: no stock Material
// controls that the design replaces. Checked on the phone flow (form, grid
// sheet, map, room sheet, loot sheet, More menu) and on the desktop screen,
// with every scroll view scrolled through so every item gets built.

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

  void check(String where) {
    for (final entry in banned.entries) {
      expect(entry.value, findsNothing, reason: '${entry.key} $where');
    }
  }

  /// Checks at every 400 px of the [index]th scroll view under [of].
  Future<void> scrollThrough(WidgetTester tester, String where,
      {Finder? of, int index = 0}) async {
    check('$where at the top');
    final scrollables = find.descendant(
        of: of ?? find.byType(MaterialApp), matching: find.byType(Scrollable));
    final position =
        tester.state<ScrollableState>(scrollables.at(index)).position;
    while (position.pixels < position.maxScrollExtent) {
      position
          .jumpTo((position.pixels + 400).clamp(0.0, position.maxScrollExtent));
      await tester.pump();
      check('$where at ${position.pixels.toInt()} px');
    }
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('no stock widgets in the phone flow at 360x800', (tester) async {
    setSize(tester, const Size(360, 800));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const DelveDemo());
    await tester.pumpAndSettle();

    // New dungeon form, then its grid sheet.
    await scrollThrough(tester, 'on the form',
        of: find.byKey(NewDungeonScreen.bodyKey));
    final grid = find.byKey(const ValueKey('grid-row'));
    await tester.ensureVisible(grid);
    await tester.pumpAndSettle();
    await tester.tap(grid);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-width')), findsOneWidget);
    check('in the grid sheet');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // The map, with a room open.
    await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
    await tester.pumpAndSettle();
    check('on the map');
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('room-detail-1')), findsOneWidget);
    check('with the room sheet open');
    await tester.tap(find.bySemanticsLabel('Close room').last);
    await tester.pumpAndSettle();

    // The loot sheet, scrolled through.
    await tester.tap(find.bySemanticsLabel('Open loot sheet'));
    await tester.pumpAndSettle();
    await scrollThrough(tester, 'in the loot sheet',
        of: find.byKey(const ValueKey('loot-sheet-scroll')));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // The More menu.
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Show coordinates'), findsOneWidget);
    check('in the More menu');
    semantics.dispose();
  });

  testWidgets('no stock widgets on the desktop screen at 1280x800',
      (tester) async {
    setSize(tester, const Size(1280, 800));
    await tester.pumpWidget(const DelveDemo());
    await tester.pumpAndSettle();
    // Open a room so the room detail is on screen too.
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('room-detail-1'), skipOffstage: false),
        findsOneWidget);
    await scrollThrough(tester, 'on the desktop screen',
        of: find.byKey(GeneratorScreen.listKey));
  });
}
