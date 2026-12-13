import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/edit_details.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/phone/floor_sheet.dart';
import 'package:delve_dungeon_example/phone/grid_sheet.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/room_sheet.dart';
import 'package:delve_dungeon_example/phone/selection_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../a11y/a11y_support.dart';
import '../landing/landing_support.dart';
import '../support/app_flow.dart';

// Phase 6: the phone map edits. The floor chip and Floors sheet, the live
// dock with its edit bar, one-finger drawing and two-finger pan/zoom, the
// selection bar for doors, traps and stairs, the Room sheet's Edit room
// section, the More menu's Grid size, Renumber and all-floors image, the
// New dungeon form's blank start and "Generate new map", and system back.

DungeonSession _floors(int n) {
  final s = DungeonSession(started: true);
  s.apply(s.params.copyWith(floors: n));
  return s;
}

Finder _label(String label) => find.bySemanticsLabel(label);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The centre of cell ([x], [y]) of the phone map, in global coordinates
/// (through the viewer's zoom).
Offset _cell(WidgetTester tester, num x, num y) {
  final f = find.byKey(PhoneMapScreen.dungeonMapKey);
  final map = tester.widget<DungeonMap>(f);
  final box = tester.renderObject<RenderBox>(f);
  final g = map.showCoordinates
      ? const Offset(DungeonMap.gutterLeft, DungeonMap.gutterTop)
      : Offset.zero;
  return box.localToGlobal(
      g + Offset((x + 0.5) * map.cellSize, (y + 0.5) * map.cellSize));
}

Future<void> _drag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from);
  const steps = 6;
  for (var i = 1; i <= steps; i++) {
    await g.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump();
  }
  await g.up();
  await tester.pumpAndSettle();
}

TransformationController _viewer(WidgetTester tester) => tester
    .widget<PhoneMapViewport>(find.byKey(PhoneMapScreen.mapKey))
    .controller!;

double _zoom(WidgetTester tester) => _viewer(tester).value.getMaxScaleOnAxis();

void _zoomIn(WidgetTester tester) =>
    _viewer(tester).value = Matrix4.diagonal3Values(2, 2, 1);

final _editBar = find.byKey(PhoneMapScreen.editBarKey);
final _bar = find.byKey(PhoneSelectionBar.barKey);

