import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/landing/dungeon_actions.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/room_sheet.dart';
import 'package:delve_dungeon_example/phone/selection_bar.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'landing/landing_support.dart';

// The screens are built from the design kit only: no stock Material
// controls that the design replaces. Checked on the phone flow (form, grid
// sheet, map, room sheet, loot sheet, More menu), in the desktop editor
// at 1280x800 (three columns) and 1024x768 (inspector under the map), on
// both inspector tabs (with the room card's edit section, then a door's
// card and the tool hint strip), on the House rules page (desktop and phone, its
// menus and the discard dialog open), and on the landing screen (phone
// and desktop, empty and full, with the actions sheet or menu and the
// rename and delete dialogs open), with every scroll view scrolled
// through.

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
    'DropdownButton':
        find.byWidgetPredicate((w) => generic(w, 'DropdownButton')),
    'DropdownMenu': find.byWidgetPredicate((w) => generic(w, 'DropdownMenu')),
    'PopupMenuButton':
        find.byWidgetPredicate((w) => generic(w, 'PopupMenuButton')),
    'DataTable': find.byType(DataTable),
    'Table': find.byType(Table),
    'AlertDialog': find.byType(AlertDialog),
    'TextFormField': find.byType(TextFormField),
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
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Phase 6 edit UI: the edit bar, the selection bar, the Room sheet's
    // Edit room section and the Floors sheet.
    final session =
        DungeonScope.read(tester.element(find.byType(PhoneMapScreen)));
    await tester.tap(find.bySemanticsLabel('Place stairs'));
    await tester.pumpAndSettle();
    expect(find.byKey(PhoneMapScreen.editBarKey), findsOneWidget);
    check('with the edit bar');
    await tester.tap(find.byKey(PhoneMapScreen.doneKey));
    await tester.pumpAndSettle();
    final o = session.dungeon.layout.openings.values.first;
    session.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
    await tester.pumpAndSettle();
    expect(find.byKey(PhoneSelectionBar.barKey), findsOneWidget);
    check('with the selection bar');
    session.selectRoom(1);
    await tester.pumpAndSettle();
    expect(find.byKey(PhoneRoomEditSection.sectionKey), findsOneWidget);
    check('with Edit room');
    session.selectRoom(null);
    session.apply(session.params.copyWith(floors: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PhoneMapScreen.floorChipKey));
    await tester.pumpAndSettle();
    expect(find.text('Add floor below'), findsOneWidget);
    check('in the Floors sheet');
    semantics.dispose();
  });

  for (final size in const [Size(1280, 800), Size(1024, 768)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('no stock widgets in the desktop editor at $name',
        (tester) async {
      setSize(tester, size);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const DelveDemo());
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);

      // Loot tab first, then a room open in the Rooms tab.
      Future<void> scrollColumns(String where) async {
        await scrollThrough(tester, 'in the settings $where',
            of: find.byKey(EditorScreen.panelScrollKey));
        await scrollThrough(tester, 'in the map column $where',
            of: find.byKey(EditorScreen.mainScrollKey));
        if (size.width >= EditorScreen.threeColumnWidth) {
          await scrollThrough(tester, 'in the inspector $where',
              of: find.byKey(EditorScreen.inspectorScrollKey));
        }
      }

      await scrollColumns('on the Loot tab');
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('room-detail-1')), findsOneWidget);
      // Phase 5: the room card's edit section is open in the DM view.
      expect(find.byKey(Inspector.editSectionKey), findsOneWidget);
      await scrollColumns('on the Rooms tab');

      // A door's card, with Place stairs active (the hint strip and its
      // Up | Down choice).
      final session =
          DungeonScope.read(tester.element(find.byType(EditorScreen)));
      final layout = session.dungeon.layout;
      final o = layout.openings.values.first;
      // (Picking a tool drops a door selection, so the tool goes first.)
      session.setTool(DelveTool.placeStairs);
      session.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      await tester.pumpAndSettle();
      expect(find.byKey(Inspector.selectionCardKey), findsOneWidget);
      expect(find.byKey(MapPane.toolHintKey), findsOneWidget);
      expect(find.byKey(MapPane.stairsDirectionKey), findsOneWidget);
      await scrollColumns('with a door card and the tool hint');
      semantics.dispose();
    });
  }

  for (final size in const [Size(1280, 800), Size(360, 800)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('no stock widgets on the House rules page at $name',
        (tester) async {
      setSize(tester, size);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const DelveDemo());
      await tester.pumpAndSettle();
      openHouseRules(tester.element(find.byType(Navigator).first));
      await tester.pumpAndSettle();
      await scrollThrough(tester, 'on the House rules page',
          of: find.byKey(HouseRulesScreen.bodyKey));

      // A cap menu and the aside's menus, open.
      for (final label in [
        'Cap for CR 1 to 4: Rare',
        RegExp(r'^Size: '),
        RegExp(r'^Modifiers: '),
      ]) {
        final button = find.bySemanticsLabel(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        check('with the $label menu open');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }

      // An item being added, an invalid draft, then the discard dialog.
      final add = find.bySemanticsLabel('Add Common item');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      check('while adding an item');
      final field = find.bySemanticsLabel('Small rooms, minimum');
      await tester.ensureVisible(field);
      await tester.enterText(field, '9');
      await tester.pumpAndSettle();
      check('with the problems callout');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(kDiscardTitle), findsOneWidget);
      check('in the discard dialog');
      semantics.dispose();
    });
  }

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    final phone = size.width < 840;
    testWidgets('no stock widgets on the landing screen at $name',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpLanding(tester, size, entries: const []);
      check('on the empty landing');
      await tester.pumpWidget(const SizedBox());

      await pumpLanding(tester, size);
      expect(find.byType(DungeonCard), findsNWidgets(3));
      await scrollThrough(tester, 'on the landing',
          of: find.byKey(LandingScreen.scrollKey));

      // The actions sheet (phone) or menu (desktop).
      final kebab = find.byKey(DungeonCard.actionsKey('a'));
      await tester.ensureVisible(kebab);
      await tester.pumpAndSettle();
      await tester.tap(kebab);
      await tester.pumpAndSettle();
      expect(find.byKey(DungeonAction.rename.key), findsOneWidget);
      check(phone ? 'in the actions sheet' : 'in the actions menu');

      // The rename dialog.
      await tester.tap(find.byKey(DungeonAction.rename.key));
      await tester.pumpAndSettle();
      expect(find.byType(RenameDialog), findsOneWidget);
      check('in the rename dialog');
      await tester.tap(find.byKey(RenameDialog.cancelKey));
      await tester.pumpAndSettle();

      // The delete dialog.
      await tester.tap(kebab);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(DungeonAction.delete.key));
      await tester.pumpAndSettle();
      expect(find.text(kDeleteDialogBody), findsOneWidget);
      check('in the delete dialog');
      await tester.tap(find.byKey(const ValueKey('delete-cancel')));
      await tester.pumpAndSettle();
      semantics.dispose();
    });
  }
}
