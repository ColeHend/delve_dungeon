import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';
import 'support/fonts.dart';

// DungeonMapEditor with a fake host that records what each gesture asks
// for. The layout is the edit tests' base floor (see map_hit_test_test.dart
// for its parts) at 24 px squares, so square (x, y) is at x * 24, y * 24.

const _cell = 24.0;

/// Records the editor's callbacks.
class _Host {
  final edits = <EditOp>[];
  final selections = <MapSelection?>[];
  final refusals = <String>[];
}

/// An [EditOp] as text, so tests can compare them.
String _op(EditOp op) => switch (op) {
      AddRoom(:final rect) => 'AddRoom(${_rect(rect)})',
      MoveRoom(:final number, :final dx, :final dy) =>
        'MoveRoom($number, $dx, $dy)',
      ResizeRoom(:final number, :final rect) =>
        'ResizeRoom($number, ${_rect(rect)})',
      DeleteRoom(:final number) => 'DeleteRoom($number)',
      PaintCorridor(:final path) => 'PaintCorridor(${_cells(path)})',
      EraseCells(:final cells) => 'EraseCells(${_cells(cells)})',
      SetOpening(:final edge, :final type) =>
        'SetOpening(${edge.key}, ${type?.name})',
      ToggleTrap(:final cell) => 'ToggleTrap(${cell.x},${cell.y})',
      SetStairs(:final cell, :final direction) =>
        'SetStairs(${cell.x},${cell.y}, ${direction.name})',
      RemoveStairs(:final direction) => 'RemoveStairs(${direction.name})',
      _ => '$op',
    };

String _rect(GridRect r) => '${r.x},${r.y} ${r.width}x${r.height}';
String _cells(List<GridPoint> cells) =>
    cells.map((c) => '${c.x},${c.y}').join(' ');

/// [baseFloor] with its openings replaced by [openings].
DungeonLayout _withOpenings(Map<String, DoorType> openings) {
  final b = baseFloor();
  return DungeonLayout.fromParts(
    width: b.width,
    height: b.height,
    rooms: b.rooms,
    corridors: b.corridorCells,
    openings: openings,
    traps: b.traps,
    stairs: b.stairs,
  );
}

