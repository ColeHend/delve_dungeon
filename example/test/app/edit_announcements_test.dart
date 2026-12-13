import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/edit_announcements.dart';
import 'package:delve_dungeon_example/app/edit_details.dart' show cellName;
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/phone/floor_sheet.dart';
import 'package:delve_dungeon_example/phone/grid_sheet.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../a11y/a11y_support.dart';
import '../landing/landing_support.dart';

// Phase 7: what a screen reader hears after a hand edit, the same on both
// hosts ([editAnnouncement] through runEdit), and the Floors sheet's own.

final _gen = DungeonGenerator();

/// A blank one-floor 25 × 25 dungeon.
Dungeon _blank() {
  const params = DungeonParams(seed: 1);
  return _gen.build(params, floors: [DungeonLayout.blank(25, 25)]);
}

/// Applies [op] to [d] on [floor] (it must go through) and returns what is
/// announced and the dungeon after it.
(String?, Dungeon) _say(Dungeon d, EditOp op, {int floor = 0}) {
  final r = applyEdit(d, floor, op);
  expect(r, isA<EditApplied>(), reason: '$op: $r');
  final applied = r as EditApplied;
  final after = _gen.build(applied.params, floors: applied.floors);
  return (editAnnouncement(op, applied, d, after, floor: floor), after);
}

