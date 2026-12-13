import 'dart:ui' show Tristate;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/landing/dungeon_actions.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../landing/landing_support.dart';
import 'a11y_support.dart';

// Phase 6 acceptance: keyboard-only use of the desktop editor and the
// House rules page. Tab reaches every focusable control (each control the
// semantics tree marks focusable), in a sensible order, and Shift+Tab
// walks it backwards; Enter and Space activate; Escape closes menus and
// dialogs and puts focus back where it was.

/// The accessible name of the control holding keyboard focus: the label
/// of the semantics node around the focused widget (the merged node, as
/// a screen reader reads it), or '' when nothing is focused.
String focusedLabel(WidgetTester tester) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return '';
  RenderObject? r = ctx.findRenderObject();
  // The nearest render object with a semantics node of its own.
  SemanticsNode? node;
  while (r != null && node == null) {
    node = r.debugSemantics;
    r = r.parent;
  }
  while (node != null && node.isMergedIntoParent) {
    node = node.parent;
  }
  return node?.getSemanticsData().label ?? '';
}

/// Tabs (or Shift+Tabs) from nothing focused until focus comes back to
/// the first control, and returns the labels in order.
Future<List<String>> tabCycle(WidgetTester tester, {bool back = false}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final seen = <String>[];
  for (var i = 0; i < 400; i++) {
    if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
    final label = focusedLabel(tester);
    if (seen.isNotEmpty && label == seen.first) return seen;
    seen.add(label);
  }
  fail('Tab never came back to "${seen.first}": $seen');
}

/// Labels of every enabled, focusable control on the current route, as
/// the semantics tree has them.
Set<String> focusableLabels() => {
      for (final n in find.semantics.byPredicate((n) {
        if (n.isMergedIntoParent) return false;
        final d = n.getSemanticsData();
        return d.flagsCollection.isFocused != Tristate.none &&
            d.hasAction(SemanticsAction.focus) &&
            d.label.isNotEmpty;
      }).evaluate())
        n.getSemanticsData().label,
    };

Future<void> tabTo(WidgetTester tester, Pattern label) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  for (var i = 0; i < 400; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final l = focusedLabel(tester);
    if (label is String ? l == label : label.allMatches(l).isNotEmpty) return;
  }
  fail('Tab never reached "$label"');
}

int _index(List<String> order, Pattern label) {
  final i = order.indexWhere(
      (l) => label is String ? l == label : label.allMatches(l).isNotEmpty);
  expect(i, isNonNegative, reason: '"$label" not in the Tab order: $order');
  return i;
}

