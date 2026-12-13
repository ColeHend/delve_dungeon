import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// Every edit op: what it changes, what it refuses and why, and what it
// leaves alone (loot above all).

void main() {
  final generator = DungeonGenerator();
  Dungeon base() => customDungeon([baseFloor()]);

  /// A two-floor custom dungeon: the base floor (room 2 as stairs down, at
  /// (13,3)) over an empty floor.
  Dungeon twoFloors() => customDungeon([
        baseFloor(second: RoomKind.descent, stairsDown: const GridPoint(13, 3)),
        DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [
            room(4, 11, 1, 5, 5, RoomKind.landing),
            room(5, 3, 12, 4, 4, RoomKind.end),
          ],
          stairs: const GridPoint(13, 3),
        ),
      ]);

  group('applyEdit', () {
    test('a floor out of range is refused', () {
      expect(refusal(applyEdit(base(), 1, const Renumber())),
          'There is no floor 2');
      expect(refusal(applyEdit(base(), -1, const Renumber())),
          'There is no floor 0');
    });

    test('a generated dungeon is materialised first', () {
      final g = generator.generate(const DungeonParams(floors: 2, seed: 77));
      final a =
          applied(applyEdit(g, 1, ToggleTrap(g.floors[1].corridorCells.first)));
      final m = materialise(g);
      expect(a.floors[0].sameAs(m[0]), isTrue);
      expect(a.floors[0].rooms.map((r) => r.number).toList(),
          g.floors[0].roomsByNumber.map((r) => r.number).toList());
      expect(rebuild(a).custom, isTrue);
    });

    test('floors the edit does not touch are the same objects', () {
      final d = twoFloors();
      final a = applied(applyEdit(d, 1, const ToggleTrap(GridPoint(12, 2))));
      expect(a.floors[0], same(d.floors[0]));
      expect(a.floors[1], isNot(same(d.floors[1])));
      expect(a.floors[1].traps, [const GridPoint(12, 2)]);
      expect(a.params, d.params);
      expect(a.renumbered, isEmpty);
      expect(a.removedRooms, isEmpty);
      expect(a.addedRoom, isNull);
    });
  });

  group('AddRoom', () {
    test('a floor holds at most ShareCode.maxRooms rooms', () {
      // A 60 × 60 floor tiled with 2 × 2 rooms that touch but don't overlap.
      var d = customDungeon([
        DungeonLayout.fromParts(width: 60, height: 60, rooms: const []),
      ]);
      for (var i = 0; i < ShareCode.maxRooms; i++) {
        d = edit(d, AddRoom(GridRect(2 * i % 60, 2 * (i ~/ 30), 2, 2)));
      }
      expect(d.layout.rooms, hasLength(ShareCode.maxRooms));
      const i = ShareCode.maxRooms;
      expect(
          refusal(applyEdit(
              d, 0, const AddRoom(GridRect(2 * i % 60, 2 * (i ~/ 30), 2, 2)))),
          'A floor holds at most ${ShareCode.maxRooms} rooms');
      // The full floor still round-trips through its share code.
      final code =
          ShareCode.encode(d.params, HouseRules.defaults(), floors: d.floors);
      expect(ShareCode.parse(code), isA<ShareCodeContent>());
    });

    test('numbers the room one past the highest in the dungeon', () {
      final a = applied(
          applyEdit(twoFloors(), 0, const AddRoom(GridRect(12, 12, 3, 3))));
      expect(a.addedRoom, 6);
      final r = a.floors[0].rooms.last;
      expect([r.number, r.x, r.y, r.width, r.height, r.kind],
          [6, 12, 12, 3, 3, RoomKind.empty]);
      expect(a.floors[0].rooms, hasLength(4));
    });

    test('the first room on an empty floor is the entrance or landing', () {
      final blank = customDungeon(
          [DungeonLayout.blank(20, 20), DungeonLayout.blank(20, 20)]);
      final top =
          applied(applyEdit(blank, 0, const AddRoom(GridRect(1, 1, 3, 3))));
      expect(top.addedRoom, 1);
      expect(top.floors[0].rooms.single.kind, RoomKind.entrance);
      final below =
          applied(applyEdit(blank, 1, const AddRoom(GridRect(1, 1, 3, 3))));
      expect(below.addedRoom, 1);
      expect(below.floors[1].rooms.single.kind, RoomKind.landing);
      final next = applied(
          applyEdit(rebuild(top), 0, const AddRoom(GridRect(8, 8, 2, 2))));
      expect(next.addedRoom, 2);
      expect(next.floors[0].rooms.last.kind, RoomKind.empty);
    });

    test('a unique kind demotes its old holder', () {
      final a = applied(applyEdit(base(), 0,
          const AddRoom(GridRect(12, 12, 3, 3), kind: RoomKind.end)));
      expect(a.floors[0].roomByNumber(4).kind, RoomKind.end);
      expect(a.floors[0].roomByNumber(2).kind, RoomKind.empty);
      final t = applied(applyEdit(base(), 0,
          const AddRoom(GridRect(12, 12, 3, 3), kind: RoomKind.treasure)));
      expect(t.floors[0].roomByNumber(4).kind, RoomKind.treasure);
      expect(t.floors[0].roomByNumber(2).kind, RoomKind.end);
    });

    test('kinds on the wrong floor are refused', () {
      final d = twoFloors();
      const rect = GridRect(12, 12, 3, 3);
      expect(
          refusal(
              applyEdit(d, 1, const AddRoom(rect, kind: RoomKind.entrance))),
          'The entrance goes on the top floor');
      expect(refusal(applyEdit(d, 0, const AddRoom(rect, kind: RoomKind.end))),
          'The ending room goes on the bottom floor');
      expect(
          refusal(applyEdit(d, 0, const AddRoom(rect, kind: RoomKind.landing))),
          'Landing is for floors 2 and below');
      expect(
          refusal(applyEdit(d, 1, const AddRoom(rect, kind: RoomKind.descent))),
          'Stairs down needs a floor below. Add a floor first.');
    });

    test('refuses overlaps, tiny rooms and the edge of the map', () {
      final d = base();
      expect(refusal(applyEdit(d, 0, const AddRoom(GridRect(4, 4, 3, 3)))),
          "Rooms can't overlap");
      expect(refusal(applyEdit(d, 0, const AddRoom(GridRect(12, 12, 1, 3)))),
          'Rooms are at least 2 × 2 squares');
      expect(refusal(applyEdit(d, 0, const AddRoom(GridRect(12, 12, 3, 0)))),
          'Rooms are at least 2 × 2 squares');
      expect(refusal(applyEdit(d, 0, const AddRoom(GridRect(18, 18, 3, 3)))),
          "That's off the map");
      expect(refusal(applyEdit(d, 0, const AddRoom(GridRect(-1, 15, 3, 3)))),
          "That's off the map");
      // Touching another room is fine.
      expect(applyEdit(d, 0, const AddRoom(GridRect(6, 2, 2, 2))),
          isA<EditApplied>());
    });

    test('a corridor through the new room still connects', () {
      final a =
          applied(applyEdit(base(), 0, const AddRoom(GridRect(8, 2, 2, 3))));
      final f = a.floors[0];
      expect(f.openings['8,3,v']?.type, DoorType.arch);
      expect(f.openings['10,3,v']?.type, DoorType.arch);
      expect(f.corridorCells.contains(const GridPoint(8, 3)), isFalse);
      expect(f.cellAt(9, 3), 3);
      expect(f.traps, contains(const GridPoint(8, 3)),
          reason: 'the trap is on room floor now');
      final d = rebuild(a);
      expect(checkMap(d), isEmpty);
    });

    test('an opening on a room it touches stays, now between two rooms', () {
      // Over the corridor below room 1: 3,6,h now joins room 1 and room 4,
      // and the corridor carries on through 3,9,h.
      final a =
          applied(applyEdit(base(), 0, const AddRoom(GridRect(2, 6, 3, 3))));
      final f = a.floors[0];
      expect(f.openings['3,6,h']?.roomIndex, 3);
      expect(f.openings['3,9,h']?.type, DoorType.arch);
      expect(checkMap(rebuild(a)), isEmpty);
    });
  });

  group('MoveRoom', () {
    test('a room moved onto a corridor is cut into it with arches', () {
      // Room 3 (2,10) moves up 3 onto the column-3 corridor (y 6..9): rows
      // 7..9 are absorbed and the corridor at (3,6) meets its top wall.
      final a = applied(
          applyEdit(customDungeon([baseFloor()]), 0, const MoveRoom(3, 0, -3)));
      expect(a.floors[0].openings['3,7,h']?.type, DoorType.arch);
      expect(checkMap(rebuild(a)), isEmpty);
    });

    test(
        'doors on its walls travel with it and are kept where they meet '
        'floor', () {
      // Room 2 one square left: it swallows corridor (11,3) and its door
      // lands on 11,3,v, still facing the corridor.
      final a = applied(applyEdit(base(), 0, const MoveRoom(2, -1, 0)));
      final f = a.floors[0];
      final r = f.roomByNumber(2);
      expect([r.x, r.y], [11, 2]);
      expect(f.openings.containsKey('12,3,v'), isFalse);
      expect(f.openings['11,3,v']?.type, DoorType.door);
      expect(f.corridorCells.contains(const GridPoint(11, 3)), isFalse);
      expect(f.cellAt(15, 3), DungeonLayout.rockCell, reason: 'vacated');
    });

    test('stairs, traps and doors inside move; doors facing rock go', () {
      final a = applied(applyEdit(base(), 0, const MoveRoom(1, 0, 1)));
      final f = a.floors[0];
      expect(f.stairs, const GridPoint(3, 6));
      expect(f.openings.containsKey('6,3,v'), isFalse);
      expect(f.openings.containsKey('6,4,v'), isFalse, reason: 'faces rock');
      expect(f.openings['3,7,h']?.type, DoorType.arch,
          reason: 'its south door moved onto the corridor');
      final b = applied(applyEdit(base(), 0, const MoveRoom(3, 6, 2)));
      final g = b.floors[0];
      expect(g.traps, contains(const GridPoint(9, 14)));
      expect(g.traps, isNot(contains(const GridPoint(3, 12))));
      expect(g.openings.containsKey('3,10,h'), isFalse);
      expect(g.openings.containsKey('9,12,h'), isFalse);
    });

    test(
        'refuses leaving the map, overlaps, unknown rooms and shared '
        'stairs', () {
      final d = base();
      expect(refusal(applyEdit(d, 0, const MoveRoom(2, 5, 0))),
          "That's off the map");
      expect(refusal(applyEdit(d, 0, const MoveRoom(1, -3, 0))),
          "That's off the map");
      expect(refusal(applyEdit(d, 0, const MoveRoom(3, 0, -7))),
          "Rooms can't overlap");
      expect(refusal(applyEdit(d, 0, const MoveRoom(99, 1, 0))),
          'There is no room 99');
      final shared = customDungeon([
        DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [room(1, 2, 2, 3, 3, RoomKind.entrance)],
          corridors: {for (var x = 6; x <= 8; x++) GridPoint(x, 3)},
          stairs: const GridPoint(7, 3),
          stairsDown: const GridPoint(2, 3),
        ),
      ]);
      expect(refusal(applyEdit(shared, 0, const MoveRoom(1, 5, 0))),
          "Stairs up and down can't share a square");
    });
  });

  group('ResizeRoom', () {
    test('a room grown over its corridor stays reachable', () {
      // Room 2 (12,2) grows left over corridor cells (10,3) and (11,3): its
      // old door at 12,3 is dropped and an arch is cut at 10,3.
      final a = applied(applyEdit(customDungeon([baseFloor()]), 0,
          const ResizeRoom(2, GridRect(10, 2, 6, 4))));
      final f = a.floors[0];
      expect(f.openings.containsKey('12,3,v'), isFalse);
      expect(f.openings['10,3,v']?.type, DoorType.arch);
      expect(checkMap(rebuild(a)), isEmpty);
    });

    test('keeps doors on shared walls and pulls stairs inside', () {
      final a = applied(
          applyEdit(base(), 0, const ResizeRoom(1, GridRect(2, 2, 4, 3))));
      final f = a.floors[0];
      final r = f.roomByNumber(1);
      expect([r.x, r.y, r.width, r.height], [2, 2, 4, 3]);
      expect(f.openings.containsKey('3,6,h'), isFalse);
      expect(f.openings['6,3,v']?.type, DoorType.arch);
      expect(f.stairs, const GridPoint(3, 4));
      expect(f.cellAt(3, 5), DungeonLayout.rockCell);
    });

    test('drops traps left outside', () {
      final a = applied(
          applyEdit(base(), 0, const ResizeRoom(3, GridRect(2, 10, 4, 2))));
      final f = a.floors[0];
      expect(f.traps, [const GridPoint(8, 3)]);
      expect(f.openings['3,10,h']?.type, DoorType.arch);
    });

    test('growing over a corridor absorbs it', () {
      final a = applied(
          applyEdit(base(), 0, const ResizeRoom(2, GridRect(10, 2, 6, 4))));
      final f = a.floors[0];
      expect(f.corridorCells.contains(const GridPoint(10, 3)), isFalse);
      expect(f.openings.containsKey('12,3,v'), isFalse,
          reason: 'no longer on the wall');
      expect(f.traps, contains(const GridPoint(8, 3)));
    });

    test('refusals', () {
      final d = base();
      expect(
          refusal(applyEdit(d, 0, const ResizeRoom(1, GridRect(2, 2, 1, 4)))),
          'Rooms are at least 2 × 2 squares');
      expect(
          refusal(applyEdit(d, 0, const ResizeRoom(1, GridRect(2, 2, 4, 30)))),
          "That's off the map");
      expect(
          refusal(applyEdit(d, 0, const ResizeRoom(1, GridRect(2, 2, 12, 4)))),
          "Rooms can't overlap");
      expect(
          refusal(applyEdit(d, 0, const ResizeRoom(9, GridRect(2, 2, 4, 4)))),
          'There is no room 9');
      // Its own old rect does not count as an overlap.
      expect(applyEdit(d, 0, const ResizeRoom(1, GridRect(2, 2, 4, 4))),
          isA<EditApplied>());
      final shared = customDungeon([
        DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [room(1, 2, 2, 3, 3, RoomKind.entrance)],
          corridors: {for (var x = 6; x <= 8; x++) GridPoint(x, 3)},
          stairs: const GridPoint(7, 3),
          stairsDown: const GridPoint(2, 3),
        ),
      ]);
      expect(
          refusal(
              applyEdit(shared, 0, const ResizeRoom(1, GridRect(7, 2, 2, 3)))),
          "Stairs up and down can't share a square");
    });
  });

  group('DeleteRoom', () {
    test('takes its squares, doors, traps and stairs', () {
      final a = applied(applyEdit(base(), 0, const DeleteRoom(1)));
      final f = a.floors[0];
      expect(a.removedRooms, {1});
      expect([for (final r in f.rooms) r.number], [2, 3]);
      expect([for (final r in f.rooms) r.index], [0, 1]);
      expect(f.cellAt(3, 3), DungeonLayout.rockCell);
      expect(f.stairs, isNull);
      expect(f.openings.keys.toSet(), {'12,3,v', '3,10,h'});
      final b = applied(applyEdit(base(), 0, const DeleteRoom(3)));
      expect(b.floors[0].traps, [const GridPoint(8, 3)]);
      expect(b.removedRooms, {3});
    });

    test('an unknown room is refused', () {
      expect(refusal(applyEdit(base(), 0, const DeleteRoom(4))),
          'There is no room 4');
    });
  });

  group('SetRoomKind', () {
    test('sets the kind and demotes the old holder of a unique kind', () {
      final a = applied(
          applyEdit(base(), 0, const SetRoomKind(3, RoomKind.treasure)));
      expect(a.floors[0].roomByNumber(3).kind, RoomKind.treasure);
      final b =
          applied(applyEdit(base(), 0, const SetRoomKind(3, RoomKind.end)));
      expect(b.floors[0].roomByNumber(3).kind, RoomKind.end);
      expect(b.floors[0].roomByNumber(2).kind, RoomKind.empty);
      final c = applied(
          applyEdit(base(), 0, const SetRoomKind(3, RoomKind.entrance)));
      expect(c.floors[0].roomByNumber(1).kind, RoomKind.empty);
      expect(c.floors[0].stairs, const GridPoint(3, 5), reason: 'stays put');
      final d = applied(
          applyEdit(twoFloors(), 1, const SetRoomKind(5, RoomKind.landing)));
      expect(d.floors[1].roomByNumber(4).kind, RoomKind.empty);
      final e = applied(
          applyEdit(twoFloors(), 0, const SetRoomKind(3, RoomKind.descent)));
      expect(e.floors[0].roomByNumber(2).kind, RoomKind.empty);
    });

    test('refusals', () {
      final d = twoFloors();
      expect(refusal(applyEdit(d, 0, const SetRoomKind(3, RoomKind.landing))),
          'Landing is for floors 2 and below');
      expect(refusal(applyEdit(d, 1, const SetRoomKind(5, RoomKind.descent))),
          'Stairs down needs a floor below. Add a floor first.');
      expect(refusal(applyEdit(d, 1, const SetRoomKind(5, RoomKind.entrance))),
          'The entrance goes on the top floor');
      expect(refusal(applyEdit(d, 0, const SetRoomKind(3, RoomKind.end))),
          'The ending room goes on the bottom floor');
      expect(refusal(applyEdit(d, 0, const SetRoomKind(5, RoomKind.empty))),
          'There is no room 5',
          reason: 'room 5 is on floor 2');
    });
  });

  group('PaintCorridor', () {
    test('joins points with an L, across first', () {
      final a = applied(applyEdit(base(), 0,
          const PaintCorridor([GridPoint(12, 8), GridPoint(16, 12)])));
      final c = a.floors[0].corridorCells;
      for (final p in const [
        GridPoint(12, 8),
        GridPoint(14, 8),
        GridPoint(16, 8),
        GridPoint(16, 10),
        GridPoint(16, 12),
      ]) {
        expect(c, contains(p));
      }
      expect(c, isNot(contains(const GridPoint(12, 12))));
    });

    test('cuts arches into rooms but leaves room squares and doors alone', () {
      final a = applied(applyEdit(
          base(), 0, const PaintCorridor([GridPoint(0, 3), GridPoint(12, 3)])));
      final f = a.floors[0];
      expect(f.corridorCells, contains(const GridPoint(1, 3)));
      expect(f.cellAt(3, 3), 0, reason: 'room squares are untouched');
      expect(f.openings['2,3,v']?.type, DoorType.arch);
      expect(f.openings['6,3,v']?.type, DoorType.arch);
      expect(f.openings['12,3,v']?.type, DoorType.door, reason: 'kept');
      final b = applied(applyEdit(base(), 0,
          const PaintCorridor([GridPoint(13, 5), GridPoint(13, 8)])));
      expect(b.floors[0].openings['13,6,h']?.type, DoorType.arch);
    });

    test('cuts an arch between two touching rooms', () {
      final d = customDungeon([
        DungeonLayout.fromParts(width: 20, height: 20, rooms: [
          room(1, 2, 2, 3, 3, RoomKind.entrance),
          room(2, 5, 2, 3, 3, RoomKind.end),
        ]),
      ]);
      final a = applied(applyEdit(
          d, 0, const PaintCorridor([GridPoint(3, 3), GridPoint(6, 3)])));
      expect(a.floors[0].openings['5,3,v']?.type, DoorType.arch);
      expect(a.floors[0].corridorCells, isEmpty);
    });

    test('one square is fine', () {
      final a = applied(
          applyEdit(base(), 0, const PaintCorridor([GridPoint(10, 10)])));
      expect(a.floors[0].corridorCells, contains(const GridPoint(10, 10)));
    });

    test('refusals', () {
      expect(
          refusal(applyEdit(base(), 0,
              const PaintCorridor([GridPoint(5, 5), GridPoint(25, 5)]))),
          "That's off the map");
      expect(refusal(applyEdit(base(), 0, const PaintCorridor([]))),
          'Draw at least one square');
    });
  });

  group('EraseCells', () {
    test('erases traps and corridors, and doors left facing rock', () {
      final a = applied(applyEdit(
          base(), 0, const EraseCells([GridPoint(8, 3), GridPoint(6, 3)])));
      final f = a.floors[0];
      expect(f.cellAt(8, 3), DungeonLayout.rockCell);
      expect(f.cellAt(6, 3), DungeonLayout.rockCell);
      expect(f.traps, [const GridPoint(3, 12)]);
      expect(f.openings.containsKey('6,3,v'), isFalse);
      final b =
          applied(applyEdit(base(), 0, const EraseCells([GridPoint(3, 12)])));
      expect(b.floors[0].traps, [const GridPoint(8, 3)]);
      expect(b.floors[0].cellAt(3, 12), 2, reason: 'rooms are never erased');
    });

    test('stairs on an erased corridor go with it', () {
      final d =
          edit(base(), const SetStairs(GridPoint(9, 3), StairsDirection.up));
      final a = applied(applyEdit(d, 0, const EraseCells([GridPoint(9, 3)])));
      expect(a.floors[0].stairs, isNull);
    });

    test('nothing to erase is refused', () {
      expect(
          refusal(applyEdit(
              base(),
              0,
              const EraseCells(
                  [GridPoint(13, 3), GridPoint(0, 0), GridPoint(-4, 50)]))),
          'Nothing to erase here');
      expect(refusal(applyEdit(base(), 0, const EraseCells([]))),
          'Nothing to erase here');
    });
  });

  group('SetOpening', () {
    test('adds, changes and removes openings', () {
      final a = applied(applyEdit(
          base(), 0, const SetOpening(GridEdge(12, 3, true), DoorType.locked)));
      expect(a.floors[0].openings['12,3,v']?.type, DoorType.locked);
      final b = applied(
          applyEdit(base(), 0, const SetOpening(GridEdge(6, 3, true), null)));
      expect(b.floors[0].openings.containsKey('6,3,v'), isFalse);
      final c = applied(applyEdit(rebuild(b), 0,
          const SetOpening(GridEdge(6, 3, true), DoorType.secret)));
      expect(c.floors[0].openings['6,3,v']?.type, DoorType.secret);
      expect(c.floors[0].openings['6,3,v']?.roomIndex, 0);
      final rooms = customDungeon([
        DungeonLayout.fromParts(width: 20, height: 20, rooms: [
          room(1, 2, 2, 3, 3, RoomKind.entrance),
          room(2, 5, 2, 3, 3, RoomKind.end),
        ]),
      ]);
      final d = applied(applyEdit(
          rooms, 0, const SetOpening(GridEdge(5, 3, true), DoorType.door)));
      expect(d.floors[0].openings['5,3,v']?.roomIndex, 1);
    });

    test('refuses edges that are not between two regions', () {
      const reason =
          'Doors go in a wall between a room and a corridor or two rooms';
      for (final edge in const [
        GridEdge(1, 3, true), // rock / rock
        GridEdge(2, 3, true), // rock / room
        GridEdge(8, 3, true), // corridor / corridor
        GridEdge(4, 3, true), // inside a room
        GridEdge(0, 3, true), // the border
        GridEdge(3, 20, false), // past the bottom
      ]) {
        expect(refusal(applyEdit(base(), 0, SetOpening(edge, DoorType.arch))),
            reason,
            reason: '$edge');
        expect(refusal(applyEdit(base(), 0, SetOpening(edge, null))), reason);
      }
    });
  });

  group('ToggleTrap', () {
    test('adds and removes traps', () {
      final a =
          applied(applyEdit(base(), 0, const ToggleTrap(GridPoint(10, 3))));
      expect(a.floors[0].traps, contains(const GridPoint(10, 3)));
      final b =
          applied(applyEdit(base(), 0, const ToggleTrap(GridPoint(8, 3))));
      expect(b.floors[0].traps, [const GridPoint(3, 12)]);
      final c =
          applied(applyEdit(base(), 0, const ToggleTrap(GridPoint(13, 3))));
      expect(c.floors[0].traps, contains(const GridPoint(13, 3)));
    });

    test('refused on rock and off the map', () {
      const reason = 'Traps go on a room or corridor square';
      expect(refusal(applyEdit(base(), 0, const ToggleTrap(GridPoint(0, 0)))),
          reason);
      expect(refusal(applyEdit(base(), 0, const ToggleTrap(GridPoint(-1, 5)))),
          reason);
    });
  });

  group('SetStairs and RemoveStairs', () {
    test('move the stairs up and down', () {
      final a = applied(applyEdit(
          base(), 0, const SetStairs(GridPoint(13, 3), StairsDirection.up)));
      expect(a.floors[0].stairs, const GridPoint(13, 3));
      final b = applied(applyEdit(twoFloors(), 0,
          const SetStairs(GridPoint(14, 4), StairsDirection.down)));
      expect(b.floors[0].stairsDown, const GridPoint(14, 4));
      expect(b.floors[0].stairs, const GridPoint(3, 5));
      final c = applied(applyEdit(
          base(), 0, const SetStairs(GridPoint(9, 3), StairsDirection.up)));
      expect(c.floors[0].stairs, const GridPoint(9, 3),
          reason: 'a corridor square will do');
    });

    test('refusals', () {
      expect(
          refusal(applyEdit(
              base(), 0, const SetStairs(GridPoint(0, 0), StairsDirection.up))),
          'Stairs go on a room or corridor square');
      expect(
          refusal(applyEdit(base(), 0,
              const SetStairs(GridPoint(13, 3), StairsDirection.down))),
          "There's no floor below. Add a floor first.");
      expect(
          refusal(applyEdit(twoFloors(), 0,
              const SetStairs(GridPoint(13, 3), StairsDirection.up))),
          "Stairs up and down can't share a square");
      expect(
          refusal(applyEdit(twoFloors(), 0,
              const SetStairs(GridPoint(3, 5), StairsDirection.down))),
          "Stairs up and down can't share a square");
    });

    test('remove', () {
      final a =
          applied(applyEdit(base(), 0, const RemoveStairs(StairsDirection.up)));
      expect(a.floors[0].stairs, isNull);
      final b = applied(
          applyEdit(twoFloors(), 0, const RemoveStairs(StairsDirection.down)));
      expect(b.floors[0].stairsDown, isNull);
      expect(
          refusal(
              applyEdit(rebuild(a), 0, const RemoveStairs(StairsDirection.up))),
          'There are no stairs up here');
      expect(
          refusal(
              applyEdit(base(), 0, const RemoveStairs(StairsDirection.down))),
          'There are no stairs down here');
    });
  });

  group('ResizeGrid', () {
    test('grows every floor and the params', () {
      final d = twoFloors();
      final a = applied(applyEdit(d, 1, const ResizeGrid(30, 25)));
      expect(a.params.gridWidth, 30);
      expect(a.params.gridHeight, 25);
      for (var k = 0; k < 2; k++) {
        final f = a.floors[k];
        final old = d.floors[k];
        expect([f.width, f.height], [30, 25]);
        expect(f.rooms.map((r) => '$r'), old.rooms.map((r) => '$r'));
        expect(f.corridorCells, old.corridorCells);
        expect(f.openings.keys.toSet(), old.openings.keys.toSet());
        expect(f.traps, old.traps);
        expect(f.stairs, old.stairs);
        expect(f.stairsDown, old.stairsDown);
      }
      final built = rebuild(a);
      expect(built.layout.width, 30);
      expect(itemsText(built.loot), itemsText(d.loot));
    });

    test('refuses to crop, naming the smallest size that fits', () {
      final d = base();
      expect(minGridFor(d.floors), const GridSize(16, 14));
      expect(refusal(applyEdit(d, 0, const ResizeGrid(15, 20))),
          'Your drawing needs at least 16 × 14');
      expect(refusal(applyEdit(d, 0, const ResizeGrid(20, 13))),
          'Your drawing needs at least 16 × 14');
      final a = applied(applyEdit(d, 0, const ResizeGrid(16, 14)));
      expect(a.floors[0].rooms, hasLength(3));
      expect(a.floors[0].openings, hasLength(4));
      // The deepest drawing on any floor counts.
      expect(minGridFor(twoFloors().floors), const GridSize(16, 16));
      // Never below the panel's minimum.
      expect(minGridFor([DungeonLayout.blank(20, 20)]),
          const GridSize(DungeonParams.minGrid, DungeonParams.minGrid));
      final trapped = edit(customDungeon([DungeonLayout.blank(30, 30)]),
          const PaintCorridor([GridPoint(25, 2), GridPoint(25, 2)]));
      expect(minGridFor(trapped.floors), const GridSize(26, 10));
    });

    test('refuses sizes the panel does not offer', () {
      const reason = 'The grid is 10 to 60 squares a side';
      expect(refusal(applyEdit(base(), 0, const ResizeGrid(9, 20))), reason);
      expect(refusal(applyEdit(base(), 0, const ResizeGrid(20, 61))), reason);
    });
  });

  group('AddFloor', () {
    test('under a generated floor it builds what generate would have', () {
      for (var seed = 1; seed <= 40; seed++) {
        for (var floors = 1; floors <= 3; floors++) {
          final p = DungeonParams(
              seed: seed * 7919, floors: floors, rooms: 2 + seed % 8);
          final g = generator.generate(p);
          final a = applied(applyEdit(g, 0, const AddFloor()));
          final want = generator.generate(p.copyWith(floors: floors + 1));
          final m = materialise(want);
          expect(a.params, want.params);
          expect(a.floors, hasLength(floors + 1));
          for (var k = 0; k <= floors; k++) {
            expect(a.floors[k].sameAs(m[k]), isTrue,
                reason: 'seed $seed floors $floors floor $k');
          }
          final built = rebuild(a);
          expect(lootTextOf(built), lootTextOf(want), reason: 'seed $seed');
          // The stairs line up.
          expect(a.floors[floors].stairs, a.floors[floors - 1].stairsDown);
          expect(
              a.floors[floors].arrivalRoom!.contains(
                  a.floors[floors].stairs!.x, a.floors[floors].stairs!.y),
              isTrue);
          checkInvariants(built, 'seed $seed');
        }
      }
    });

    test('the old ending room becomes stairs down', () {
      final a = applied(applyEdit(base(), 0, const AddFloor(blank: true)));
      final top = a.floors[0];
      expect(top.roomByNumber(2).kind, RoomKind.descent);
      expect(top.stairsDown, const GridPoint(14, 2), reason: 'top centre');
      expect(a.floors[1].sameAs(DungeonLayout.blank(20, 20)), isTrue);
      expect(a.params.floors, 2);
      checkInvariants(rebuild(a), 'blank below');
    });

    test('existing stairs down are kept, and an ending room still turns', () {
      final d = customDungeon([
        baseFloor(stairsDown: const GridPoint(4, 4)),
      ]);
      final a = applied(applyEdit(d, 0, const AddFloor()));
      expect(a.floors[0].stairsDown, const GridPoint(4, 4));
      expect(a.floors[0].roomByNumber(2).kind, RoomKind.descent);
      final below = a.floors[1];
      expect(below.stairs, const GridPoint(4, 4));
      expect(below.arrivalRoom!.kind, RoomKind.landing);
      expect(
          below.rooms.map((r) => r.number).reduce((a, b) => a < b ? a : b), 4);
      checkInvariants(rebuild(a), 'kept stairs');
    });

    test('without an ending room the highest-numbered room is used', () {
      final d = customDungeon([baseFloor(second: RoomKind.combat)]);
      final a = applied(applyEdit(d, 0, const AddFloor(blank: true)));
      final r = a.floors[0].roomByNumber(3);
      expect(r.kind, RoomKind.descent);
      expect(a.floors[0].stairsDown, const GridPoint(4, 10));
      // A lone arrival room keeps its kind; the stairs step aside.
      final lone = customDungeon([
        DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [room(1, 4, 4, 3, 3, RoomKind.entrance)],
          stairs: const GridPoint(5, 4),
        ),
      ]);
      final b = applied(applyEdit(lone, 0, const AddFloor()));
      expect(b.floors[0].rooms.single.kind, RoomKind.entrance);
      expect(b.floors[0].stairsDown, const GridPoint(5, 6));
      expect(b.floors[1].stairs, const GridPoint(5, 6));
      expect(b.floors[1].arrivalRoom!.kind, RoomKind.landing);
      checkInvariants(rebuild(b), 'lone');
    });

    test('an empty floor gives no stairs and a free arrival', () {
      final d = customDungeon([DungeonLayout.blank(25, 25)],
          params: const DungeonParams(seed: 4));
      final a = applied(applyEdit(d, 0, const AddFloor()));
      expect(a.floors[0].stairsDown, isNull);
      final below = a.floors[1];
      expect(below.rooms, isNotEmpty);
      expect(below.arrivalRoom!.kind, RoomKind.landing);
      expect(below.rooms.map((r) => r.number).toSet(),
          {for (var i = 1; i <= below.rooms.length; i++) i});
      final blank = applied(applyEdit(d, 0, const AddFloor(blank: true)));
      expect(blank.floors[1].rooms, isEmpty);
    });

    test('refused at the most floors', () {
      final d = generator
          .generate(const DungeonParams(floors: DungeonParams.maxFloors));
      expect(refusal(applyEdit(d, 0, const AddFloor())),
          'A dungeon has at most 5 floors');
    });
  });

  group('RemoveFloor', () {
    test('drops the bottom floor and turns stairs down into the ending room',
        () {
      for (var seed = 1; seed <= 40; seed++) {
        final p = DungeonParams(seed: seed, floors: 2, rooms: 1 + seed % 9);
        final g = generator.generate(p);
        final a = applied(applyEdit(g, 1, const RemoveFloor()));
        expect(a.removedRooms, {for (final r in g.floors[1].rooms) r.number});
        expect(a.params, p.copyWith(floors: 1));
        final one = generator.generate(p.copyWith(floors: 1));
        expect(a.floors.single.sameAs(materialise(one).single), isTrue,
            reason: 'seed $seed');
        expect(lootTextOf(rebuild(a)), lootTextOf(one));
      }
    });

    test('on blank floors', () {
      final d = customDungeon(
          [DungeonLayout.blank(20, 20), DungeonLayout.blank(20, 20)]);
      final a = applied(applyEdit(d, 0, const RemoveFloor()));
      expect(a.floors.single, isNot(same(d.floors[0])));
      expect(a.floors.single.sameAs(d.floors[0]), isTrue);
      expect(a.removedRooms, isEmpty);
      expect(a.params.floors, 1);
    });

    test('add then remove brings a custom floor back', () {
      final d = base();
      final added = edit(d, const AddFloor());
      expect(added.floors[0].roomByNumber(2).kind, RoomKind.descent);
      final a = applied(applyEdit(added, 0, const RemoveFloor()));
      expect(a.floors.single.roomByNumber(2).kind, RoomKind.end);
      expect(a.floors.single.stairsDown, isNull);
      expect(a.floors.single.sameAs(d.layout), isTrue);
    });

    test('refused with one floor', () {
      expect(refusal(applyEdit(base(), 0, const RemoveFloor())),
          'A dungeon needs at least one floor');
    });
  });

  group('Renumber', () {
    test('arrival first, ending room last, the rest by distance', () {
      final d = customDungeon([
        baseFloor(numbers: [5, 9, 2])
      ]);
      final a = applied(applyEdit(d, 0, const Renumber()));
      final f = a.floors[0];
      expect([for (final r in f.rooms) r.number], [1, 3, 2]);
      expect(a.renumbered, {5: 1, 9: 3});
      expect([for (final r in f.rooms) r.x], [2, 12, 2],
          reason: 'list order is unchanged');
    });

    test('unreachable rooms go after the rest, before the ending room', () {
      final d = edit(base(), const AddRoom(GridRect(12, 12, 3, 3)));
      final withFar = edit(d, const AddRoom(GridRect(16, 15, 3, 3)));
      final linked = edit(
          withFar,
          const PaintCorridor(
              [GridPoint(8, 3), GridPoint(8, 16), GridPoint(16, 16)]));
      // Room 4 (12,12) is cut off; room 5 (16,15) is reached by the new
      // corridor, so it comes before room 4.
      final a = applied(applyEdit(linked, 0, const Renumber()));
      final f = a.floors[0];
      expect([for (final r in f.rooms) r.number], [1, 5, 2, 4, 3]);
      expect(a.renumbered, {2: 5, 3: 2, 5: 3});
    });

    test('continuous across floors and loot stays in its rooms', () {
      for (var seed = 1; seed <= 30; seed++) {
        final p = DungeonParams(seed: seed, floors: 3, rooms: 5 + seed % 4);
        final g = generator.generate(p);
        // Leave a gap on the top floor first.
        final victim = g.floors[0].roomsByNumber[1].number;
        final gapped = edit(g, DeleteRoom(victim));
        final a = applied(applyEdit(gapped, 2, const Renumber()));
        final d = rebuild(a);
        var next = 1;
        for (var k = 0; k < 3; k++) {
          final f = a.floors[k];
          final numbers = [for (final r in f.rooms) r.number]..sort();
          expect(numbers, [for (var i = 0; i < f.rooms.length; i++) next + i],
              reason: 'seed $seed floor $k');
          next += f.rooms.length;
          expect(f.arrivalRoom!.number, numbers.first);
          final last = f.rooms.firstWhere(
              (r) => r.kind == RoomKind.end || r.kind == RoomKind.descent);
          expect(last.number, numbers.last);
          final old = gapped.floors[k];
          expect([for (final r in f.rooms) r.rect],
              [for (final r in old.rooms) r.rect]);
          expect(a.renumbered.keys.every((n) => gapped.roomByNumber(n) != null),
              isTrue);
        }
        final moved = [
          for (final i in gapped.loot.items)
            '${i.name}|${i.rarity.label}|'
                '${a.renumbered[i.roomNumber] ?? i.roomNumber}'
                '${i.isTopPrize ? '|top' : ''}',
        ];
        expect(itemsText(d.loot), moved, reason: 'seed $seed');
        // Renumbering again changes nothing.
        final again = applied(applyEdit(d, 0, const Renumber()));
        expect(again.renumbered, isEmpty);
        for (var k = 0; k < 3; k++) {
          expect(again.floors[k], same(d.floors[k]));
        }
      }
    });
  });

  group('Renumber without an ending room', () {
    test('the final room and the loot stay in their rooms', () {
      // No end room: room 3 (2,10) is last in the list and so the final
      // room. It is nearer the entrance than room 2, so Renumber swaps
      // their numbers, but the top prize must stay in room 3's squares.
      final d = customDungeon([baseFloor(second: RoomKind.empty)],
          params: const DungeonParams(seed: 9));
      expect(d.finalRoom!.rect, const GridRect(2, 10, 4, 4));
      final a = applied(applyEdit(d, 0, const Renumber()));
      expect(a.renumbered, {2: 3, 3: 2});
      final after = rebuild(a);
      expect(after.finalRoom!.rect, const GridRect(2, 10, 4, 4));
      final top = after.loot.items.firstWhere((i) => i.isTopPrize);
      expect(after.roomByNumber(top.roomNumber)!.room.rect,
          const GridRect(2, 10, 4, 4));
      expect(itemsText(after.loot), [
        for (final i in d.loot.items)
          '${i.name}|${i.rarity.label}|'
              '${a.renumbered[i.roomNumber] ?? i.roomNumber}'
              '${i.isTopPrize ? '|top' : ''}',
      ]);
    });

    test('over generated maps with the ending room deleted', () {
      for (var seed = 1; seed <= 30; seed++) {
        final p = DungeonParams(seed: seed, floors: 1 + seed % 3);
        final g = generator.generate(p);
        final k = g.floors.length - 1;
        final end = g.floors[k].endingRoom!.number;
        final gone = edit(
            generator.build(p, floors: materialise(g)), DeleteRoom(end), k);
        final a = applied(applyEdit(gone, k, const Renumber()));
        final d = rebuild(a);
        final before = gone.finalRoom!;
        expect(d.finalRoom!.rect, before.rect, reason: 'seed $seed');
        final moved = [
          for (final i in gone.loot.items)
            '${i.name}|${i.rarity.label}|'
                '${a.renumbered[i.roomNumber] ?? i.roomNumber}'
                '${i.isTopPrize ? '|top' : ''}',
        ];
        expect(itemsText(d.loot), moved, reason: 'seed $seed');
      }
    });
  });

  group('loot stays put', () {
    test('move, resize, renumber, doors, traps, corridors, erase, stairs', () {
      for (var seed = 1; seed <= 25; seed++) {
        final p = DungeonParams(
            seed: seed * 31, floors: 1 + seed % 3, size: DungeonSize.huge);
        final g = generator.generate(p);
        final d = generator.build(p, floors: materialise(g));
        expect(itemsText(d.loot), itemsText(g.loot));
        final f = d.floors.last;
        final k = d.floors.length - 1;
        final ops = <EditOp>[
          for (final r in f.rooms) ...[
            MoveRoom(r.number, 1, 0),
            MoveRoom(r.number, 0, -1),
            if (r.width > 2)
              ResizeRoom(r.number, GridRect(r.x, r.y, r.width - 1, r.height)),
          ],
          SetOpening(
              GridEdge(f.openings.values.first.x, f.openings.values.first.y,
                  f.openings.values.first.vertical),
              DoorType.secret),
          ToggleTrap(f.corridorCells.first),
          EraseCells([f.corridorCells.last]),
          const PaintCorridor([GridPoint(0, 0), GridPoint(5, 0)]),
          SetStairs(GridPoint(f.rooms.last.x, f.rooms.last.y + 1),
              StairsDirection.up),
        ];
        var tried = 0;
        for (final op in ops) {
          final r = applyEdit(d, k, op);
          // Room moves may meet a neighbour; every other op here is valid.
          if (op is! MoveRoom && op is! ResizeRoom) {
            expect(r, isA<EditApplied>(), reason: 'seed $seed $op');
          }
          if (r is! EditApplied) continue;
          tried++;
          expect(itemsText(rebuild(r).loot), itemsText(d.loot),
              reason: 'seed $seed $op');
        }
        expect(tried, greaterThan(4), reason: 'seed $seed');
      }
    });
  });

  group('firstFreeRect', () {
    test('a blank floor gets the top-left corner', () {
      expect(firstFreeRect(DungeonLayout.blank(20, 20), 3, 3),
          const GridRect(0, 0, 3, 3));
    });

    test('keeps a one-square gap from rooms and stays off corridor', () {
      final l = DungeonLayout.fromParts(width: 12, height: 12, rooms: [
        room(1, 0, 0, 4, 4, RoomKind.entrance),
      ], corridors: {
        const GridPoint(5, 0),
      });
      // x 5 is corridor; x 4 would touch room 1. Row 0 from x 6 is free.
      expect(firstFreeRect(l, 3, 3), const GridRect(6, 0, 3, 3));
    });

    test('touches a room when no spot has a gap, null when nothing fits', () {
      final l = DungeonLayout.fromParts(width: 10, height: 10, rooms: [
        room(1, 0, 0, 10, 7, RoomKind.entrance),
      ]);
      expect(firstFreeRect(l, 3, 3), const GridRect(0, 7, 3, 3));
      expect(firstFreeRect(l, 3, 4), isNull);
    });
  });
}

String lootTextOf(Dungeon d) =>
    '${d.loot.score} ${d.loot.gold} ${itemsText(d.loot)}';
