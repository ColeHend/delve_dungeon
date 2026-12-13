import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// Hit-testing for the map editor (map_hit_test.dart), in map pixels at
// 24 px squares on the edit tests' base floor:
// - room 1 entrance (2,2) 4×4 with the stairs at (3,5);
// - room 2 ending room (12,2) 4×4, a door on 12,3,v;
// - room 3 (2,10) 4×4 with a trap at (3,12);
// - a corridor along row 3 (x 6..11, trap at (8,3)), arch on 6,3,v;
// - a corridor down column 3 (y 6..9), arches on 3,6,h and 3,10,h.

const _cell = 24.0;

/// The map position [cx], [cy] squares from the top-left corner.
Offset _at(double cx, double cy, [double cell = _cell]) =>
    Offset(cx * cell, cy * cell);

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

void main() {
  final l = baseFloor();

  group('cellAt', () {
    test('finds the square under the pointer', () {
      expect(cellAt(_at(2.5, 2.5), _cell, l), const GridPoint(2, 2));
      expect(cellAt(_at(0, 0), _cell, l), const GridPoint(0, 0));
      expect(cellAt(_at(19.99, 19.99), _cell, l), const GridPoint(19, 19));
    });

    test('is null off the grid', () {
      expect(cellAt(_at(-0.01, 3), _cell, l), isNull);
      expect(cellAt(_at(3, 20), _cell, l), isNull);
      expect(cellAt(_at(20.5, 3), _cell, l), isNull);
    });

    test('clampedCellAt keeps drags on the grid', () {
      expect(clampedCellAt(_at(-3, 25), _cell, l), const GridPoint(0, 19));
    });
  });

  group('nearest edge', () {
    test('picks each of the four sides by the diagonals', () {
      // Square (6,3): the corridor just east of room 1.
      expect(
          nearestEdgeAt(_at(6.1, 3.5), _cell, l), const GridEdge(6, 3, true));
      expect(
          nearestEdgeAt(_at(6.9, 3.5), _cell, l), const GridEdge(7, 3, true));
      expect(
          nearestEdgeAt(_at(6.5, 3.1), _cell, l), const GridEdge(6, 3, false));
      expect(
          nearestEdgeAt(_at(6.5, 3.9), _cell, l), const GridEdge(6, 4, false));
    });

    test('corners go to the nearer side', () {
      expect(
          nearestEdgeAt(_at(6.05, 3.2), _cell, l), const GridEdge(6, 3, true));
      expect(
          nearestEdgeAt(_at(6.2, 3.05), _cell, l), const GridEdge(6, 3, false));
      expect(
          nearestEdgeAt(_at(6.95, 3.8), _cell, l), const GridEdge(7, 3, true));
      expect(
          nearestEdgeAt(_at(6.8, 3.95), _cell, l), const GridEdge(6, 4, false));
    });

    test('the same wall from either side', () {
      expect(edgeAt(_at(6.1, 3.5), _cell, l), const GridEdge(6, 3, true));
      expect(edgeAt(_at(5.9, 3.5), _cell, l), const GridEdge(6, 3, true));
    });

    test('edgeAt only returns walls that can hold an opening', () {
      // Corridor below rock, and room 1 beside rock: no door goes there.
      expect(edgeAt(_at(6.5, 3.1), _cell, l), isNull);
      expect(edgeAt(_at(5.9, 2.5), _cell, l), isNull);
      // Rock against rock.
      expect(edgeAt(_at(10.5, 10.1), _cell, l), isNull);
      // A room-corridor wall without an opening yet.
      final bare = _withOpenings(const {'12,3,v': DoorType.door});
      expect(edgeAt(_at(6.1, 3.5), _cell, bare), const GridEdge(6, 3, true));
    });

    test('parallel walls one square apart are never confused', () {
      // Square (6,3) has walls on x = 6 and x = 7; any point picks the
      // nearer one.
      for (var k = 1; k < 10; k++) {
        final f = k / 20;
        expect(nearestEdgeAt(_at(6 + f, 3.5), _cell, l)!.x, 6);
        expect(nearestEdgeAt(_at(7 - f, 3.5), _cell, l)!.x, 7);
      }
    });
  });

  group('hitAt', () {
    HitTarget? hit(double cx, double cy,
            {MapView view = MapView.dm,
            MapSelection? selection,
            DungeonLayout? layout,
            double cell = _cell,
            double handleSlop = defaultHandleSlop}) =>
        hitAt(_at(cx, cy, cell), cell, layout ?? l,
            view: view, selection: selection, handleSlop: handleSlop);

    test('rooms, rock and corridor', () {
      expect(hit(13.5, 3.5), const RoomHit(2));
      expect(hit(4.5, 11.5), const RoomHit(3));
      expect(hit(10.5, 10.5), isNull);
      expect(hit(7.5, 3.5), isNull);
      expect(hit(-1, 3), isNull);
    });

    test('stairs beat the room they are in', () {
      expect(hit(3.5, 5.5), const StairsHit(StairsDirection.up));
      final down = baseFloor(stairsDown: const GridPoint(13, 4));
      expect(
          hit(13.5, 4.5, layout: down), const StairsHit(StairsDirection.down));
    });

    test('traps beat rooms and corridors', () {
      expect(hit(8.5, 3.5), const TrapHit(GridPoint(8, 3)));
      expect(hit(3.5, 12.5), const TrapHit(GridPoint(3, 12)));
    });

    test('stairs and traps beat an opening on their own square', () {
      // The stairs square (3,5) has the arch 3,6,h on its bottom side.
      expect(hit(3.5, 5.9), const StairsHit(StairsDirection.up));
      // A trap on (6,3), beside the arch 6,3,v.
      final trapped = DungeonLayout.fromParts(
        width: l.width,
        height: l.height,
        rooms: l.rooms,
        corridors: l.corridorCells,
        openings: {'6,3,v': DoorType.arch},
        traps: const [GridPoint(6, 3)],
        stairs: l.stairs,
      );
      expect(hit(6.1, 3.5, layout: trapped), const TrapHit(GridPoint(6, 3)));
      expect(hit(6.1, 3.5, layout: trapped, view: MapView.players),
          const OpeningHit(GridEdge(6, 3, true)));
    });

    test('openings answer within a quarter square of their line', () {
      expect(hit(12.1, 3.5), const OpeningHit(GridEdge(12, 3, true)));
      expect(hit(11.8, 3.5), const OpeningHit(GridEdge(12, 3, true)));
      expect(hit(12.3, 3.5), const RoomHit(2));
      expect(hit(6.2, 3.5), const OpeningHit(GridEdge(6, 3, true)));
      expect(hit(6.3, 3.5), isNull);
    });

    test('handles beat everything, on the selected room only', () {
      const sel = RoomSelection(1);
      // Bottom-right handle of room 1 at (6 × 24 + 4, 6 × 24 + 4).
      expect(
          hitAt(const Offset(146, 146), _cell, l,
              view: MapView.dm, selection: sel),
          const HandleHit(1, ResizeHandle.bottomRight));
      // The bottom handle at (96, 148) beats the stairs in square (3,5).
      expect(
          hitAt(const Offset(90, 140), _cell, l,
              view: MapView.dm, selection: sel),
          const HandleHit(1, ResizeHandle.bottom));
      expect(hitAt(const Offset(90, 140), _cell, l, view: MapView.dm),
          const StairsHit(StairsDirection.up));
      expect(
          hitAt(const Offset(146, 146), _cell, l,
              view: MapView.dm, selection: const RoomSelection(2)),
          isNull);
      // A door or trap selection offers no handles.
      expect(
          hitAt(const Offset(146, 146), _cell, l,
              view: MapView.dm,
              selection: const TrapSelection(0, GridPoint(8, 3))),
          isNull);
    });

    test('every handle sits where Map.dc.html draws it', () {
      final room = l.roomByNumber(2);
      handleCentres(room, _cell).forEach((h, c) {
        expect(
            hitAt(c, _cell, l,
                view: MapView.dm, selection: const RoomSelection(2)),
            HandleHit(2, h),
            reason: h.name);
      });
    });

    test('handle slop is min(22 px, a quarter of the shorter side)', () {
      // Room 1 is 96 px a side: 22 px of slop.
      const sel = RoomSelection(1);
      final corner =
          handleCentres(l.roomByNumber(1), _cell)[ResizeHandle.bottomRight]!;
      expect(
          hitAt(corner + const Offset(21, 0), _cell, l,
              view: MapView.dm, selection: sel),
          const HandleHit(1, ResizeHandle.bottomRight));
      expect(
          hitAt(corner + const Offset(23, 0), _cell, l,
              view: MapView.dm, selection: sel),
          isNull);
      // Zoomed in 3x the slop is 22 / 3 map px.
      expect(
          hitAt(corner + const Offset(8, 0), _cell, l,
              view: MapView.dm, selection: sel, handleSlop: 22 / 3),
          isNull);

      // A 3 × 3 room at the phone's 14 px squares: 42 px a side, so 10.5 px
      // of slop, and its middle is far from every handle.
      final small = DungeonLayout.fromParts(
        width: 25,
        height: 25,
        rooms: [room(1, 10, 10, 3, 3, RoomKind.entrance)],
      );
      const phone = 14.0;
      final r = small.roomByNumber(1);
      expect(handlesOffered(r, phone), isTrue);
      expect(
          hitAt(_at(11.5, 11.5, phone), phone, small,
              view: MapView.dm, selection: const RoomSelection(1)),
          const RoomHit(1));
      final tl = handleCentres(r, phone)[ResizeHandle.topLeft]!;
      expect(
          hitAt(tl + const Offset(10, 10), phone, small,
              view: MapView.dm, selection: const RoomSelection(1)),
          const HandleHit(1, ResizeHandle.topLeft));
      expect(
          hitAt(tl + const Offset(11, 11), phone, small,
              view: MapView.dm, selection: const RoomSelection(1)),
          const RoomHit(1));
    });

    test('rooms too small for handles offer none', () {
      final tiny = DungeonLayout.fromParts(
        width: 25,
        height: 25,
        rooms: [room(1, 10, 10, 2, 2, RoomKind.entrance)],
      );
      final r = tiny.roomByNumber(1);
      // 2 squares of 10 px = 20 px, under three 8 px handles.
      expect(handlesOffered(r, 10), isFalse);
      expect(handlesOffered(r, 14), isTrue);
      final tl = handleCentres(r, 10)[ResizeHandle.topLeft]!;
      expect(
          hitAt(tl, 10, tiny,
              view: MapView.dm, selection: const RoomSelection(1)),
          isNull);
    });

    test('Players view never hits a trap or a secret door', () {
      expect(hit(8.5, 3.5, view: MapView.players), isNull);
      expect(hit(3.5, 12.5, view: MapView.players), const RoomHit(3));
      final secret = _withOpenings(const {
        '6,3,v': DoorType.arch,
        '12,3,v': DoorType.secret,
      });
      expect(hit(12.1, 3.5, layout: secret),
          const OpeningHit(GridEdge(12, 3, true)));
      expect(hit(12.1, 3.5, layout: secret, view: MapView.players),
          const RoomHit(2));
      expect(hit(11.9, 3.5, layout: secret, view: MapView.players), isNull);
      // Doors and arches are drawn for players, so they still hit.
      expect(hit(6.1, 3.5, layout: secret, view: MapView.players),
          const OpeningHit(GridEdge(6, 3, true)));
      // Stairs show in both views.
      expect(hit(3.5, 5.5, view: MapView.players),
          const StairsHit(StairsDirection.up));
    });

    test('selectionFor turns hits into selections on the floor', () {
      expect(selectionFor(const RoomHit(2), 1), const RoomSelection(2));
      expect(selectionFor(const HandleHit(2, ResizeHandle.top), 1),
          const RoomSelection(2));
      expect(selectionFor(const TrapHit(GridPoint(1, 2)), 1),
          const TrapSelection(1, GridPoint(1, 2)));
      expect(selectionFor(const OpeningHit(GridEdge(1, 2, true)), 1),
          const OpeningSelection(1, GridEdge(1, 2, true)));
      expect(selectionFor(const StairsHit(StairsDirection.down), 1),
          const StairsSelection(1, StairsDirection.down));
      expect(selectionFor(null, 1), isNull);
    });
  });

  group('eraseOpAt', () {
    String? op(double cx, double cy,
            [DungeonLayout? layout, MapView view = MapView.dm]) =>
        switch (eraseOpAt(_at(cx, cy), _cell, layout ?? l, view: view)) {
          ToggleTrap(:final cell) => 'trap ${cell.x},${cell.y}',
          RemoveStairs(:final direction) => 'stairs ${direction.name}',
          SetOpening(:final edge, :final type) => 'opening ${edge.key} $type',
          EraseCells(:final cells) => 'cells $cells',
          DeleteRoom(:final number) => 'room $number',
          null => null,
          final other => '$other',
        };

    test('removes trap, stairs, opening, corridor, then room', () {
      expect(op(3.5, 12.5), 'trap 3,12');
      expect(op(8.5, 3.5), 'trap 8,3');
      expect(op(3.5, 5.5), 'stairs up');
      expect(op(13.5, 4.5, baseFloor(stairsDown: const GridPoint(13, 4))),
          'stairs down');
      expect(op(12.1, 3.5), 'opening 12,3,v null');
      expect(op(11.9, 3.5), 'opening 12,3,v null');
      expect(op(7.5, 3.5), 'cells [${const GridPoint(7, 3)}]');
      expect(op(13.5, 3.5), 'room 2');
      expect(op(10.5, 10.5), isNull);
      expect(op(-2, 3), isNull);
    });

    test('stairs and traps beat an opening on their own square', () {
      expect(op(3.5, 5.9), 'stairs up');
      final trapped = DungeonLayout.fromParts(
        width: l.width,
        height: l.height,
        rooms: l.rooms,
        corridors: l.corridorCells,
        openings: {'6,3,v': DoorType.arch},
        traps: const [GridPoint(6, 3)],
        stairs: l.stairs,
      );
      expect(op(6.1, 3.5, trapped), 'trap 6,3');
    });

    test('the Players view skips traps and secret doors', () {
      const players = MapView.players;
      expect(op(3.5, 12.5, null, players), 'room 3');
      expect(op(8.5, 3.5, null, players), 'cells [${const GridPoint(8, 3)}]');
      final secret = _withOpenings({'12,3,v': DoorType.secret});
      expect(op(12.1, 3.5, secret), 'opening 12,3,v null');
      expect(op(12.1, 3.5, secret, players), 'room 2');
      expect(
          op(11.9, 3.5, secret, players), 'cells [${const GridPoint(11, 3)}]');
      // Stairs and plain openings are drawn in both views.
      expect(op(3.5, 5.5, null, players), 'stairs up');
      expect(op(6.1, 3.5, null, players), 'opening 6,3,v null');
    });
  });

  group('geometry', () {
    test('handles resize their edges and never cross them', () {
      const r = GridRect(4, 4, 4, 3);
      expect(
          ResizeHandle.topLeft.resize(r, -1, -2), const GridRect(3, 2, 5, 5));
      expect(
          ResizeHandle.bottomRight.resize(r, 2, 1), const GridRect(4, 4, 6, 4));
      expect(ResizeHandle.top.resize(r, 5, 1), const GridRect(4, 5, 4, 2));
      expect(ResizeHandle.left.resize(r, 10, 0), const GridRect(7, 4, 1, 3));
      expect(ResizeHandle.right.resize(r, -10, 3), const GridRect(4, 4, 1, 3));
      expect(ResizeHandle.bottom.resize(r, 0, -9), const GridRect(4, 4, 4, 1));
    });

    test('steps go across, then down or up', () {
      expect(stepsBetween(const GridPoint(1, 1), const GridPoint(3, 0)), const [
        GridPoint(2, 1),
        GridPoint(3, 1),
        GridPoint(3, 0),
      ]);
      expect(
          stepsBetween(const GridPoint(1, 1), const GridPoint(1, 1)), isEmpty);
    });

    test('rectBetween includes both corners', () {
      expect(rectBetween(const GridPoint(5, 6), const GridPoint(2, 7)),
          const GridRect(2, 6, 4, 2));
    });
  });
}