void main() {
  setUpAll(loadBundledFonts);

  group('editAnnouncement', () {
    test('rooms', () {
      var d = _blank();
      String? said;
      (said, d) = _say(d, const AddRoom(GridRect(2, 2, 4, 4)));
      expect(said, 'Room 1 added');
      (said, d) = _say(d, const AddRoom(GridRect(10, 2, 3, 3)));
      expect(said, 'Room 2 added');
      (said, d) = _say(d, const MoveRoom(2, 1, 2));
      expect(said, 'Room 2 moved to L 5');
      (said, d) = _say(d, const ResizeRoom(2, GridRect(11, 4, 5, 6)));
      expect(said, 'Room 2 is now 5 by 6');
      (said, d) = _say(d, const SetRoomKind(2, RoomKind.trap));
      expect(said, 'Room 2: Trap room');
      (said, d) = _say(d, const Renumber());
      expect(said, 'Rooms renumbered');
      (said, d) = _say(d, const DeleteRoom(2));
      expect(said, 'Room 2 deleted');
    });

    test('corridors, doors, traps, stairs and erasing', () {
      var d = _blank();
      String? said;
      (_, d) = _say(d, const AddRoom(GridRect(2, 2, 4, 4)));
      (said, d) = _say(
          d,
          const PaintCorridor([
            GridPoint(6, 3),
            GridPoint(7, 3),
            GridPoint(8, 3),
            GridPoint(9, 3),
            GridPoint(10, 3),
            GridPoint(11, 3),
          ]));
      expect(said, 'Corridor drawn, 6 squares');
      // Over squares that are corridor already: nothing to count.
      (said, d) = _say(d, const PaintCorridor([GridPoint(7, 3)]));
      expect(said, 'Corridor drawn');
      (said, d) = _say(d, const PaintCorridor([GridPoint(7, 4)]));
      expect(said, 'Corridor drawn, 1 square');

      const wall = GridEdge(6, 3, true);
      (said, d) = _say(d, const SetOpening(wall, DoorType.door));
      expect(said, 'Door added');
      (said, d) = _say(d, const SetOpening(wall, DoorType.locked));
      expect(said, 'Door: locked');
      (said, d) = _say(d, const SetOpening(wall, DoorType.secret));
      expect(said, 'Door: secret');
      (said, d) = _say(d, const SetOpening(wall, null));
      expect(said, 'Door removed');
      (said, d) = _say(d, const SetOpening(wall, DoorType.arch));
      expect(said, 'Door added: arch');

      (said, d) = _say(d, const ToggleTrap(GridPoint(3, 3)));
      expect(said, 'Trap added at D 4');
      (said, d) = _say(d, const ToggleTrap(GridPoint(3, 3)));
      expect(said, 'Trap removed');

      (said, d) = _say(d, const SetStairs(GridPoint(4, 4), StairsDirection.up));
      expect(said, 'Stairs in placed');
      (said, d) = _say(d, const RemoveStairs(StairsDirection.up));
      expect(said, 'Stairs removed');

      // Two corridor squares and a rock one: two squares change.
      (said, d) = _say(
          d,
          const EraseCells(
              [GridPoint(10, 3), GridPoint(11, 3), GridPoint(20, 20)]));
      expect(said, 'Erased 2 squares');
    });

    test('floors and the grid', () {
      var d = _blank();
      String? said;
      (_, d) = _say(d, const AddRoom(GridRect(2, 2, 4, 4)));
      (said, d) = _say(d, const AddFloor(blank: true));
      expect(said, 'Floor 2 added');
      (said, d) =
          _say(d, const SetStairs(GridPoint(3, 3), StairsDirection.down));
      expect(said, 'Stairs down placed');
      (_, d) = _say(d, const AddRoom(GridRect(2, 2, 4, 4)), floor: 1);
      (said, d) = _say(d, const SetStairs(GridPoint(4, 4), StairsDirection.up),
          floor: 1);
      expect(said, 'Stairs up placed');
      (said, d) = _say(d, const RemoveFloor(), floor: 1);
      expect(said, 'Floor 2 removed');
      (said, d) = _say(d, const ResizeGrid(30, 28));
      expect(said, 'Grid is now 30 by 28');
    });

    test('floorCountAnnouncement', () {
      expect(floorCountAnnouncement(2, 3), 'Floor 3 added');
      expect(floorCountAnnouncement(1, 3), 'Floors 2 to 3 added');
      expect(floorCountAnnouncement(3, 2), 'Floor 3 removed');
      expect(floorCountAnnouncement(5, 2), 'Floors 3 to 5 removed');
      expect(floorCountAnnouncement(2, 2), isNull);
    });
  });

  group('hosts announce edits', () {
    testWidgets(
        'desktop: a drawn room is read out; each move or resize once, '
        'from a stepper, an arrow key or a drag', (tester) async {
      final semantics = tester.ensureSemantics();
      final said = Announcements.record(tester);
      final s = await pumpDelve(tester, size: const Size(1440, 940));
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      s.setTool(DelveTool.drawRoom);
      await tester.pumpAndSettle();
      final f = find.byKey(MapPane.mapKey);
      final cell = tester.widget<DungeonMap>(f).cellSize;
      Offset at(int x, int y) =>
          tester.getTopLeft(f) +
          Offset(DungeonMap.gutterLeft + (x + 0.5) * cell,
              DungeonMap.gutterTop + (y + 0.5) * cell);
      final g = await tester.startGesture(at(spot.x, spot.y),
          kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(Offset.lerp(
            at(spot.x, spot.y), at(spot.right - 1, spot.bottom - 1), i / 6)!);
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
      final n = s.selectedRoom!;
      expect(said.messages, ['Room $n added']);

      // Wider, with the Edit room card showing: read out once, by runEdit
      // (the stepper itself stays quiet).
      s.setInspectorTab(InspectorTab.rooms);
      await tester.pumpAndSettle();
      said.messages.clear();
      final wider = find.bySemanticsLabel('Wider');
      await tester.ensureVisible(wider);
      await tester.pumpAndSettle();
      await tester.tap(wider);
      await tester.pumpAndSettle();
      expect(s.dungeon.layout.roomByNumber(n).width, 4);
      expect(said.messages, ['Room $n is now 4 by 3']);

      // Arrow keys with the map focused: one message each, though the
      // card's Column, Row and size steppers change too.
      Room room() => s.dungeon.roomByNumber(n)!.room;
      final origin = tester.getTopLeft(f);
      await tester.tapAt(origin +
          Offset(DungeonMap.gutterLeft + (room().x + 1.5) * cell,
              DungeonMap.gutterTop + (room().y + 1.5) * cell));
      await tester.pumpAndSettle();
      expect(s.selectedRoom, n);
      expect(find.byKey(const ValueKey('room-column')), findsOneWidget);
      said.messages.clear();
      final x0 = room().x;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(room().x, x0 + 1);
      expect(said.messages,
          ['Room $n moved to ${cellName(GridPoint(room().x, room().y))}']);
      said.messages.clear();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(said.messages, ['Room $n is now 4 by 4']);
      semantics.dispose();
    });

    testWidgets(
        'desktop: a deleted room is read out, unless the cleared-work snack '
        'bar says so', (tester) async {
      final semantics = tester.ensureSemantics();
      final said = Announcements.record(tester);
      await pumpLanding(tester, const Size(1440, 940), entries: const []);
      await tester.tap(find.byKey(LandingScreen.newDungeonKey));
      await tester.pumpAndSettle();
      final s = DungeonScope.read(tester.element(find.byType(EditorScreen)));
      Future<void> delete(int n) async {
        s.selectRoom(n, openRoomsTab: true);
        await tester.pumpAndSettle();
        said.messages.clear();
        final button = find.byKey(Inspector.deleteRoomKey);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(s.dungeon.roomByNumber(n), isNull);
      }

      await delete(2);
      expect(said.messages, contains('Room 2 deleted'));

      s.setNote(3, 'Ogre');
      await delete(3);
      expect(find.text('Room 3 and its notes deleted'), findsOneWidget);
      expect(said.messages, isNot(contains('Room 3 deleted')));
      semantics.dispose();
    });

    testWidgets('phone: a room drawn with one finger; Add floor below',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final said = Announcements.record(tester);
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      await tester.tap(find.bySemanticsLabel('Draw room'));
      await tester.pumpAndSettle();
      final f = find.byKey(PhoneMapScreen.dungeonMapKey);
      final map = tester.widget<DungeonMap>(f);
      final box = tester.renderObject<RenderBox>(f);
      final gutter = map.showCoordinates
          ? const Offset(DungeonMap.gutterLeft, DungeonMap.gutterTop)
          : Offset.zero;
      Offset at(int x, int y) => box.localToGlobal(
          gutter + Offset((x + 0.5) * map.cellSize, (y + 0.5) * map.cellSize));
      final from = at(spot.x, spot.y);
      final to = at(spot.right - 1, spot.bottom - 1);
      final g = await tester.startGesture(from);
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(Offset.lerp(from, to, i / 6)!);
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
      final n = s.selectedRoom!;
      expect(said.messages, ['Room $n added']);

      // The Floors sheet, from a two-floor dungeon's chip.
      await tester.tap(find.bySemanticsLabel('Close room').last);
      await tester.pumpAndSettle();
      s.apply(s.params.copyWith(floors: 2));
      await tester.pumpAndSettle();
      said.messages.clear();
      await tester.tap(find.byKey(PhoneMapScreen.floorChipKey));
      await tester.pumpAndSettle();
      final add = find.byKey(FloorSheet.addKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(s.dungeon.floors, hasLength(3));
      // Once: the hidden New dungeon form's Floors stepper keeps quiet.
      expect(said.messages, ['Floor 3 added']);
      semantics.dispose();
    });

    testWidgets('phone: Grid size Apply is read out once', (tester) async {
      final semantics = tester.ensureSemantics();
      final said = Announcements.record(tester);
      final s = await pumpDelve(tester, size: const Size(390, 844));
      s.startBlank(s.params.copyWith(gridWidth: 25, gridHeight: 25));
      s.edit(const AddRoom(GridRect(2, 2, 4, 4)));
      s.select(null);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(MoreMenu.gridSizeKey));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('grid-width')),
              matching: find.byType(EditableText)),
          '30');
      await tester.pump();
      said.messages.clear();
      await tester.tap(find.byKey(GridSheet.applyKey));
      await tester.pumpAndSettle();
      expect(s.params.gridWidth, 30);
      expect(said.messages, ['Grid is now 30 by 25']);
      semantics.dispose();
    });
  });
}