/// [child] top-left in a bare app (keyboard shortcuts, focus, no theme).
Widget _app(Widget child) => WidgetsApp(
      color: const Color(0xFF000000),
      debugShowCheckedModeBanner: false,
      builder: (context, _) => FocusScope(
        autofocus: true,
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    );

Future<_Host> _pump(
  WidgetTester tester, {
  required DelveTool tool,
  DungeonLayout? layout,
  MapSelection? selection,
  MapView view = MapView.dm,
  StairsDirection stairs = StairsDirection.up,
  bool coords = false,
  int floorIndex = 0,
  int floorCount = 1,
}) async {
  tester.view.physicalSize = const Size(900, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final host = _Host();
  await tester.pumpWidget(_app(DungeonMapEditor(
    layout: layout ?? baseFloor(),
    tool: tool,
    selection: selection,
    view: view,
    cellSize: _cell,
    showCoordinates: coords,
    stairsDirection: stairs,
    floorIndex: floorIndex,
    floorCount: floorCount,
    onEdit: host.edits.add,
    onSelect: host.selections.add,
    onRefused: host.refusals.add,
  )));
  await tester.pump();
  return host;
}

/// The screen position [cx], [cy] squares into the map.
Offset _at(WidgetTester tester, double cx, double cy, {bool coords = false}) {
  final origin = tester.getTopLeft(find.byType(DungeonMapEditor));
  final gutter = coords
      ? const Offset(DungeonMap.gutterLeft, DungeonMap.gutterTop)
      : Offset.zero;
  return origin + gutter + Offset(cx * _cell, cy * _cell);
}

/// A press at [from] moved to [to] in one step, then released.
Future<void> _drag(WidgetTester tester, Offset from, Offset to,
    {PointerDeviceKind kind = PointerDeviceKind.mouse}) async {
  final g = await tester.startGesture(from, kind: kind);
  await g.moveTo(to);
  await tester.pump();
  await g.up();
  await tester.pump();
}

EditOverlayPainter _overlay(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<EditOverlayPainter>()
    .single;

void main() {
  setUpAll(loadBundledFonts);

  group('Draw room', () {
    testWidgets('a drag adds the rect from press to release, inclusive',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      final g = await tester.startGesture(_at(tester, 7.5, 8.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 10.5, 10.5));
      await tester.pump();
      // The ghost shows mid-drag with its size tag.
      final mid = _overlay(tester).state.value;
      expect(mid.ghost, const GridRect(7, 8, 4, 3));
      expect(mid.ghostValid, isTrue);
      expect(mid.ghostTag, '4 × 3');
      expect(host.edits, isEmpty);
      await g.up();
      await tester.pump();
      expect(host.edits.map(_op), ['AddRoom(7,8 4x3)']);
      expect(host.refusals, isEmpty);
      expect(_overlay(tester).state.value.ghost, isNull);
    });

    testWidgets('with coordinates on, squares are counted past the gutter',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom, coords: true);
      await _drag(tester, _at(tester, 7.5, 8.5, coords: true),
          _at(tester, 8.5, 9.5, coords: true));
      expect(host.edits.map(_op), ['AddRoom(7,8 2x2)']);
    });

    testWidgets('dragging backwards gives the same rect', (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      await _drag(tester, _at(tester, 10.5, 10.5), _at(tester, 7.5, 8.5));
      expect(host.edits.map(_op), ['AddRoom(7,8 4x3)']);
    });

    testWidgets('an overlapping rect is refused and commits nothing',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      final g = await tester.startGesture(_at(tester, 4.5, 4.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 8.5, 8.5));
      await tester.pump();
      final mid = _overlay(tester).state.value;
      expect(mid.ghostValid, isFalse);
      expect(mid.ghostTag, 'Overlaps room');
      await g.up();
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(host.refusals, [roomOverlapRefusal]);
    });

    testWidgets('a rect under 2 squares a side is too small', (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      final g = await tester.startGesture(_at(tester, 8.5, 8.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 8.5, 10.5));
      await tester.pump();
      expect(_overlay(tester).state.value.ghostTag, 'Too small');
      await g.up();
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(host.refusals, [roomTooSmallRefusal]);
    });

    testWidgets('a tap without movement does nothing', (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      await tester.tapAt(_at(tester, 8.5, 8.5));
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(host.refusals, isEmpty);
      expect(host.selections, isEmpty);
    });

    testWidgets('a click that wobbles inside its square is still a tap',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      final from = _at(tester, 8.2, 8.5);
      await _drag(tester, from, from + const Offset(5, 0));
      expect(host.edits, isEmpty);
      expect(host.refusals, isEmpty);
    });

    testWidgets('a cancelled pointer commits nothing', (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      final g = await tester.startGesture(_at(tester, 7.5, 8.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 10.5, 10.5));
      await tester.pump();
      await g.cancel();
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(_overlay(tester).state.value, EditOverlayState.empty);
    });
  });

  group('Draw corridor', () {
    testWidgets('a drag paints a path filled in square by square',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawCorridor);
      final g = await tester.startGesture(_at(tester, 8.5, 8.5),
          kind: PointerDeviceKind.mouse);
      // One jump: across first, then down.
      await g.moveTo(_at(tester, 10.5, 10.5));
      await tester.pump();
      expect(_overlay(tester).state.value.path, hasLength(5));
      await g.moveTo(_at(tester, 10.5, 11.5));
      await tester.pump();
      await g.up();
      await tester.pump();
      expect(host.edits.map(_op),
          ['PaintCorridor(8,8 9,8 10,8 10,9 10,10 10,11)']);
    });

    testWidgets('a tap paints one square', (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawCorridor);
      await tester.tapAt(_at(tester, 9.5, 9.5));
      expect(host.edits.map(_op), ['PaintCorridor(9,9)']);
    });
  });

  group('Place door', () {
    for (final (from, to) in [
      (null, DoorType.door),
      (DoorType.arch, DoorType.door),
      (DoorType.door, DoorType.locked),
      (DoorType.locked, DoorType.secret),
      (DoorType.secret, DoorType.arch),
    ]) {
      testWidgets('a tap turns ${from?.name ?? 'a bare wall'} into ${to.name}',
          (tester) async {
        final layout = _withOpenings({
          '12,3,v': DoorType.door,
          if (from != null) '6,3,v': from,
        });
        final host =
            await _pump(tester, tool: DelveTool.placeDoor, layout: layout);
        // Inside the corridor square, nearer the wall than any other side.
        await tester.tapAt(_at(tester, 6.2, 3.5));
        expect(host.edits.map(_op), ['SetOpening(6,3,v, ${to.name})']);
      });
    }

    testWidgets('the same wall from the room side', (tester) async {
      final host = await _pump(tester, tool: DelveTool.placeDoor);
      await tester.tapAt(_at(tester, 11.6, 3.5));
      expect(host.edits.map(_op), ['SetOpening(12,3,v, locked)']);
    });

    testWidgets('the hover bar says what a click does', (tester) async {
      await _pump(tester, tool: DelveTool.placeDoor);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at(tester, 6.2, 3.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(_overlay(tester).state.value.tag, 'Click: make door');
      await mouse.moveTo(_at(tester, 3.5, 6.1));
      await tester.pump();
      expect(_overlay(tester).state.value.tag, 'Click: make door');
      await mouse.moveTo(_at(tester, 11.8, 3.5));
      await tester.pump();
      expect(_overlay(tester).state.value.tag, 'Click: make locked door');
      await mouse.moveTo(_at(tester, 10.5, 10.5));
      await tester.pump();
      expect(_overlay(tester).state.value.tag, isNull);
    });

    testWidgets('a bare wall offers to add a door', (tester) async {
      await _pump(tester,
          tool: DelveTool.placeDoor, layout: _withOpenings(const {}));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at(tester, 6.2, 3.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(
          _overlay(tester).state.value.hoverEdge, const GridEdge(6, 3, true));
      expect(_overlay(tester).state.value.tag, 'Click: add door');
    });

    testWidgets('a wall that cannot hold a door is refused', (tester) async {
      final host = await _pump(tester, tool: DelveTool.placeDoor);
      await tester.tapAt(_at(tester, 10.5, 10.2));
      // Room 1's east wall against rock.
      await tester.tapAt(_at(tester, 5.9, 2.5));
      expect(host.edits, isEmpty);
      expect(host.refusals, [doorEdgeRefusal, doorEdgeRefusal]);
    });
  });

  group('Place trap', () {
    testWidgets('a tap toggles a trap on floor and refuses rock',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.placeTrap);
      await tester.tapAt(_at(tester, 9.5, 3.5));
      await tester.tapAt(_at(tester, 8.5, 3.5));
      await tester.tapAt(_at(tester, 13.5, 4.5));
      await tester.tapAt(_at(tester, 10.5, 10.5));
      expect(host.edits.map(_op),
          ['ToggleTrap(9,3)', 'ToggleTrap(8,3)', 'ToggleTrap(13,4)']);
      expect(host.refusals, [trapCellRefusal]);
    });
  });

  group('Place stairs', () {
    testWidgets('a tap sets the chosen stairs and refuses rock',
        (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.placeStairs, stairs: StairsDirection.down);
      await tester.tapAt(_at(tester, 13.5, 4.5));
      await tester.tapAt(_at(tester, 10.5, 10.5));
      expect(host.edits.map(_op), ['SetStairs(13,4, down)']);
      expect(host.refusals, [stairsCellRefusal]);
    });
  });

  group('Erase', () {
    testWidgets(
        'a tap removes trap, then stairs, then opening, corridor and room',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.erase);
      for (final (x, y) in [
        (3.5, 12.5), // trap in room 3
        (3.5, 5.5), // stairs in room 1
        (12.1, 3.5), // door on room 2's west wall
        (7.5, 3.5), // corridor
        (13.5, 3.5), // room 2
      ]) {
        await tester.tapAt(_at(tester, x, y));
      }
      expect(host.edits.map(_op), [
        'ToggleTrap(3,12)',
        'RemoveStairs(up)',
        'SetOpening(12,3,v, null)',
        'EraseCells(7,3)',
        'DeleteRoom(2)',
      ]);
      await tester.tapAt(_at(tester, 10.5, 10.5));
      expect(host.refusals, [nothingToEraseRefusal]);
    });

    testWidgets('hover outlines what a tap would remove', (tester) async {
      await _pump(tester, tool: DelveTool.erase);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at(tester, 13.5, 3.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(
          _overlay(tester).state.value.eraseRect, const GridRect(12, 2, 4, 4));
      expect(_overlay(tester).state.value.tag, 'Erase room 2');
      await mouse.moveTo(_at(tester, 12.1, 3.5));
      await tester.pump();
      expect(
          _overlay(tester).state.value.eraseEdge, const GridEdge(12, 3, true));
      expect(_overlay(tester).state.value.tag, 'Erase door');
      await mouse.moveTo(_at(tester, 8.5, 3.5));
      await tester.pump();
      expect(
          _overlay(tester).state.value.eraseRect, const GridRect(8, 3, 1, 1));
      expect(_overlay(tester).state.value.tag, 'Erase trap');
    });

    testWidgets('a rolled tap still erases what is under it', (tester) async {
      final host = await _pump(tester, tool: DelveTool.erase);
      // Each press wobbles 5 px without leaving its square.
      for (final (x, y) in [(13.2, 3.5), (12.1, 3.5), (3.2, 5.5)]) {
        final from = _at(tester, x, y);
        await _drag(tester, from, from + const Offset(5, 0));
      }
      expect(host.edits.map(_op), [
        'DeleteRoom(2)',
        'SetOpening(12,3,v, null)',
        'RemoveStairs(up)',
      ]);
      expect(host.refusals, isEmpty);
    });

    testWidgets('a drag across a room erases its trap only', (tester) async {
      final host = await _pump(tester, tool: DelveTool.erase);
      await _drag(tester, _at(tester, 2.5, 12.5), _at(tester, 4.5, 12.5));
      expect(host.edits.map(_op), ['EraseCells(3,12)']);
    });

    testWidgets('the Players view leaves undrawn traps and secret doors be',
        (tester) async {
      final layout = _withOpenings({
        '6,3,v': DoorType.arch,
        '12,3,v': DoorType.secret,
      });
      final host = await _pump(tester,
          tool: DelveTool.erase, layout: layout, view: MapView.players);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at(tester, 3.5, 12.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      // The hidden trap at (3,12): the hover shows room 3, not the trap.
      expect(
          _overlay(tester).state.value.eraseRect, const GridRect(2, 10, 4, 4));
      await tester.tapAt(_at(tester, 3.5, 12.5));
      await tester.tapAt(_at(tester, 12.1, 3.5));
      // A drag over corridor and room 3 skips the hidden traps.
      await _drag(tester, _at(tester, 3.5, 9.5), _at(tester, 3.5, 12.5));
      expect(host.edits.map(_op),
          ['DeleteRoom(3)', 'DeleteRoom(2)', 'EraseCells(3,9)']);

      // Place door sees a bare wall where the secret door hides.
      final doors = await _pump(tester,
          tool: DelveTool.placeDoor, layout: layout, view: MapView.players);
      await tester.tapAt(_at(tester, 12.1, 3.5));
      expect(doors.edits.map(_op), ['SetOpening(12,3,v, door)']);
    });

    testWidgets('a drag erases corridor squares and traps, never rooms',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.erase);
      // Along the corridor (trap at 8,3) into room 2.
      await _drag(tester, _at(tester, 7.5, 3.5), _at(tester, 13.5, 3.5));
      expect(host.edits.map(_op), ['EraseCells(7,3 8,3 9,3 10,3 11,3)']);
      // Rock and room only: nothing to erase.
      await _drag(tester, _at(tester, 13.5, 9.5), _at(tester, 13.5, 3.5));
      expect(host.edits, hasLength(1));
      expect(host.refusals, [nothingToEraseRefusal]);
    });
  });

  group('Select', () {
    testWidgets('a tap selects what is under it', (tester) async {
      final host = await _pump(tester, tool: DelveTool.select);
      await tester.tapAt(_at(tester, 13.5, 3.5));
      await tester.tapAt(_at(tester, 12.1, 3.5));
      await tester.tapAt(_at(tester, 8.5, 3.5));
      await tester.tapAt(_at(tester, 3.5, 5.5));
      await tester.tapAt(_at(tester, 10.5, 10.5));
      expect(host.selections, const [
        RoomSelection(2),
        OpeningSelection(0, GridEdge(12, 3, true)),
        TrapSelection(0, GridPoint(8, 3)),
        StairsSelection(0, StairsDirection.up),
        null,
      ]);
      expect(host.edits, isEmpty);
    });

    testWidgets('selections carry the floor shown', (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, floorIndex: 2, floorCount: 3);
      await tester.tapAt(_at(tester, 8.5, 3.5));
      expect(host.selections, const [TrapSelection(2, GridPoint(8, 3))]);
    });

    testWidgets('dragging the selected room moves it', (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(3));
      final g = await tester.startGesture(_at(tester, 4.5, 11.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 7.5, 13.5));
      await tester.pump();
      expect(_overlay(tester).state.value.ghost, const GridRect(5, 12, 4, 4));
      await g.up();
      await tester.pump();
      expect(host.edits.map(_op), ['MoveRoom(3, 3, 2)']);
      expect(host.selections, isEmpty);
    });

    testWidgets('a refused move shows red and commits nothing', (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(3));
      final g = await tester.startGesture(_at(tester, 4.5, 11.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(_at(tester, 4.5, 3.5));
      await tester.pump();
      final mid = _overlay(tester).state.value;
      expect(mid.ghostValid, isFalse);
      expect(mid.ghostTag, 'Overlaps room');
      await g.up();
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(host.refusals, [roomOverlapRefusal]);
    });

    testWidgets('dragging an unselected room does not move it', (tester) async {
      final host = await _pump(tester, tool: DelveTool.select);
      await _drag(tester, _at(tester, 4.5, 11.5), _at(tester, 7.5, 13.5));
      expect(host.edits, isEmpty);
    });

    testWidgets('dragging a handle resizes the room', (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final origin = tester.getTopLeft(find.byType(DungeonMapEditor));
      // Room 2's bottom-right handle: 4 px past its corner.
      final handle = origin + const Offset(16 * _cell + 4, 6 * _cell + 4);
      await _drag(tester, handle, handle + const Offset(2 * _cell, _cell));
      expect(host.edits.map(_op), ['ResizeRoom(2, 12,2 6x5)']);
      // A click on a handle without moving just selects the room.
      await tester.tapAt(handle);
      expect(host.selections, const [RoomSelection(2)]);
      expect(host.edits, hasLength(1));
    });

    testWidgets('a small wobble neither moves nor resizes', (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final origin = tester.getTopLeft(find.byType(DungeonMapEditor));
      // Room 2's left handle sits 4 px left of its west wall (x 12): 5 px
      // inward crosses the grid line but not half a square.
      final left = origin + const Offset(12 * _cell - 4, 4 * _cell);
      await _drag(tester, left, left + const Offset(5, 0));
      // Its body, 2 px left of a grid line, nudged 5 px right.
      final body = origin + const Offset(14 * _cell - 2, 3.5 * _cell);
      await _drag(tester, body, body + const Offset(5, 0));
      expect(host.edits, isEmpty);
      expect(host.refusals, isEmpty);
    });

    testWidgets('a dragged edge snaps to the nearest grid line',
        (tester) async {
      final host = await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final origin = tester.getTopLeft(find.byType(DungeonMapEditor));
      final right = origin + const Offset(16 * _cell + 4, 4 * _cell);
      await _drag(tester, right, right + const Offset(14, 0));
      final body = origin + const Offset(13.5 * _cell, 3.5 * _cell);
      await _drag(tester, body, body + const Offset(-11, 13));
      expect(host.edits.map(_op),
          ['ResizeRoom(2, 12,2 5x4)', 'MoveRoom(2, 0, 1)']);
    });

    testWidgets('the selected room shows eight handles', (tester) async {
      await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      expect(_overlay(tester).showHandles, isTrue);
      expect(_overlay(tester).selection, const RoomSelection(2));
    });
  });

  group('cursors', () {
    MouseCursor cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1)!;

    testWidgets('Select: move, resize and click', (tester) async {
      await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: _at(tester, 10.5, 10.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(cursor(), SystemMouseCursors.basic);
      await mouse.moveTo(_at(tester, 13.5, 3.5));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.move);
      final origin = tester.getTopLeft(find.byType(DungeonMapEditor));
      await mouse.moveTo(origin + const Offset(16 * _cell + 4, 6 * _cell + 4));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.resizeUpLeftDownRight);
      await mouse.moveTo(origin + const Offset(14 * _cell, 6 * _cell + 4));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.resizeUpDown);
      await mouse.moveTo(_at(tester, 4.5, 11.5));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.click);
    });

    testWidgets('drawing tools: precise, forbidden on an invalid ghost',
        (tester) async {
      await _pump(tester, tool: DelveTool.drawRoom);
      final mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: _at(tester, 8.5, 8.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(cursor(), SystemMouseCursors.precise);
      expect(_overlay(tester).state.value.hoverCell, const GridPoint(8, 8));
      await mouse.down(_at(tester, 8.5, 8.5));
      await mouse.moveTo(_at(tester, 4.5, 4.5));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.forbidden);
      await mouse.up();
      await tester.pump();
      expect(cursor(), SystemMouseCursors.precise);
    });

    testWidgets('a move ghost going red and back turns the cursor back',
        (tester) async {
      await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(3));
      final mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: _at(tester, 4.5, 11.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(cursor(), SystemMouseCursors.move);
      await mouse.down(_at(tester, 4.5, 11.5));
      await mouse.moveTo(_at(tester, 4.5, 3.5));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.forbidden);
      await mouse.moveTo(_at(tester, 8.5, 15.5));
      await tester.pump();
      expect(_overlay(tester).state.value.ghostValid, isTrue);
      expect(cursor(), SystemMouseCursors.move);
      await mouse.up();
    });

    testWidgets('cursor and hover follow a tool or selection change at rest',
        (tester) async {
      await _pump(tester, tool: DelveTool.select);
      final mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: _at(tester, 13.5, 3.5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(cursor(), SystemMouseCursors.click);
      await _pump(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      expect(cursor(), SystemMouseCursors.move);
      await _pump(tester, tool: DelveTool.drawRoom);
      expect(cursor(), SystemMouseCursors.precise);
      expect(_overlay(tester).state.value.hoverCell, const GridPoint(13, 3));
      await _pump(tester, tool: DelveTool.erase);
      expect(_overlay(tester).state.value.tag, 'Erase room 2');
    });
  });

  testWidgets('hovering repaints the overlay without rebuilding the map',
      (tester) async {
    await _pump(tester, tool: DelveTool.placeDoor);
    final map = tester.widget<DungeonMap>(find.byType(DungeonMap));
    final painter = _overlay(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: _at(tester, 10.5, 10.5));
    addTearDown(mouse.removePointer);
    await tester.pump();
    final seen = <GridEdge?>{};
    for (final (x, y) in [(6.1, 3.5), (11.9, 3.5), (3.5, 6.1), (8.5, 8.5)]) {
      await mouse.moveTo(_at(tester, x, y));
      await tester.pump();
      seen.add(_overlay(tester).state.value.hoverEdge);
      expect(identical(tester.widget<DungeonMap>(find.byType(DungeonMap)), map),
          isTrue);
      expect(identical(_overlay(tester), painter), isTrue);
    }
    expect(seen, {
      const GridEdge(6, 3, true),
      const GridEdge(12, 3, true),
      const GridEdge(3, 6, false),
      null,
    });
  });

  group('semantics', () {
    testWidgets('the map label names the floor only with several floors',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, tool: DelveTool.select);
      expect(find.bySemanticsLabel('Dungeon map, 3 rooms on a 20 by 20 grid'),
          findsOneWidget);
      await _pump(tester, tool: DelveTool.erase, floorIndex: 1, floorCount: 3);
      expect(
          find.bySemanticsLabel(
              'Dungeon map, floor 2 of 3, 3 rooms on a 20 by 20 grid'),
          findsOneWidget);
      semantics.dispose();
    });

    testWidgets('room nodes stay and activating one selects, even in Erase',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await _pump(tester, tool: DelveTool.erase);
      for (final n in [1, 2, 3]) {
        expect(find.bySemanticsLabel(RegExp('^Room $n, ')), findsOneWidget);
      }
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 2, ')));
      await tester.pump();
      expect(host.selections, const [RoomSelection(2)]);
      expect(host.edits, isEmpty);
      semantics.dispose();
    });

    testWidgets('Enter on a focused room selects it, even in Draw room',
        (tester) async {
      final host = await _pump(tester, tool: DelveTool.drawRoom);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(host.selections, const [RoomSelection(1)]);
      expect(host.edits, isEmpty);
    });
  });

  group('DungeonMap.tapSelects', () {
    testWidgets('off: pointer taps do nothing, activation still selects',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final tapped = <int>[];
      final layout = baseFloor();
      await tester.pumpWidget(_app(DungeonMap(
        layout: layout,
        cellSize: _cell,
        tapSelects: false,
        onRoomTap: (r) => tapped.add(r.number),
      )));
      await tester.tapAt(const Offset(13.5 * _cell, 3.5 * _cell));
      expect(tapped, isEmpty);
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 2, ')));
      expect(tapped, [2]);
      semantics.dispose();
    });

    testWidgets('room focus targets are keyed by number', (tester) async {
      await tester.pumpWidget(_app(DungeonMap(
        layout: baseFloor(),
        cellSize: _cell,
        onRoomTap: (_) {},
      )));
      for (final n in [1, 2, 3]) {
        expect(find.byKey(ValueKey<int>(n)), findsOneWidget);
      }
    });

    testWidgets('focus stays on a room when an edit removes or reorders rooms',
        (tester) async {
      final b = baseFloor();
      DungeonLayout withRooms(List<int> numbers) => DungeonLayout.fromParts(
            width: b.width,
            height: b.height,
            rooms: [
              for (final n in numbers)
                room(n, b.roomByNumber(n).x, b.roomByNumber(n).y, 4, 4),
            ],
          );
      Future<void> show(DungeonLayout l) => tester.pumpWidget(_app(DungeonMap(
            layout: l,
            cellSize: _cell,
            onRoomTap: (_) {},
          )));
      int? focusedRoom() {
        final ctx = FocusManager.instance.primaryFocus?.context;
        final key = ctx?.findAncestorWidgetOfExactType<Positioned>()?.key;
        return key is ValueKey<int> ? key.value : null;
      }

      await show(withRooms([1, 2, 3]));
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      final node = FocusManager.instance.primaryFocus;
      expect(focusedRoom(), 3);
      await show(withRooms([1, 3]));
      expect(FocusManager.instance.primaryFocus, same(node));
      expect(focusedRoom(), 3);
      await show(withRooms([3, 1]));
      expect(FocusManager.instance.primaryFocus, same(node));
      expect(focusedRoom(), 3);
    });
  });

  group('touch', () {
    /// A 25 × 25 floor at the phone's 14 px squares with a 3 × 3 room 1
    /// at (10,10) and room 2 at (2,2).
    final phoneLayout = DungeonLayout.fromParts(
      width: 25,
      height: 25,
      rooms: [
        room(1, 10, 10, 3, 3, RoomKind.entrance),
        room(2, 2, 2, 4, 4),
      ],
    );
    const phoneCell = 350 / 25;

    Future<(_Host, TransformationController)> pumpPhone(
      WidgetTester tester, {
      required DelveTool tool,
      MapSelection? selection,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final host = _Host();
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final drawing = tool != DelveTool.select;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: PhoneMapViewport(
            side: 350,
            controller: controller,
            panEnabled: !drawing,
            scaleEnabled: !drawing,
            child: DungeonMapEditor(
              layout: phoneLayout,
              tool: tool,
              selection: selection,
              cellSize: phoneCell,
              touch: true,
              viewerController: controller,
              onEdit: host.edits.add,
              onSelect: host.selections.add,
              onRefused: host.refusals.add,
            ),
          ),
        ),
      ));
      await tester.pump();
      return (host, controller);
    }

    Offset at(WidgetTester tester, double cx, double cy) =>
        tester.getTopLeft(find.byType(DungeonMapEditor)) +
        Offset(cx * phoneCell, cy * phoneCell);

    for (final selected in [false, true]) {
      testWidgets(
          'at 1x a tap in the middle of a 3 × 3 room selects it '
          '(${selected ? 'already selected' : 'nothing selected'})',
          (tester) async {
        final (host, _) = await pumpPhone(tester,
            tool: DelveTool.select,
            selection: selected ? const RoomSelection(1) : null);
        // A finger that drifts a little: a handle under it would start a
        // resize (and show its ghost) at once.
        final g = await tester.startGesture(at(tester, 11.5, 11.5));
        await g.moveBy(const Offset(3, 2));
        await tester.pump();
        expect(_overlay(tester).state.value.ghost, isNull);
        await g.up();
        await tester.pump();
        expect(host.selections, const [RoomSelection(1)]);
        expect(host.edits, isEmpty);
      });
    }

    testWidgets('Select: a one-finger drag on the room pans, not moves',
        (tester) async {
      final (host, controller) = await pumpPhone(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      controller.value = Matrix4.diagonal3Values(2, 2, 1);
      await tester.pump();
      final box = tester.renderObject<RenderBox>(find.byType(DungeonMapEditor));
      // Room 2's middle, on screen at 2x.
      await tester.dragFrom(
          box.localToGlobal(const Offset(4 * phoneCell, 4 * phoneCell)),
          const Offset(-60, -40));
      await tester.pump();
      expect(host.edits, isEmpty);
      final t = controller.value.getTranslation();
      expect(t.x, lessThan(-20));
      expect(t.y, lessThan(-10));
    });

    testWidgets('Select: long press then drag moves the selected room',
        (tester) async {
      final (host, _) = await pumpPhone(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final g = await tester.startGesture(at(tester, 3.5, 3.5));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await g.moveTo(at(tester, 6.5, 5.5));
      await tester.pump();
      await g.up();
      await tester.pump();
      expect(host.edits.map(_op), ['MoveRoom(2, 3, 2)']);
    });

    testWidgets('Select: a handle drags at once', (tester) async {
      final (host, _) = await pumpPhone(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      // Room 2's right handle, middle of its east side.
      final handle = tester.getTopLeft(find.byType(DungeonMapEditor)) +
          const Offset(6 * phoneCell + 4, 4 * phoneCell);
      final g = await tester.startGesture(handle);
      for (var i = 1; i <= 4; i++) {
        await g.moveTo(handle + Offset(i * 0.75 * phoneCell, 0));
        await tester.pump();
      }
      await g.up();
      await tester.pump();
      expect(host.refusals, isEmpty);
      expect(host.selections, isEmpty);
      expect(host.edits.map(_op), ['ResizeRoom(2, 2,2 7x4)']);
    });

    testWidgets('Select: a handle resizes one or two squares', (tester) async {
      final (host, _) = await pumpPhone(tester,
          tool: DelveTool.select, selection: const RoomSelection(2));
      final handle = tester.getTopLeft(find.byType(DungeonMapEditor)) +
          const Offset(6 * phoneCell + 4, 4 * phoneCell);
      final g = await tester.startGesture(handle);
      await g.moveBy(const Offset(3, 0));
      await tester.pump();
      // The ghost follows from the first few pixels.
      expect(_overlay(tester).state.value.ghost, const GridRect(2, 2, 4, 4));
      for (var i = 0; i < 5; i++) {
        await g.moveBy(const Offset(5, 0));
        await tester.pump();
      }
      expect(_overlay(tester).state.value.ghost, const GridRect(2, 2, 6, 4));
      await g.up();
      await tester.pump();
      // And one square, 10 px.
      await _drag(tester, handle, handle + const Offset(-10, 0),
          kind: PointerDeviceKind.touch);
      expect(host.edits.map(_op),
          ['ResizeRoom(2, 2,2 6x4)', 'ResizeRoom(2, 2,2 3x4)']);
      expect(host.refusals, isEmpty);
    });

    testWidgets('a drawing stroke is not taken by a scroll view around it',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final host = _Host();
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          controller: scroll,
          child: Column(children: [
            PhoneMapViewport(
              side: 350,
              controller: controller,
              panEnabled: false,
              scaleEnabled: false,
              child: DungeonMapEditor(
                layout: phoneLayout,
                tool: DelveTool.drawCorridor,
                cellSize: phoneCell,
                touch: true,
                viewerController: controller,
                onEdit: host.edits.add,
                onSelect: host.selections.add,
              ),
            ),
            const SizedBox(height: 1500),
          ]),
        ),
      ));
      // Up the screen, the way that would scroll the column.
      final g = await tester.startGesture(at(tester, 18.5, 8.5));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, -5));
        await tester.pump();
      }
      await g.up();
      await tester.pump();
      expect(scroll.offset, 0);
      expect(host.edits.map(_op), ['PaintCorridor(18,8 18,7 18,6)']);
    });

    testWidgets('the drag slop shrinks as the viewer zooms in', (tester) async {
      final (host, controller) =
          await pumpPhone(tester, tool: DelveTool.drawCorridor);
      controller.value = Matrix4.diagonal3Values(3, 3, 1);
      await tester.pump();
      final box = tester.renderObject<RenderBox>(find.byType(DungeonMapEditor));
      // 3 map px left of square (5,7), dragged 20 screen px (6.7 map px).
      final from =
          box.localToGlobal(const Offset(5 * phoneCell - 3, 7.5 * phoneCell));
      await _drag(tester, from, from + const Offset(20, 0),
          kind: PointerDeviceKind.touch);
      expect(host.edits.map(_op), ['PaintCorridor(4,7 5,7)']);
    });

    testWidgets(
        'one finger draws; a second finger cancels the stroke and zooms; '
        'after lifting, one finger draws again', (tester) async {
      final (host, controller) =
          await pumpPhone(tester, tool: DelveTool.drawRoom);

      // One finger draws.
      final first = await tester.startGesture(at(tester, 14.5, 14.5));
      await first.moveTo(at(tester, 17.5, 16.5));
      await tester.pump();
      await first.up();
      await tester.pump();
      expect(host.edits.map(_op), ['AddRoom(14,14 4x3)']);
      host.edits.clear();

      // A second finger mid-stroke cancels it.
      final a = await tester.startGesture(at(tester, 14.5, 14.5), pointer: 7);
      await a.moveTo(at(tester, 17.5, 16.5));
      await tester.pump();
      expect(_overlay(tester).state.value.ghost, isNotNull);
      final b = await tester.startGesture(at(tester, 20.5, 20.5), pointer: 8);
      await tester.pump();
      expect(_overlay(tester).state.value, EditOverlayState.empty);
      // Spread the fingers: zoom in.
      for (var i = 1; i <= 5; i++) {
        await a.moveTo(at(tester, 17.5 - i, 16.5 - i));
        await b.moveTo(at(tester, 20.5 + i * 0.6, 20.5 + i * 0.6));
        await tester.pump();
      }
      // Lifting one finger does not resume drawing.
      await b.up();
      await tester.pump();
      await a.moveTo(at(tester, 5.5, 5.5));
      await tester.pump();
      await a.up();
      await tester.pump();
      expect(host.edits, isEmpty);
      expect(host.refusals, isEmpty);
      final zoomed = controller.value.getMaxScaleOnAxis();
      expect(zoomed, greaterThan(1.2));
      expect(zoomed, lessThanOrEqualTo(3));

      // A fresh one-finger stroke draws again, in scene squares.
      controller.value = Matrix4.identity();
      await tester.pump();
      await _drag(tester, at(tester, 14.5, 14.5), at(tester, 16.5, 15.5),
          kind: PointerDeviceKind.touch);
      expect(host.edits.map(_op), ['AddRoom(14,14 3x2)']);
    });

    testWidgets('two fingers pan the zoomed map within its bounds',
        (tester) async {
      final (_, controller) =
          await pumpPhone(tester, tool: DelveTool.drawCorridor);
      controller.value = Matrix4.diagonal3Values(2, 2, 1);
      await tester.pump();
      final a = await tester.startGesture(at(tester, 5, 5), pointer: 3);
      final b = await tester.startGesture(at(tester, 7, 5), pointer: 4);
      for (var i = 1; i <= 6; i++) {
        await a.moveBy(const Offset(-15, 0));
        await b.moveBy(const Offset(-15, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump();
      final t = controller.value.getTranslation();
      expect(t.x, lessThan(-30));
      expect(t.x, greaterThanOrEqualTo(-350));
      expect(t.y, 0);
      expect(controller.value.getMaxScaleOnAxis(), closeTo(2, 0.01));
    });

    for (final zoom in [1.0, 3.0]) {
      testWidgets('hit tolerances shrink as the viewer zooms in (${zoom}x)',
          (tester) async {
        final (host, controller) = await pumpPhone(tester,
            tool: DelveTool.select, selection: const RoomSelection(2));
        controller.value = Matrix4.diagonal3Values(zoom, zoom, 1);
        await tester.pump();
        // 9 map px right of room 2's right handle, on rock: inside the 14 px
        // slop at 1x, outside 22 / 3 px at 3x.
        final box =
            tester.renderObject<RenderBox>(find.byType(DungeonMapEditor));
        await tester.tapAt(box
            .localToGlobal(const Offset(6 * phoneCell + 4 + 9, 4 * phoneCell)));
        await tester.pump();
        expect(host.selections, [zoom == 1 ? const RoomSelection(2) : null]);
      });
    }
  });
}