void main() {
  setUpAll(loadBundledFonts);

  group('floors', () {
    testWidgets('one floor: the grid label, no chip', (tester) async {
      await pumpDelve(tester, size: const Size(390, 844));
      expect(find.byKey(PhoneMapScreen.floorChipKey), findsNothing);
      expect(find.byKey(const ValueKey('phone-map-grid')), findsOneWidget);
    });

    testWidgets('the floor chip opens the Floors sheet, which switches floor',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(3));
      final chip = find.byKey(PhoneMapScreen.floorChipKey);
      expect(chip, findsOneWidget);
      expect(find.text('Floor 1 of 3'), findsOneWidget);
      expect(find.byKey(const ValueKey('phone-map-grid')), findsNothing);
      // 44 px touch target around the 36 px chip.
      expect(tester.getSize(chip).height, greaterThanOrEqualTo(44));
      expect(find.text(PhoneMapScreen.floorsHint), findsOneWidget);

      await _tap(tester, chip);
      expect(find.byType(FloorSheet), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(FloorSheet.rowKey(i)), findsOneWidget);
      }
      await _tap(tester, find.byKey(FloorSheet.rowKey(1)));
      expect(s.floorIndex, 1);
      expect(find.byType(FloorSheet), findsNothing);
      expect(find.text('Floor 2 of 3'), findsOneWidget);
      final editor =
          tester.widget<DungeonMapEditor>(find.byKey(PhoneMapScreen.editorKey));
      expect(identical(editor.layout, s.dungeon.floors[1]), isTrue);
    });

    testWidgets('the boss skull shows only on the final room\'s floor',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(2));
      expect(s.params.showsBossMarker, isTrue);
      DungeonMap map() =>
          tester.widget<DungeonMap>(find.byKey(PhoneMapScreen.dungeonMapKey));
      // Floor 1 without its stairs down has no end room of its own.
      expect(
          s.edit(const RemoveStairs(StairsDirection.down)), isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(s.floorIndex, 0);
      expect(map().showBossMarker, isFalse);
      s.setFloor(1);
      await tester.pumpAndSettle();
      expect(map().showBossMarker, isTrue);
      expect(map().bossRoomNumber, s.dungeon.finalRoom!.number);
    });

    testWidgets('Add floor below and Remove floor N', (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(2));
      await _tap(tester, find.byKey(PhoneMapScreen.floorChipKey));
      expect(find.byKey(FloorSheet.removeKey), findsOneWidget);
      expect(find.text('Remove floor 2'), findsOneWidget);
      await _tap(tester, find.byKey(FloorSheet.addKey));
      expect(s.dungeon.floors, hasLength(3));
      expect(s.params.floors, 3);
      expect(find.byKey(FloorSheet.rowKey(2)), findsOneWidget);
      expect(find.text('Remove floor 3'), findsOneWidget);

      await _tap(tester, find.byKey(FloorSheet.removeKey));
      expect(s.dungeon.floors, hasLength(2));
      // Removing closes the sheet; one undo step brings the floor back.
      expect(find.byType(FloorSheet), findsNothing);
      s.undo();
      await tester.pumpAndSettle();
      expect(s.dungeon.floors, hasLength(3));
    });

    testWidgets('one floor: no Remove; Add is off at the most floors',
        (tester) async {
      final s1 = await pumpDelve(tester, size: const Size(390, 844));
      // One floor shows no chip; open the sheet directly.
      showFloorSheet(tester.element(find.byType(PhoneMapScreen)));
      await tester.pumpAndSettle();
      expect(find.byKey(FloorSheet.removeKey), findsNothing);
      await tester.tap(find.byKey(FloorSheet.addKey));
      await tester.pumpAndSettle();
      expect(s1.dungeon.floors, hasLength(2));
      await _back(tester);

      s1.apply(s1.params.copyWith(floors: DungeonParams.maxFloors));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(PhoneMapScreen.floorChipKey));
      await tester.tap(find.byKey(FloorSheet.addKey), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(s1.dungeon.floors, hasLength(DungeonParams.maxFloors));
    });

    testWidgets(
        'removing a floor with rooms shows the cleared-work snackbar '
        '(dungeon route)', (tester) async {
      final landing = await pumpLanding(tester, const Size(390, 844));
      await tester.tap(find.text('Session 12: Goblin warren'));
      await tester.pumpAndSettle();
      final s = landing.session(tester);
      s.apply(s.params.copyWith(floors: 2));
      // A hand edit makes the map custom: floor 2's rooms are work.
      expect(s.edit(AddRoom(firstFreeRect(s.dungeon.layout, 3, 3)!)),
          isA<EditApplied>());
      s.select(null);
      await tester.pumpAndSettle();
      expect(s.dungeon.floors[1].roomsByNumber, isNotEmpty);
      await _tap(tester, find.byKey(PhoneMapScreen.floorChipKey));
      await _tap(tester, find.byKey(FloorSheet.removeKey));
      expect(s.dungeon.floors, hasLength(1));
      expect(find.text('Floor 2 removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.dungeon.floors, hasLength(2));
    });
  });

  group('dock and edit bar', () {
    testWidgets('every tool is live; each drawing tool shows the edit bar',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      expect(_editBar, findsNothing);
      for (final tool in DelveTool.values.skip(1)) {
        await _tap(tester, _label(tool.label));
        expect(s.tool, tool, reason: tool.label);
        expect(_editBar, findsOneWidget, reason: tool.label);
        // Place stairs shows its Up | Down choice in place of the hint.
        expect(find.text(PhoneMapScreen.toolHint(tool)),
            tool == DelveTool.placeStairs ? findsNothing : findsOneWidget,
            reason: tool.label);
        expect(find.byKey(PhoneMapScreen.stairsDirectionKey),
            tool == DelveTool.placeStairs ? findsOneWidget : findsNothing);
        // The bar is at least 52 tall (Phone-Map-Editing.dc.html).
        expect(tester.getSize(_editBar).height, greaterThanOrEqualTo(52));
      }
      await _tap(tester, find.byKey(PhoneMapScreen.doneKey));
      expect(s.tool, DelveTool.select);
      expect(_editBar, findsNothing);
      expect(find.text(PhoneMapScreen.selectHint), findsOneWidget);
    });

    testWidgets('Place stairs: Down by default above a floor without them',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(2));
      expect(
          s.edit(const RemoveStairs(StairsDirection.down)), isA<EditApplied>());
      s.setTool(DelveTool.placeStairs);
      await tester.pumpAndSettle();
      DungeonMapEditor editor() =>
          tester.widget<DungeonMapEditor>(find.byKey(PhoneMapScreen.editorKey));
      expect(editor().stairsDirection, StairsDirection.down);
      await _tap(
          tester,
          find.descendant(
              of: find.byKey(PhoneMapScreen.stairsDirectionKey),
              matching: find.text('Up')));
      expect(editor().stairsDirection, StairsDirection.up);
    });

    testWidgets('one finger draws a room in one step; Undo and Redo',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final before = s.dungeon.totalRooms;
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      await _tap(tester, _label('Draw room'));
      await _drag(tester, _cell(tester, spot.x, spot.y),
          _cell(tester, spot.right - 1, spot.bottom - 1));
      expect(s.dungeon.totalRooms, before + 1);
      final added = s.dungeon.layout.roomAt(spot.x + 1, spot.y + 1)!;
      expect(added.rect, spot);
      expect(s.custom, isTrue);
      // The new room is selected (its sheet opens, as on desktop); close it
      // to keep drawing.
      expect(s.selectedRoom, added.number);
      await _tap(tester, _label('Close room').last);
      expect(s.tool, DelveTool.drawRoom);

      await _tap(tester, find.byTooltip('Undo'));
      expect(s.dungeon.totalRooms, before);
      expect(s.canUndo, isFalse);
      await _tap(tester, find.byTooltip('Redo'));
      expect(s.dungeon.totalRooms, before + 1);
    });

    testWidgets('two fingers pan and zoom without drawing', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final before = s.dungeon.totalRooms;
      await _tap(tester, _label('Draw room'));
      final centre = tester.getCenter(find.byKey(PhoneMapScreen.mapKey));
      final a =
          await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
      await tester.pump();
      final b =
          await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
      await tester.pump();
      for (var i = 1; i <= 6; i++) {
        await a.moveTo(centre - Offset(20 + i * 12.0, 0));
        await b.moveTo(centre + Offset(20 + i * 12.0, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(_zoom(tester), greaterThan(1.5));
      expect(s.dungeon.totalRooms, before);
      expect(s.canUndo, isFalse);

      // Two fingers moving together pan the zoomed map.
      final zoom = _zoom(tester);
      final from = _viewer(tester).value.getTranslation();
      final c =
          await tester.startGesture(centre - const Offset(20, 0), pointer: 3);
      await tester.pump();
      final d =
          await tester.startGesture(centre + const Offset(20, 0), pointer: 4);
      await tester.pump();
      for (var i = 1; i <= 6; i++) {
        await c.moveTo(centre - const Offset(20, 0) + Offset(i * 8.0, i * 8.0));
        await d.moveTo(centre + const Offset(20, 0) + Offset(i * 8.0, i * 8.0));
        await tester.pump();
      }
      await c.up();
      await d.up();
      await tester.pumpAndSettle();
      final to = _viewer(tester).value.getTranslation();
      expect(to.x, greaterThan(from.x + 10));
      expect(to.y, greaterThan(from.y + 10));
      expect(_zoom(tester), closeTo(zoom, 0.05));
      expect(s.dungeon.totalRooms, before);
      expect(s.canUndo, isFalse);
    });

    testWidgets('a room drawn on the zoomed map lands where it was drawn',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      s.startBlank(s.params.copyWith(floors: 1));
      await tester.pumpAndSettle();
      final editor = tester.state(find.byKey(PhoneMapScreen.editorKey));
      _zoomIn(tester);
      await tester.pump();
      await _tap(tester, _label('Draw room'));
      await _drag(tester, _cell(tester, 1, 1), _cell(tester, 4, 5));
      expect(s.dungeon.totalRooms, 1);
      expect(s.dungeon.layout.roomByNumber(1).rect, const GridRect(1, 1, 4, 5));
      expect(_zoom(tester), 2);
      // The edit kept the editor (and the room focus targets in it).
      expect(
          identical(tester.state(find.byKey(PhoneMapScreen.editorKey)), editor),
          isTrue);
    });

    testWidgets('zoom survives an edit; resets on a floor switch and new map',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(2));
      _zoomIn(tester);
      await tester.pump();
      final editor = tester.state(find.byKey(PhoneMapScreen.editorKey));
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      expect(s.edit(AddRoom(spot)), isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(_zoom(tester), 2);
      // Not remounted by the edit (no ObjectKey(layout) on the map).
      expect(
          identical(tester.state(find.byKey(PhoneMapScreen.editorKey)), editor),
          isTrue);
      s.setTool(DelveTool.drawRoom);
      await tester.pumpAndSettle();
      expect(_zoom(tester), 2);
      s.undo();
      await tester.pumpAndSettle();
      expect(_zoom(tester), 2, reason: 'undoing an edit keeps the zoom');

      s.setFloor(1);
      await tester.pumpAndSettle();
      expect(_zoom(tester), 1);

      _zoomIn(tester);
      await tester.pump();
      s.generate(s.params.copyWith(seed: s.params.seed + 1));
      await tester.pumpAndSettle();
      expect(_zoom(tester), 1);

      // Opening another dungeon (a library entry) resets it too.
      _zoomIn(tester);
      await tester.pump();
      s.reset(params: s.params.copyWith(seed: s.params.seed + 7));
      await tester.pumpAndSettle();
      expect(_zoom(tester), 1);
    });

    testWidgets('a rotation keeps the zoomed view inside the map',
        (tester) async {
      await pumpDelve(tester, size: const Size(390, 844));
      final side = tester.getSize(find.byKey(PhoneMapScreen.mapKey)).width;
      // 3x, panned to the bottom-right corner.
      _viewer(tester).value = Matrix4.identity()
        ..translateByDouble(-2 * side, -2 * side, 0, 1)
        ..scaleByDouble(3, 3, 1, 1);
      await tester.pump();
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      final now = tester.getSize(find.byKey(PhoneMapScreen.mapKey)).width;
      expect(now, isNot(side));
      final m = _viewer(tester).value;
      expect(m.getMaxScaleOnAxis(), closeTo(3, 1e-9));
      // Still the bottom-right corner, of the new side.
      expect(m.getTranslation().x, closeTo(-2 * now, 1e-6));
      expect(m.getTranslation().y, closeTo(-2 * now, 1e-6));
    });
  });

  group('selection bar', () {
    testWidgets('door: type change and Remove', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final layout = s.dungeon.layout;
      final o = layout.openings.values.first;
      final edge = GridEdge(o.x, o.y, o.vertical);
      s.select(OpeningSelection(0, edge));
      await tester.pumpAndSettle();
      expect(_bar, findsOneWidget);
      final info = SelectionCardInfo.of(s.dungeon, s.selection)!;
      expect(find.text(info.shortTitle), findsOneWidget);
      // Above the loot peek, clear of the dock.
      final dock = find.bySemanticsLabel('Map tools');
      expect(tester.getRect(_bar).top,
          greaterThanOrEqualTo(tester.getRect(dock).bottom));
      final t = o.type == DoorType.locked ? DoorType.secret : DoorType.locked;
      await _tap(
          tester,
          find.descendant(
              of: find.byKey(PhoneSelectionBar.doorTypeKey),
              matching: find.text(DoorChip.typeLabel(t))));
      expect(s.dungeon.layout.openings[o.key]!.type, t);
      await _tap(tester, find.byKey(PhoneSelectionBar.removeKey));
      expect(s.dungeon.layout.openings.containsKey(o.key), isFalse);
      expect(s.selection, isNull);
      expect(_bar, findsNothing);
    });

    testWidgets('trap: Remove trap; close clears the selection',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final trap = s.dungeon.layout.traps.first;
      s.select(TrapSelection(0, trap));
      await tester.pumpAndSettle();
      expect(find.text('Trap at ${columnLabel(trap.x)}${trap.y + 1}'),
          findsOneWidget);
      await _tap(tester, _label('Close selection'));
      expect(s.selection, isNull);
      s.select(TrapSelection(0, trap));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(PhoneSelectionBar.removeKey));
      expect(s.dungeon.layout.traps, isNot(contains(trap)));
    });

    testWidgets('stairs: Go to floor', (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: _floors(3));
      s.select(const StairsSelection(0, StairsDirection.down));
      await tester.pumpAndSettle();
      expect(find.text('Stairs down · to floor 2'), findsOneWidget);
      await _tap(tester, find.byKey(PhoneSelectionBar.goToFloorKey));
      expect(s.floorIndex, 1);
      expect(s.selection, isNull);
      expect(find.text('Floor 2 of 3'), findsOneWidget);
    });
  });

  group('Room sheet Edit room', () {
    testWidgets('kind, size, position and Delete room', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      // A blank map with one room, room for it to grow and move.
      s.startBlank(s.params.copyWith(floors: 1));
      s.edit(const AddRoom(GridRect(4, 4, 4, 4)));
      s.selectRoom(1);
      await tester.pumpAndSettle();
      final section = find.byKey(PhoneRoomEditSection.sectionKey);
      expect(section, findsOneWidget);
      Room room() => s.dungeon.layout.roomByNumber(1);

      await _tap(tester, _label('Wider'));
      expect(room().width, 5);
      await _tap(tester, _label('Taller'));
      expect(room().height, 5);
      expect(find.textContaining('5 × 5 squares'), findsOneWidget);
      await _tap(tester, _label('Move right one column'));
      expect(room().x, 5);
      await _tap(tester, _label('Move down one row'));
      expect(room().y, 5);

      final kind =
          room().kind == RoomKind.puzzle ? RoomKind.treasure : RoomKind.puzzle;
      s.setPurpose(1, 'Fight');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(ValueKey('kind-${kind.name}')));
      expect(room().kind, kind);
      expect(s.purposeOverrides[1], isNull,
          reason: 'picking a kind drops the purpose override');

      await _tap(tester, find.byKey(PhoneRoomEditSection.deleteKey));
      expect(s.dungeon.totalRooms, 0);
      expect(s.selectedRoom, isNull);
    });

    testWidgets('a door row selects the door', (tester) async {
      // The artboards' sample: room 5 has a locked and a secret door.
      final s = await pumpDelve(tester,
          size: const Size(390, 844),
          session: DungeonSession(
              started: true,
              params: const DungeonParams(
                  seed: 2237996292,
                  size: DungeonSize.medium,
                  cr: 4,
                  rooms: 5,
                  danger: Danger.mixed,
                  boss: false)));
      final room = s.dungeon.layout.roomByNumber(5);
      final o = RoomDetail.notableDoors(s.dungeon, room).first;
      s.selectRoom(room.number);
      await tester.pumpAndSettle();
      final name = '${DoorChip.typeLabel(o.type)}, '
          '${o.sideOf(room).label} wall';
      await _tap(tester, _label(name).first);
      expect(s.selection, OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      expect(_bar, findsOneWidget);

      // With a drawing tool still on (just after drawing a room) the door
      // row goes back to Select, so no door is selected under it.
      s.setTool(DelveTool.drawRoom);
      s.selectRoom(room.number);
      await tester.pumpAndSettle();
      expect(
          tester.getSize(_label(name).first).height, greaterThanOrEqualTo(44));
      await _tap(tester, _label(name).first);
      expect(s.tool, DelveTool.select);
      expect(s.selection, OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      expect(_editBar, findsNothing);
    });

    testWidgets('the purpose chips run out to the sheet edges', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      s.selectRoom(s.dungeon.layout.roomsByNumber.first.number);
      await tester.pumpAndSettle();
      // The sheet's vertical scroll view spans the sheet, so it does not
      // clip the chip row's bleed when the Edit room section makes it
      // scroll.
      final view = find.descendant(
          of: find.byType(RoomSheet),
          matching: find.byType(SingleChildScrollView));
      final rect = tester.getRect(view.first);
      expect(rect.left, 0);
      expect(rect.right, 390);
      final scroll = tester
          .state<ScrollableState>(find
              .descendant(of: view.first, matching: find.byType(Scrollable))
              .first)
          .position;
      expect(scroll.maxScrollExtent, greaterThan(0));
    });
  });

  group('More menu', () {
    testWidgets('Grid size apply mode: nothing changes until Apply',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      await _tap(tester, _label('More actions'));
      expect(find.byKey(MoreMenu.gridSizeKey), findsNothing,
          reason: 'a generated map keeps the generator grid');
      await _back(tester);

      s.startBlank(s.params.copyWith(gridWidth: 25, gridHeight: 25));
      s.edit(const AddRoom(GridRect(2, 2, 18, 4)));
      s.select(null);
      await tester.pumpAndSettle();
      await _tap(tester, _label('More actions'));
      await _tap(tester, find.byKey(MoreMenu.gridSizeKey));
      expect(find.byKey(GridSheet.minNoteKey), findsOneWidget);
      final min = s.minGrid;
      expect(min.width, 20);
      expect(
          find.textContaining('at least ${min.width} × ${min.height}',
              findRichText: true),
          findsOneWidget);
      // Cancel and Apply share the row 1 : 1.4, both 52 tall, and Cancel's
      // label shows.
      final cancel = find.byKey(GridSheet.cancelKey);
      final cancelRect = tester.getRect(cancel);
      final applyRect = tester.getRect(find.byKey(GridSheet.applyKey));
      expect(cancelRect.width / applyRect.width, closeTo(1 / 1.4, 0.02));
      expect(cancelRect.height, 52);
      expect(applyRect.height, 52);
      final label = tester
          .getRect(find.descendant(of: cancel, matching: find.text('Cancel')));
      expect(label.width, greaterThan(30));
      expect(cancelRect.contains(label.center), isTrue);
      expect(
          find.text('Squares, 10–60 · 25 × 25 = 125 × 125 ft'), findsOneWidget);
      final apply = find.byKey(GridSheet.applyKey);
      bool applyOn() =>
          tester.widget<DelvePrimaryButton>(apply).onPressed != null;
      expect(applyOn(), isFalse, reason: 'nothing typed yet');

      // Under the minimum: Apply stays off.
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('grid-width')),
              matching: find.byType(EditableText)),
          '${min.width - 1}');
      await tester.pump();
      expect(applyOn(), isFalse);
      expect(s.params.gridWidth, 25);

      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('grid-width')),
              matching: find.byType(EditableText)),
          '30');
      await tester.pump();
      expect(applyOn(), isTrue);
      expect(s.params.gridWidth, 25, reason: 'no change until Apply');
      expect(
          find.text('Squares, 10–60 · 30 × 25 = 150 × 125 ft'), findsOneWidget);

      // Cancel drops the draft.
      await _tap(tester, find.byKey(GridSheet.cancelKey));
      expect(find.byType(GridSheet), findsNothing);
      expect(s.params.gridWidth, 25);
      expect(s.dungeon.layout.width, 25);
      await _tap(tester, _label('More actions'));
      await _tap(tester, find.byKey(MoreMenu.gridSizeKey));
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('grid-width')),
              matching: find.byType(EditableText)),
          '30');
      await tester.pump();
      await _tap(tester, apply);
      expect(s.params.gridWidth, 30);
      expect(s.dungeon.layout.width, 30);
      expect(s.dungeon.totalRooms, 1);
      s.undo();
      await tester.pumpAndSettle();
      expect(s.params.gridWidth, 25);
    });

    testWidgets('Renumber rooms closes the gap a deleted room left',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      List<int> numbers() =>
          s.dungeon.layout.roomsByNumber.map((r) => r.number).toList();
      final n = numbers().length;
      expect(s.edit(const DeleteRoom(2)), isA<EditApplied>());
      s.select(null);
      await tester.pumpAndSettle();
      expect(numbers(), isNot(contains(2)));
      await _tap(tester, _label('More actions'));
      await _tap(tester, find.byKey(MoreMenu.renumberKey));
      expect(numbers(), [for (var i = 1; i < n; i++) i]);
    });

    testWidgets(
        'Add room adds a room without a drag; it and Renumber are DM view '
        'only, Renumber only with rooms', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      s.startBlank(s.params.copyWith(gridWidth: 25, gridHeight: 25));
      await tester.pumpAndSettle();
      await _tap(tester, _label('More actions'));
      expect(find.byKey(MoreMenu.renumberKey), findsNothing,
          reason: 'no rooms to number');
      await _tap(tester, find.byKey(MoreMenu.addRoomKey));
      expect(s.dungeon.totalRooms, 1);
      expect(s.selectedRoom, s.dungeon.layout.rooms.single.number);
      expect(s.canUndo, isTrue);

      s.select(null);
      s.setView(MapView.players);
      await tester.pumpAndSettle();
      await _tap(tester, _label('More actions'));
      expect(find.byKey(MoreMenu.addRoomKey), findsNothing);
      expect(find.byKey(MoreMenu.renumberKey), findsNothing);
    });

    testWidgets('All floors image only with several floors', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      await _tap(tester, _label('More actions'));
      expect(find.byKey(MoreMenu.allFloorsKey), findsNothing);
      await _back(tester);
      s.apply(s.params.copyWith(floors: 2));
      await tester.pumpAndSettle();
      await _tap(tester, _label('More actions'));
      expect(find.byKey(MoreMenu.allFloorsKey), findsOneWidget);
      expect(find.text('All floors'), findsOneWidget);
    });
  });

  group('New dungeon form', () {
    testWidgets('Floors beside CR; Rooms per floor with the total',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: DungeonSession(started: false));
      expect(find.text('Rooms'), findsWidgets);
      expect(find.byKey(const ValueKey('rooms-total')), findsNothing);
      final cr = tester.getRect(find.byKey(const ValueKey('stepper-cr')));
      final floors =
          tester.getRect(find.byKey(const ValueKey('stepper-floors')));
      expect(floors.top, cr.top);
      expect(floors.left, greaterThan(cr.right));
      await _tap(tester, _label('More floors'));
      expect(find.text('Rooms per floor'), findsOneWidget);
      final rooms = s.params.rooms;
      expect(find.text('${rooms * 2} rooms in all'), findsOneWidget);
      expect(find.textContaining('items per floor'), findsOneWidget);
    });

    testWidgets('Start with a blank map opens an empty custom map',
        (tester) async {
      final s = await pumpDelve(tester,
          size: const Size(390, 844), session: DungeonSession(started: false));
      await _tap(tester, _label('More floors'));
      await _tap(tester, find.byKey(NewDungeonScreen.startBlankKey));
      expect(find.byType(PhoneMapScreen), findsOneWidget);
      expect(s.started, isTrue);
      expect(s.custom, isTrue);
      expect(s.dungeon.totalRooms, 0);
      expect(s.dungeon.floors, hasLength(2));
    });

    testWidgets('Start with a blank map from the landing saves an entry',
        (tester) async {
      final landing = await pumpLanding(tester, const Size(390, 844));
      final before = landing.library.entries.length;
      await tester.tap(find.text('New dungeon'));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(NewDungeonScreen.startBlankKey));
      expect(find.byType(PhoneMapScreen), findsOneWidget);
      final s = landing.session(tester);
      expect(s.custom, isTrue);
      expect(s.dungeon.totalRooms, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(landing.library.entries.length, before + 1);
    });

    testWidgets('Settings of a custom map: "Generate new map", no blank start',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      // Settings of a generated map.
      await _tap(tester, find.byTooltip('Back to settings'));
      expect(find.text('Generate dungeon'), findsOneWidget);
      expect(find.byKey(NewDungeonScreen.startBlankKey), findsNothing);
      await _tap(tester, _label('Close'));
      expect(find.byType(PhoneMapScreen), findsOneWidget);

      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      s.edit(AddRoom(spot));
      s.select(null);
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Back to settings'));
      expect(find.text(NewDungeonScreen.newMapLabel), findsOneWidget);
      expect(find.byKey(NewDungeonScreen.startBlankKey), findsNothing);
    });
  });

  group('system back', () {
    testWidgets('clears a door, then leaves Draw room, then pops',
        (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final o = s.dungeon.layout.openings.values.first;
      s.setTool(DelveTool.drawRoom);
      s.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      await tester.pumpAndSettle();
      expect(s.selection, isNotNull);
      await _back(tester);
      expect(s.selection, isNull);
      expect(s.tool, DelveTool.drawRoom);
      expect(find.byType(PhoneMapScreen), findsOneWidget);
      await _back(tester);
      expect(s.tool, DelveTool.select);
      expect(find.byType(PhoneMapScreen), findsOneWidget);
      await _back(tester);
      expect(find.byType(PhoneMapScreen), findsNothing);
      expect(find.byType(NewDungeonScreen), findsOneWidget);
    });
  });

  group('layout', () {
    for (final scale in const [1.3, 2.0]) {
      testWidgets(
          'picking a tool at 360x640 at ${scale}x keeps the map, branch and '
          'zoom', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final s = await pumpDelve(tester, size: const Size(360, 640));
        final scroll = find.byKey(PhoneMapScreen.scrollKey);
        final scrolling = scroll.evaluate().isNotEmpty;
        if (scrolling) {
          // Scrolled down to the hint and the dock.
          final pos = tester
              .state<ScrollableState>(find.descendant(
                  of: scroll, matching: find.byType(Scrollable)))
              .position;
          pos.jumpTo(pos.maxScrollExtent);
          await tester.pumpAndSettle();
        }
        final rect = tester.getRect(find.byKey(PhoneMapScreen.mapKey));
        _zoomIn(tester);
        await tester.pump();
        final zoom = _zoom(tester);
        expect(zoom, 2);
        for (final tool in DelveTool.values.skip(1)) {
          await tester.tap(_label(tool.label));
          await tester.pumpAndSettle();
          expect(s.tool, tool);
          expect(tester.takeException(), isNull);
          expect(scroll.evaluate().isNotEmpty, scrolling, reason: tool.label);
          expect(tester.getRect(find.byKey(PhoneMapScreen.mapKey)), rect,
              reason: tool.label);
          expect(_zoom(tester), zoom, reason: tool.label);
        }
        // Done is on screen and works.
        await tester.tap(find.byKey(PhoneMapScreen.doneKey));
        await tester.pumpAndSettle();
        expect(s.tool, DelveTool.select);
      });
    }

    testWidgets(
        'the scrolling layout opened with Draw room on: Done can be '
        'scrolled to, and a stroke on the map never scrolls the page',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = DungeonSession(started: true)
        ..setTool(DelveTool.drawRoom);
      final s =
          await pumpDelve(tester, size: const Size(360, 640), session: session);
      final scroll = find.byKey(PhoneMapScreen.scrollKey);
      expect(scroll, findsOneWidget);
      final pos = tester
          .state<ScrollableState>(
              find.descendant(of: scroll, matching: find.byType(Scrollable)))
          .position;
      expect(pos.pixels, 0);
      expect(pos.maxScrollExtent, greaterThan(0));

      // A one-finger stroke that starts on the map draws; the page stays.
      final map = tester.getRect(find.byKey(PhoneMapScreen.mapKey));
      final view = tester.getRect(scroll);
      final start =
          Offset(map.center.dx, math.min(map.bottom, view.bottom) - 8);
      expect(view.contains(start), isTrue, reason: '$view $map');
      await _drag(tester, start, start - const Offset(0, 120));
      expect(pos.pixels, 0, reason: 'the stroke went to the map');
      expect(s.tool, DelveTool.drawRoom);

      // A swipe beside the map scrolls the page to the edit bar and dock.
      await tester.dragFrom(
          Offset(view.left + 30, view.bottom - 6), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(pos.pixels, pos.maxScrollExtent);
      await tester.tap(find.byKey(PhoneMapScreen.doneKey));
      await tester.pumpAndSettle();
      expect(s.tool, DelveTool.select);
    });

    testWidgets('360x640 at 2.0x: "Rooms per floor" is not cut off',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDelve(tester, size: const Size(360, 640), session: _floors(2));
      await _tap(tester, find.byTooltip('Back to settings'));
      final label = find.text('Rooms per floor');
      await tester.ensureVisible(label);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse);
      final total = find.byKey(const ValueKey('rooms-total'));
      expect(tester.renderObject<RenderParagraph>(total).didExceedMaxLines,
          isFalse);
    });

    testWidgets(
        'Draw room with a door selected: the selection bar never covers the '
        'dock', (tester) async {
      final s = await pumpDelve(tester, size: const Size(390, 844));
      final o = s.dungeon.layout.openings.values.first;
      s.setTool(DelveTool.drawRoom);
      s.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      for (var h = 600.0; h <= 900; h += 10) {
        tester.view.physicalSize = Size(390, h);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_editBar, findsOneWidget);
        expect(_bar, findsOneWidget);
        if (find.byKey(PhoneMapScreen.scrollKey).evaluate().isNotEmpty) {
          continue;
        }
        final dock = tester.getRect(find.bySemanticsLabel('Map tools'));
        expect(tester.getRect(_bar).overlaps(dock), isFalse, reason: '390x$h');
      }
    });

    for (final size in const [
      Size(390, 844),
      Size(360, 640),
      Size(844, 390),
      Size(640, 360),
    ]) {
      final name = sizeName(size);
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            'no overflow at $name ${scale}x: drawing tool, selection bar',
            (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final s = await pumpDelve(tester, size: size, session: _floors(2));
          s.setTool(DelveTool.placeStairs);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(_editBar, findsOneWidget);
          s.setTool(DelveTool.select);
          final o = s.dungeon.layout.openings.values.first;
          s.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(_bar, findsOneWidget);
          // The bar never covers the dock.
          final dock = tester.getRect(find.bySemanticsLabel('Map tools'));
          expect(tester.getRect(_bar).overlaps(dock), isFalse);
          s.select(const StairsSelection(0, StairsDirection.down));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('640x360: the dock wraps 4 + 3', (tester) async {
      await pumpDelve(tester, size: const Size(640, 360));
      final select = tester.getRect(_label('Select'));
      final door = tester.getRect(_label('Place door'));
      final trap = tester.getRect(_label('Place trap'));
      final erase = tester.getRect(_label('Erase'));
      expect(door.top, select.top);
      expect(trap.left, select.left);
      expect(trap.top, select.bottom + 2);
      expect(erase.top, trap.top);
    });
  });

  testWidgets('House rules check panel: Floors buttons are 44 x 44 on a phone',
      (tester) async {
    await pumpDelve(tester, size: const Size(390, 844));
    await openHouseRulesPage(tester);
    final stepper = find.byKey(const ValueKey('check-floors'));
    await tester.ensureVisible(stepper);
    await tester.pumpAndSettle();
    for (final label in ['Fewer floors', 'More floors']) {
      final button =
          find.descendant(of: stepper, matching: find.bySemanticsLabel(label));
      final size = tester.getSize(button);
      expect(size.width, greaterThanOrEqualTo(44), reason: label);
      expect(size.height, greaterThanOrEqualTo(44), reason: label);
    }
  });
}
