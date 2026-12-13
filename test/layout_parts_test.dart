import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// DungeonLayout.fromParts, blank, corridorCells, sameAs and materialise.

/// What a cell holds, by room number rather than index.
String cellName(DungeonLayout l, int x, int y) {
  final v = l.cellAt(x, y);
  if (v == DungeonLayout.rockCell) return '#';
  if (v == DungeonLayout.corridorCell) return '.';
  return 'r${l.rooms[v].number}';
}

void main() {
  group('fromParts', () {
    test('rasterises rooms over corridors', () {
      final l = DungeonLayout.fromParts(
        width: 12,
        height: 10,
        rooms: [room(1, 1, 1, 3, 3, RoomKind.entrance), room(2, 6, 1, 3, 3)],
        corridors: {
          for (var x = 2; x <= 7; x++) GridPoint(x, 2),
        },
      );
      expect(l.cellAt(0, 0), DungeonLayout.rockCell);
      expect(l.cellAt(2, 2), 0, reason: 'corridor under room 1 is absorbed');
      expect(l.cellAt(4, 2), DungeonLayout.corridorCell);
      expect(l.cellAt(5, 2), DungeonLayout.corridorCell);
      expect(l.cellAt(7, 2), 1);
      expect(l.corridorCells, {const GridPoint(4, 2), const GridPoint(5, 2)});
      expect(l.requestedRooms, 2);
      expect(l.crowded, isFalse);
      expect(l.stairs, isNull);
      expect(l.stairsDown, isNull);
    });

    test('corridorCells run in row-major order', () {
      final l = DungeonLayout.fromParts(
        width: 10,
        height: 10,
        rooms: const [],
        corridors: {
          const GridPoint(5, 5),
          const GridPoint(1, 7),
          const GridPoint(3, 1),
          const GridPoint(0, 5),
        },
      );
      expect(l.corridorCells.toList(), const [
        GridPoint(3, 1),
        GridPoint(0, 5),
        GridPoint(5, 5),
        GridPoint(1, 7),
      ]);
    });

    test('re-indexes rooms by position, keeping numbers and kinds', () {
      final l = DungeonLayout.fromParts(
        width: 20,
        height: 20,
        rooms: [
          const Room(
              index: 7,
              number: 9,
              x: 1,
              y: 1,
              width: 2,
              height: 2,
              kind: RoomKind.treasure),
          room(4, 5, 5, 3, 3, RoomKind.entrance),
        ],
      );
      expect([for (final r in l.rooms) r.index], [0, 1]);
      expect([for (final r in l.rooms) r.number], [9, 4]);
      expect([for (final r in l.rooms) r.kind],
          [RoomKind.treasure, RoomKind.entrance]);
      expect(l.cellAt(1, 1), 0);
      expect(l.cellAt(6, 6), 1);
      expect(l.roomByNumber(4).index, 1);
    });

    test('keeps openings only between two different walkable regions', () {
      // Room 1 at x 2..4, room 2 touching it at x 5..7, a corridor row 6
      // below room 1 and running on at x 8..9 on row 3.
      final l = DungeonLayout.fromParts(
        width: 12,
        height: 10,
        rooms: [room(1, 2, 2, 3, 3), room(2, 5, 2, 3, 3)],
        corridors: {
          const GridPoint(3, 5),
          const GridPoint(3, 6),
          const GridPoint(8, 3),
          const GridPoint(9, 3),
        },
        openings: {
          '3,5,h': DoorType.door, // room 1 / corridor: kept
          '5,3,v': DoorType.locked, // room 1 / room 2: kept
          '8,3,v': DoorType.secret, // room 2 / corridor: kept
          '3,6,h': DoorType.arch, // corridor / corridor: dropped
          '9,3,v': DoorType.arch, // corridor / corridor: dropped
          '2,2,v': DoorType.arch, // rock / room: dropped
          '0,0,v': DoorType.arch, // grid border: dropped
          '12,3,v': DoorType.arch, // past the right border: dropped
          '3,3,v': DoorType.arch, // inside room 1: dropped
          '4,0,h': DoorType.arch, // rock / rock: dropped
          'nonsense': DoorType.arch,
        },
      );
      expect(l.openings.keys.toSet(), {'3,5,h', '5,3,v', '8,3,v'});
      expect(l.openings['3,5,h']!.roomIndex, 0);
      expect(l.openings['5,3,v']!.roomIndex, 1, reason: 'right-hand room');
      expect(l.openings['8,3,v']!.roomIndex, 1, reason: 'the room side');
      expect(l.openings['5,3,v']!.type, DoorType.locked);
      expect(l.openings.values.every((o) => !o.onLoop), isTrue);
      expect(l.openings['5,3,v']!.sideOf(l.rooms[1]), Side.west);
      expect(l.openings['5,3,v']!.sideOf(l.rooms[0]), Side.east);
      // An opening between two rooms draws no wall; without one there is.
      final walls = l.walls.where((w) => !w.horizontal && w.at == 5);
      expect(walls.any((w) => w.from <= 3 && w.to > 3), isFalse);
      expect(walls.any((w) => w.from <= 2 && w.to > 2), isTrue);
    });

    test('drops traps and stairs off the floor, and repeated traps', () {
      final l = DungeonLayout.fromParts(
        width: 10,
        height: 10,
        rooms: [room(1, 2, 2, 3, 3)],
        corridors: {const GridPoint(5, 3)},
        traps: const [
          GridPoint(5, 3),
          GridPoint(0, 0),
          GridPoint(3, 3),
          GridPoint(5, 3),
          GridPoint(40, 3),
        ],
        stairs: const GridPoint(0, 9),
        stairsDown: const GridPoint(2, 2),
      );
      expect(l.traps, const [GridPoint(5, 3), GridPoint(3, 3)]);
      expect(l.stairs, isNull);
      expect(l.stairsDown, const GridPoint(2, 2));
    });

    test('asserts on overlapping, off-grid and repeated rooms', () {
      expect(
          () => DungeonLayout.fromParts(
              width: 10,
              height: 10,
              rooms: [room(1, 1, 1, 3, 3), room(2, 3, 3, 3, 3)]),
          throwsA(isA<AssertionError>()));
      expect(
          () => DungeonLayout.fromParts(
              width: 10, height: 10, rooms: [room(1, 8, 1, 3, 3)]),
          throwsA(isA<AssertionError>()));
      expect(
          () => DungeonLayout.fromParts(
              width: 10,
              height: 10,
              rooms: [room(1, 1, 1, 2, 2), room(1, 5, 5, 2, 2)]),
          throwsA(isA<AssertionError>()));
      // Touching is fine.
      expect(
          DungeonLayout.fromParts(
              width: 10,
              height: 10,
              rooms: [room(1, 1, 1, 2, 2), room(2, 3, 1, 2, 2)]).rooms,
          hasLength(2));
    });

    test('blank', () {
      final l = DungeonLayout.blank(15, 12);
      expect(l.width, 15);
      expect(l.height, 12);
      expect(l.rooms, isEmpty);
      expect(l.corridorCells, isEmpty);
      expect(l.openings, isEmpty);
      expect(l.traps, isEmpty);
      expect(l.stairs, isNull);
      expect(l.stairsDown, isNull);
      expect(l.crowded, isFalse);
      expect(l.entrance, isNull);
      expect(l.arrivalRoom, isNull);
      expect(l.walls, isEmpty);
    });

    test('arrivalRoom is the entrance or landing, else the lowest number', () {
      expect(baseFloor().arrivalRoom!.number, 1);
      expect(
          baseFloor(first: RoomKind.combat, numbers: [7, 5, 6])
              .arrivalRoom!
              .number,
          5);
      final landing = DungeonLayout.fromParts(
          width: 10,
          height: 10,
          rooms: [room(3, 1, 1, 2, 2), room(9, 5, 5, 2, 2, RoomKind.landing)]);
      expect(landing.arrivalRoom!.number, 9);
    });

    test('roomDistancesFrom walks floor cells and openings', () {
      final l = baseFloor();
      final d = l.roomDistancesFrom(l.rooms[0]);
      expect(d[0], 0);
      // From room 1's cell (5,3) across six corridor cells into room 2.
      expect(d[1], 7);
      expect(d[2], 5);
      // A wall without an opening blocks the way.
      final shut = DungeonLayout.fromParts(
        width: 20,
        height: 20,
        rooms: [for (final r in l.rooms) r],
        corridors: l.corridorCells,
        openings: {'6,3,v': DoorType.secret, '3,6,h': DoorType.arch},
      );
      final s = shut.roomDistancesFrom(shut.rooms[0]);
      expect(s[1], isNull, reason: 'no opening into room 2');
      expect(s[2], isNull, reason: 'no opening into room 3');
      // Secret doors still let the party through.
      final secret = DungeonLayout.fromParts(
        width: 20,
        height: 20,
        rooms: [for (final r in l.rooms) r],
        corridors: l.corridorCells,
        openings: {'6,3,v': DoorType.secret, '12,3,v': DoorType.secret},
      );
      expect(secret.roomDistancesFrom(secret.rooms[0])[1], 7);
    });
  });

  group('sameAs', () {
    test('equal parts are the same, whatever the trap order', () {
      final a = baseFloor();
      final b = DungeonLayout.fromParts(
        width: 20,
        height: 20,
        rooms: [...a.rooms],
        corridors: a.corridorCells,
        openings: {for (final o in a.openings.values) o.key: o.type},
        traps: a.traps.reversed.toList(),
        stairs: a.stairs,
      );
      expect(a.sameAs(b), isTrue);
      expect(b.sameAs(a), isTrue);
      expect(identical(a, b), isFalse);
      expect(a == b, isFalse, reason: 'layouts keep identity equality');
    });

    test('any difference counts', () {
      final a = baseFloor();
      expect(a.sameAs(baseFloor(second: RoomKind.combat)), isFalse);
      expect(a.sameAs(baseFloor(numbers: [1, 2, 4])), isFalse);
      expect(a.sameAs(baseFloor(stairsDown: const GridPoint(13, 3))), isFalse);
      DungeonLayout variant(
              {Map<String, DoorType>? openings,
              List<GridPoint>? traps,
              GridPoint? stairs,
              Set<GridPoint>? corridors,
              int width = 20}) =>
          DungeonLayout.fromParts(
            width: width,
            height: 20,
            rooms: [...a.rooms],
            corridors: corridors ?? a.corridorCells,
            openings:
                openings ?? {for (final o in a.openings.values) o.key: o.type},
            traps: traps ?? a.traps,
            stairs: stairs ?? a.stairs,
          );
      expect(a.sameAs(variant()), isTrue);
      expect(
          a.sameAs(variant(openings: {
            for (final o in a.openings.values)
              o.key: o.key == '12,3,v' ? DoorType.locked : o.type,
          })),
          isFalse);
      expect(a.sameAs(variant(openings: {'6,3,v': DoorType.arch})), isFalse);
      expect(a.sameAs(variant(traps: const [GridPoint(8, 3)])), isFalse);
      expect(a.sameAs(variant(stairs: const GridPoint(4, 4))), isFalse);
      expect(
          a.sameAs(variant(
              corridors: {...a.corridorCells, const GridPoint(10, 10)})),
          isFalse);
      expect(a.sameAs(variant(width: 21)), isFalse);
      // Same rooms in another order are different indices.
      final swapped = DungeonLayout.fromParts(
          width: 20, height: 20, rooms: [a.rooms[1], a.rooms[0], a.rooms[2]]);
      final plain = DungeonLayout.fromParts(
          width: 20, height: 20, rooms: [a.rooms[0], a.rooms[1], a.rooms[2]]);
      expect(plain.sameAs(swapped), isFalse);
    });
  });

  group('materialise', () {
    final generator = DungeonGenerator();

    test('keeps every floor\'s content and every item in place', () {
      for (var seed = 1; seed <= 100; seed++) {
        for (var floors = 1; floors <= 3; floors++) {
          final p = DungeonParams(
              seed: seed,
              floors: floors,
              rooms: 3 + seed % 7,
              danger: Danger.values[seed % Danger.values.length]);
          final g = generator.generate(p);
          final m = materialise(g);
          final where = 'seed $seed floors $floors';
          expect(m, hasLength(floors), reason: where);
          for (var k = 0; k < floors; k++) {
            final a = g.floors[k];
            final b = m[k];
            final at = '$where floor $k';
            expect([
              for (final r in b.rooms)
                [r.number, r.x, r.y, r.width, r.height, r.kind]
            ], [
              for (final r in a.roomsByNumber)
                [r.number, r.x, r.y, r.width, r.height, r.kind]
            ], reason: at);
            expect([
              for (final r in b.rooms) r.index
            ], List.generate(b.rooms.length, (i) => i), reason: at);
            for (var y = 0; y < a.height; y++) {
              for (var x = 0; x < a.width; x++) {
                if (cellName(a, x, y) != cellName(b, x, y)) {
                  fail('$at cell ($x,$y)');
                }
              }
            }
            expect({
              for (final o in b.openings.values) o.key: o.type
            }, {
              for (final o in a.openings.values) o.key: o.type
            }, reason: at);
            for (final o in b.openings.values) {
              expect(b.rooms[o.roomIndex].number,
                  a.rooms[a.openings[o.key]!.roomIndex].number,
                  reason: at);
            }
            expect(b.traps, a.traps, reason: at);
            expect(b.stairs, a.stairs, reason: at);
            expect(b.stairsDown, a.stairsDown, reason: at);
            expect(b.corridorCells, a.corridorCells, reason: at);
          }
          final custom = generator.build(p, floors: m);
          expect(itemsText(custom.loot), itemsText(g.loot), reason: where);
          expect(custom.loot.score, g.loot.score, reason: where);
          expect(custom.loot.gold, g.loot.gold, reason: where);
          expect(custom.finalRoom!.number, g.finalRoom!.number, reason: where);
          expect(custom.name, g.name, reason: where);
        }
      }
    });

    test('a custom dungeon\'s floors come back as they are', () {
      final d = customDungeon([baseFloor()]);
      expect(materialise(d), same(d.floors));
    });

    test('custom loot follows list order, generated loot number order', () {
      // The same rooms in two list orders: a generated dungeon would place
      // by number either way; a custom one goes down the list.
      final rooms = [
        room(1, 1, 1, 2, 2, RoomKind.entrance),
        for (var i = 0; i < 6; i++) room(2 + i, 4 + i * 3, 6, 2, 2),
        room(8, 1, 15, 2, 2, RoomKind.end),
      ];
      DungeonLayout floorOf(List<Room> rs) =>
          DungeonLayout.fromParts(width: 30, height: 20, rooms: rs);
      const p = DungeonParams(seed: 5, size: DungeonSize.gargantuan);
      final forward = customDungeon([floorOf(rooms)], params: p);
      final backward =
          customDungeon([floorOf(rooms.reversed.toList())], params: p);
      final a = itemsText(forward.loot);
      final b = itemsText(backward.loot);
      expect(a, isNot(b));
      // Same rolls, the room cycle walked in reverse list order.
      expect(forward.loot.score, backward.loot.score);
      expect(forward.loot.items.length, backward.loot.items.length);
    });
  });
}