void main() {
  setUpAll(loadBundledFonts);

  group('desktop editor', () {
    for (final size in const [Size(1440, 940), Size(1280, 800)]) {
      final name = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('Tab reaches every control in order at $name',
          (tester) async {
        final handle = tester.ensureSemantics();
        final session = await pumpDelve(tester, size: size);
        expect(find.byType(EditorScreen), findsOneWidget);

        Future<void> checkAll(String state) async {
          final order = await tabCycle(tester);
          final missing = focusableLabels().difference(order.toSet());
          expect(missing, isEmpty,
              reason: '$state: not reachable by Tab: $missing\norder: $order');
          expect(order.where((l) => l.isEmpty), isEmpty,
              reason: '$state: a Tab stop with no name: $order');
          final back = await tabCycle(tester, back: true);
          expect(back.toSet(), order.toSet(), reason: state);
        }

        // Loot tab.
        await checkAll('Loot tab');
        final order = await tabCycle(tester);
        // Top bar, then settings, then the map pane, then the inspector.
        final d = session.dungeon;
        expect(_index(order, 'House rules'),
            lessThan(_index(order, RegExp('^Copy seed'))));
        expect(_index(order, 'Export'),
            lessThan(_index(order, RegExp('^Small, '))));
        expect(_index(order, 'Generate dungeon'),
            lessThan(_index(order, 'DM view')));
        // Map rooms in number order.
        final rooms = [
          for (final r in [
            ...d.layout.rooms
          ]..sort((a, b) => a.number.compareTo(b.number)))
            _index(order, 'Room ${r.number}, ${d.roomLabel(r)}'),
        ];
        expect(rooms, orderedEquals([...rooms]..sort()));
        expect(rooms.first, greaterThan(_index(order, 'Zoom in')));
        expect(_index(order, 'Classic blue'),
            lessThan(_index(order, 'Reroll items')));

        // Rooms tab with a room open: its card and every row.
        session.selectRoom(d.layout.endingRoom!.number, openRoomsTab: true);
        await tester.pumpAndSettle();
        await checkAll('Rooms tab');
        handle.dispose();
      });
    }

    testWidgets('Enter and Space activate; Escape closes the Export menu',
        (tester) async {
      final session = await pumpDelve(tester, size: const Size(1440, 940));
      final cr = session.params.cr;
      await tabTo(tester, 'Raise challenge rating');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(session.params.cr, cr + 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(session.params.cr, cr + 2);

      // A size tile and a segment.
      await tabTo(tester, RegExp('^Huge, '));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(session.params.size, DungeonSize.huge);
      await tabTo(tester, 'Players');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(session.view, MapView.players);

      // A map room opens the Rooms tab.
      final room = session.dungeon.layout.rooms.first;
      await tabTo(tester, RegExp('^Room ${room.number}, '));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(session.selectedRoom, room.number);
      expect(session.inspectorTab, InspectorTab.rooms);

      // Export: Enter opens with the first row focused; Escape closes and
      // focus returns to Export.
      await tabTo(tester, 'Export');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Copy share code');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Save map PNG');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Save map PNG'), findsNothing);
      expect(focusedLabel(tester), 'Export');
    });

    testWidgets('the share-code dialog: default focused, Tab reaches both',
        (tester) async {
      await pumpDelve(tester, size: const Size(1440, 940));
      final result = showRulesDialog(tester.element(find.byType(EditorScreen)));
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Use its rules');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Keep mine');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Use its rules');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(find.text(kRulesDialogTitle), findsNothing);
    });
  });

  // Phase 5 (Main-Edit-Details.dc.html): the map shortcuts act only while
  // focus is in the map or the inspector's edit card, never while a text
  // field has focus; elsewhere the keys keep their usual meaning.
  group('desktop map shortcuts', () {
    // Adds a 3 x 3 room with a free square around it and returns its
    // number (the session selects it).
    int addRoom(DungeonSession s) {
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      expect(s.edit(AddRoom(spot)), isA<EditApplied>());
      return s.selectedRoom!;
    }

    // Clicks room [n] on the map, which selects it and focuses the map.
    Future<void> clickRoom(WidgetTester tester, DungeonSession s, int n) async {
      final room = s.dungeon.roomByNumber(n)!.room;
      final map = tester.widget<DungeonMap>(find.byKey(MapPane.mapKey));
      final origin = tester.getTopLeft(find.byKey(MapPane.mapKey));
      await tester.tapAt(origin +
          Offset(DungeonMap.gutterLeft + (room.x + 1.5) * map.cellSize,
              DungeonMap.gutterTop + (room.y + 1.5) * map.cellSize));
      await tester.pumpAndSettle();
    }

    Future<void> key(WidgetTester tester, LogicalKeyboardKey k,
        {bool shift = false}) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(k);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
    }

    testWidgets('arrows on a stepper keep the room; with the map they move it',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final n = addRoom(s);
      await tester.pumpAndSettle();
      Room room() => s.dungeon.roomByNumber(n)!.room;
      final start = room().rect;
      final cr = s.params.cr;

      // A settings stepper has focus: arrows move focus, not the room.
      await tabTo(tester, 'Raise challenge rating');
      for (final k in [
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
      ]) {
        await key(tester, k);
      }
      await key(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(room().rect, start);
      expect(s.params.cr, cr);
      expect(s.selectedRoom, n);

      // A click on the room focuses the map: arrows nudge, Shift+arrows
      // resize, each one undo step.
      await clickRoom(tester, s, n);
      expect(s.selectedRoom, n);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(room().x, start.x + 1);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(room().y, start.y + 1);
      await key(tester, LogicalKeyboardKey.arrowRight, shift: true);
      expect(room().width, start.width + 1);
      await key(tester, LogicalKeyboardKey.arrowRight, shift: true);
      await key(tester, LogicalKeyboardKey.arrowLeft, shift: true);
      expect(room().width, start.width + 1);
      expect(room().x, start.x + 1, reason: 'resizing keeps the top-left');
      // Ctrl+Z undoes the last edit (the shrink).
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(room().width, start.width + 2);

      // The edit card counts too: focus on its Narrower button.
      await tabTo(tester, 'Narrower');
      await key(tester, LogicalKeyboardKey.arrowLeft);
      expect(room().x, start.x);

      // Delete removes the selected room.
      await key(tester, LogicalKeyboardKey.delete);
      expect(s.dungeon.roomByNumber(n), isNull);
      expect(s.selection, isNull);
    });

    testWidgets('tool letters work only with the map focused, not in a note',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final n = s.dungeon.layout.roomsByNumber.first.number;

      // Nothing focused, then a settings control: R does nothing.
      await key(tester, LogicalKeyboardKey.keyR);
      expect(s.tool, DelveTool.select);
      await tabTo(tester, 'Raise challenge rating');
      await key(tester, LogicalKeyboardKey.keyR);
      expect(s.tool, DelveTool.select);

      // With the map focused each letter picks its tool.
      await clickRoom(tester, s, n);
      for (final (k, tool) in const [
        (LogicalKeyboardKey.keyR, DelveTool.drawRoom),
        (LogicalKeyboardKey.keyC, DelveTool.drawCorridor),
        (LogicalKeyboardKey.keyD, DelveTool.placeDoor),
        (LogicalKeyboardKey.keyT, DelveTool.placeTrap),
        (LogicalKeyboardKey.keyS, DelveTool.placeStairs),
        (LogicalKeyboardKey.keyE, DelveTool.erase),
        (LogicalKeyboardKey.keyV, DelveTool.select),
      ]) {
        await key(tester, k);
        expect(s.tool, tool, reason: k.keyLabel);
      }

      // Typing a note: the letters are text, not tools.
      s.selectRoom(n, openRoomsTab: true);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(ValueKey('room-detail-$n')),
          matching: find.byType(TextField)));
      await tester.pumpAndSettle();
      final field = FocusManager.instance.primaryFocus;
      await key(tester, LogicalKeyboardKey.keyR);
      await key(tester, LogicalKeyboardKey.backspace);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      expect(s.tool, DelveTool.select);
      expect(s.dungeon.roomByNumber(n), isNotNull);
      expect(FocusManager.instance.primaryFocus, field);
    });

    testWidgets('Escape: Draw room back to Select, then clears the selection',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final n = s.dungeon.layout.roomsByNumber.first.number;
      await clickRoom(tester, s, n);
      expect(s.selectedRoom, n);
      await key(tester, LogicalKeyboardKey.keyR);
      expect(s.tool, DelveTool.drawRoom);
      expect(find.byKey(MapPane.toolHintKey), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      expect(s.tool, DelveTool.select);
      expect(find.byKey(MapPane.toolHintKey), findsNothing);
      expect(s.selectedRoom, n);
      await key(tester, LogicalKeyboardKey.escape);
      expect(s.selection, isNull);

      // With nothing to do, Escape still closes the Export menu and puts
      // focus back on Export.
      await tabTo(tester, 'Export');
      await key(tester, LogicalKeyboardKey.enter);
      expect(focusedLabel(tester), 'Copy share code');
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.text('Copy share code'), findsNothing);
      expect(focusedLabel(tester), 'Export');
    });

    testWidgets('an open Export menu takes Escape before the editor',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final n = s.dungeon.layout.roomsByNumber.first.number;
      await clickRoom(tester, s, n);
      await key(tester, LogicalKeyboardKey.keyR);
      expect(s.tool, DelveTool.drawRoom);
      expect(s.selectedRoom, n);

      // Draw room on and a room selected: the editor's Escape is live,
      // but the open menu still gets the key first.
      await tabTo(tester, 'Export');
      await key(tester, LogicalKeyboardKey.enter);
      expect(focusedLabel(tester), 'Copy share code');
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.text('Copy share code'), findsNothing);
      expect(focusedLabel(tester), 'Export');
      expect(s.tool, DelveTool.drawRoom);
      expect(s.selectedRoom, n);

      // Select tool, room still selected: the same.
      s.setTool(DelveTool.select);
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.enter);
      expect(focusedLabel(tester), 'Copy share code');
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.text('Copy share code'), findsNothing);
      expect(focusedLabel(tester), 'Export');
      expect(s.selectedRoom, n);
    });

    testWidgets('card buttons that swap the card move focus into the new one',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final layout = s.dungeon.layout;
      final room = layout.roomsByNumber
          .firstWhere((r) => layout.openingsFor(r).isNotEmpty);
      final o = layout.openingsFor(room).first;
      s.selectRoom(room.number, openRoomsTab: true);
      await tester.pumpAndSettle();
      bool inEditSection() {
        var found = false;
        FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
          found = e.widget.key == Inspector.editSectionKey;
          return !found;
        });
        return found;
      }

      // A door button: the door card replaces the room card and focus
      // lands on its first type chip.
      await tabTo(
          tester,
          '${DoorChip.typeLabel(o.type)}, '
          '${o.sideOf(room).label} wall');
      await key(tester, LogicalKeyboardKey.enter);
      expect(s.selection, isA<OpeningSelection>());
      expect(focusedLabel(tester), 'Arch');
      await key(tester, LogicalKeyboardKey.tab);
      expect(focusedLabel(tester), 'Door');

      // Remove door: the empty card's Add room takes focus.
      await tabTo(tester, 'Remove door');
      await key(tester, LogicalKeyboardKey.enter);
      expect(s.selection, isNull);
      expect(focusedLabel(tester), 'Add room');

      // Add room from the empty card: focus goes to the new room's edit
      // section, where the arrows move the new room.
      await key(tester, LogicalKeyboardKey.enter);
      final n = s.selectedRoom!;
      expect(inEditSection(), isTrue, reason: focusedLabel(tester));
      final x = s.dungeon.roomByNumber(n)!.room.x;
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(s.dungeon.roomByNumber(n)!.room.x, x + 1);

      // Delete room, by its button and by the key: back to Add room.
      await tabTo(tester, 'Delete room');
      await key(tester, LogicalKeyboardKey.enter);
      expect(s.dungeon.roomByNumber(n), isNull);
      expect(focusedLabel(tester), 'Add room');
      await key(tester, LogicalKeyboardKey.enter);
      final m = s.selectedRoom!;
      await key(tester, LogicalKeyboardKey.delete);
      expect(s.dungeon.roomByNumber(m), isNull);
      expect(focusedLabel(tester), 'Add room');
    });
  });

  group('landing (desktop)', () {
    Future<DungeonLibrary> pumpLandingApp(WidgetTester tester) async {
      final lib = await loadLibrary(tester, await storeWith(Saved.all));
      await pumpDelve(tester, size: const Size(1280, 800), library: lib);
      return lib;
    }

    String spoken(DungeonLibrary lib, SavedDungeon e) =>
        DungeonSummary(e, lib.preview(e), kNow).spoken;

    testWidgets(
        'Tab goes House rules, Open share code, New dungeon, '
        'then each card and its actions', (tester) async {
      final handle = tester.ensureSemantics();
      final lib = await pumpLandingApp(tester);
      final order = await tabCycle(tester);
      expect(order.where((l) => l.isEmpty), isEmpty, reason: '$order');
      expect(order.first, 'House rules', reason: '$order');
      final tabs = _index(order, 'House rules');
      final share = _index(order, 'Open share code');
      final fresh = _index(order, 'New dungeon');
      expect(tabs, lessThan(share), reason: '$order');
      expect(share, lessThan(fresh), reason: '$order');
      // Cards in reading order (newest first: a, b, c), each followed by
      // its actions button.
      var at = fresh;
      for (final e in [Saved.a, Saved.b, Saved.c]) {
        final card = _index(order, spoken(lib, e));
        final actions = _index(order, 'Actions for ${e.displayName}');
        expect(card, greaterThan(at), reason: '$order');
        expect(actions, card + 1, reason: '$order');
        at = actions;
      }
      handle.dispose();
    });

    testWidgets('Enter on a card opens it; Enter on the Dungeons tab goes back',
        (tester) async {
      final handle = tester.ensureSemantics();
      final lib = await pumpLandingApp(tester);
      await tabTo(tester, spoken(lib, Saved.b));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      await tabTo(tester, 'Dungeons');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsNothing);
      expect(find.byType(LandingScreen), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Escape closes the actions menu and the dialogs',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLandingApp(tester);
      final actions = 'Actions for ${Saved.a.displayName}';
      await tabTo(tester, actions);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(DungeonAction.rename.key), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(DungeonAction.rename.key), findsNothing);
      expect(focusedLabel(tester), actions);

      for (final (action, title) in [
        (DungeonAction.rename, 'Rename dungeon'),
        (DungeonAction.delete, 'Delete ${Saved.a.displayName}?'),
      ]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(action.key));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text(title), findsNothing);
        expect(find.byType(LandingScreen), findsOneWidget);
      }
      handle.dispose();
    });
  });

  group('House rules', () {
    Future<DungeonSession> open(WidgetTester tester, Size size) async {
      final session = await pumpDelve(tester, size: size);
      await tabTo(tester, 'House rules');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(HouseRulesScreen), findsOneWidget);
      return session;
    }

    for (final size in const [Size(1440, 940), Size(1280, 800)]) {
      final name = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('Tab reaches every control in order at $name',
          (tester) async {
        final handle = tester.ensureSemantics();
        final session = await open(tester, size);
        final order = await tabCycle(tester);
        final missing = focusableLabels().difference(order.toSet());
        expect(missing, isEmpty,
            reason: 'not reachable by Tab: $missing\norder: $order');
        expect(order.where((l) => l.isEmpty), isEmpty, reason: '$order');

        // The top bar first, then the header buttons, the cards, and the
        // aside last, wherever the page is scrolled.
        expect(order.first, 'Dungeons');
        expect(order[1], 'Reset to defaults');
        final cards = [
          _index(order, 'Small rooms, minimum'),
          _index(order, RegExp(r'score band, minimum$')),
          _index(order, RegExp(r'^Cap for CR 1 to ')),
          _index(order, 'Boss bonus'),
          _index(order, 'Top prize count'),
          _index(order, 'Gold per CR per room'),
        ];
        expect(cards, orderedEquals([...cards]..sort()));
        // Each card's fields are done before the next card starts.
        expect(_index(order, 'Gargantuan items, maximum'),
            lessThan(_index(order, RegExp(r'score band, minimum$'))));
        // Item pools: each pool's Remove buttons, then its Add item.
        final rules = session.rules;
        for (final r in Rarity.values) {
          final add = _index(order, 'Add ${r.label} item');
          for (final item in rules.itemPools[r]!) {
            final i = _index(order, 'Remove $item');
            expect(i, lessThan(add), reason: '$item before Add ${r.label}');
            if (r.index > 0) {
              expect(
                  i,
                  greaterThan(_index(
                      order, 'Add ${Rarity.values[r.index - 1].label} item')));
            }
          }
        }
        // The aside after every card.
        expect(_index(order, 'CR'),
            greaterThan(_index(order, 'Add Legendary item')));
        expect(order.last, 'Generate with these rules');

        // Scrolled to the bottom, Tab still starts at the top bar.
        await tester.drag(
            find.byKey(HouseRulesScreen.bodyKey), const Offset(0, -3000));
        await tester.pumpAndSettle();
        final again = await tabCycle(tester);
        expect(again.first, 'Dungeons');
        expect(again, order);
        handle.dispose();
      });
    }

    testWidgets('cap menu: Enter opens, Escape closes back to the button',
        (tester) async {
      await open(tester, const Size(1280, 800));
      await tabTo(tester, RegExp(r'^Cap for CR 1 to '));
      final button = focusedLabel(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // The current option has focus.
      expect(focusedLabel(tester), button.split(': ').last);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), button);
    });

    testWidgets(
        'Add item: Enter opens a focused field; Escape and Enter '
        'hand focus back', (tester) async {
      final session = await open(tester, const Size(1280, 800));
      final before = session.rules.itemPools[Rarity.common]!.length;

      // Edit a field first: autofocus alone would leave focus there.
      await tabTo(tester, 'Gold per CR per room');
      await tester.enterText(
          find.bySemanticsLabel('Gold per CR per room'), '30');
      await tester.pumpAndSettle();

      await tabTo(tester, 'Add Common item');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'New Common item');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('New Common item'), findsNothing);
      expect(focusedLabel(tester), 'Add Common item');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.bySemanticsLabel('New Common item'), 'Lucky coin');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Lucky coin'), findsOneWidget);
      expect(focusedLabel(tester), 'Add Common item');
      // The draft gained the item (not saved yet).
      expect(session.rules.itemPools[Rarity.common]!.length, before);
    });

    testWidgets('discard dialog: focused default; Escape restores focus',
        (tester) async {
      await open(tester, const Size(1280, 800));
      await tabTo(tester, 'Gold per CR per room');
      await tester.enterText(
          find.bySemanticsLabel('Gold per CR per room'), '30');
      await tester.pumpAndSettle();
      await tabTo(tester, 'Dungeons');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(kDiscardTitle), findsOneWidget);
      expect(focusedLabel(tester), 'Keep editing');
      // Both buttons can be reached.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Discard');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(kDiscardTitle), findsNothing);
      expect(focusedLabel(tester), 'Dungeons');
      // Enter on the default keeps editing.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedLabel(tester), 'Keep editing');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(kDiscardTitle), findsNothing);
      expect(find.byType(HouseRulesScreen), findsOneWidget);
    });
  });

  group('phone map editing', () {
    Future<void> enter(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    // Focus is on a control inside the phone map (not dropped onto the
    // route's scope).
    void expectFocusInMap() {
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      expect(focus, isNot(isA<FocusScopeNode>()), reason: '$focus');
      expect(focus!.ancestors.any((n) => n.debugLabel == 'Phone map'), isTrue,
          reason: '$focus');
    }

    testWidgets('dock, edit bar, floor chip and sheets work from the keyboard',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final s = DungeonSession(started: true);
      s.apply(s.params.copyWith(floors: 2));
      await pumpDelve(tester, size: const Size(390, 844), session: s);

      // A dock tool by Tab and Enter, then the edit bar's buttons.
      await tabTo(tester, 'Draw room');
      await enter(tester);
      expect(s.tool, DelveTool.drawRoom);
      final order = await tabCycle(tester);
      // Redo is off (nothing to redo), so not a Tab stop.
      for (final label in ['Undo', 'Done editing', 'Select']) {
        _index(order, label);
      }
      // Undo that empties the history hands focus to Redo (the second
      // Undo takes back the second floor).
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      expect(s.edit(AddRoom(spot)), isA<EditApplied>());
      s.selectRoom(null);
      await tester.pumpAndSettle();
      await tabTo(tester, 'Undo');
      await enter(tester);
      expect(s.canUndo, isTrue);
      expect(focusedLabel(tester), 'Undo');
      await enter(tester);
      expect(s.canUndo, isFalse);
      expect(focusedLabel(tester), 'Redo');
      // Redo that empties the redo list hands focus back to Undo.
      await enter(tester);
      await enter(tester);
      expect(s.canRedo, isFalse);
      expect(s.dungeon.floors, hasLength(2));
      expect(focusedLabel(tester), 'Undo');

      // Done takes itself away: focus goes to the dock's Select.
      await tabTo(tester, 'Done editing');
      await enter(tester);
      expect(s.tool, DelveTool.select);
      expect(focusedLabel(tester), 'Select');

      // The floor chip opens the Floors sheet; a row switches floor.
      await tabTo(tester, 'Floor 1 of 2, change floor');
      await enter(tester);
      expect(find.text('Add floor below'), findsOneWidget);
      await tabTo(tester, RegExp(r'^Floor 2, '));
      await enter(tester);
      expect(s.floorIndex, 1);

      // The selection bar: Tab reaches its buttons; Remove moves focus
      // back to the map rather than dropping it.
      s.setFloor(0);
      final trap = s.dungeon.layout.traps.first;
      s.select(TrapSelection(0, trap));
      await tester.pumpAndSettle();
      await tabTo(tester, 'Close selection');
      await tabTo(tester, RegExp(r'^Remove'));
      await enter(tester);
      expect(s.dungeon.layout.traps, isNot(contains(trap)));
      expectFocusInMap();

      // Delete room closes the room sheet; focus goes into the map.
      final room = s.dungeon.layout.roomsByNumber.last;
      s.selectRoom(room.number);
      await tester.pumpAndSettle();
      await tabTo(tester, 'Delete room');
      await enter(tester);
      expect(s.dungeon.roomByNumber(room.number), isNull);
      expectFocusInMap();

      // A door row selects the door; focus goes into the selection bar.
      final withDoor = s.dungeon.layout.roomsByNumber.firstWhere(
          (r) => RoomDetail.notableDoors(s.dungeon, r).isNotEmpty);
      final door = RoomDetail.notableDoors(s.dungeon, withDoor).first;
      s.selectRoom(withDoor.number);
      await tester.pumpAndSettle();
      await tabTo(tester, RegExp('^${DoorChip.typeLabel(door.type)}, '));
      await enter(tester);
      expect(s.selection, isA<OpeningSelection>());
      final focus = FocusManager.instance.primaryFocus!;
      expect(
          focus.ancestors.any((n) => n.debugLabel == 'Phone selection bar'),
          isTrue,
          reason: '$focus');
      s.select(null);
      await tester.pumpAndSettle();

      // Remove floor 2 takes the floor chip away; focus goes into the map.
      await tabTo(tester, 'Floor 1 of 2, change floor');
      await enter(tester);
      await tabTo(tester, RegExp(r'^Remove floor 2'));
      await enter(tester);
      expect(s.dungeon.floors, hasLength(1));
      expect(find.byKey(const ValueKey('phone-floor-chip')), findsNothing);
      expectFocusInMap();
      semantics.dispose();
    });
  });
}
