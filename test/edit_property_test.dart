import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// Seeded random edit sequences: whatever is applied or refused, the map
// keeps every invariant, builds, checks and survives a share code.

const _seeds = 40;
const _steps = 60;

void main() {
  test('$_seeds seeds × $_steps random edits keep every invariant', () {
    final generator = DungeonGenerator();
    final counts = <String, int>{};
    var appliedCount = 0;
    for (var seed = 1; seed <= _seeds; seed++) {
      final r = Mulberry32(seed * 2654435761);
      int pick(int lo, int hi) => r.nextInt(lo, hi);
      bool chance(double p) => r.next() < p;

      final width = pick(14, 30);
      final height = pick(14, 30);
      Dungeon d;
      if (seed % 4 == 0) {
        d = customDungeon([DungeonLayout.blank(width, height)],
            params: DungeonParams(seed: seed));
      } else {
        d = generator.generate(DungeonParams(
          seed: seed * 7919,
          floors: 1 + seed % 3,
          rooms: pick(2, 8),
          gridWidth: width,
          gridHeight: height,
          danger: Danger.values[seed % Danger.values.length],
        ));
      }
      checkInvariants(d, 'seed $seed start');

      for (var step = 0; step < _steps; step++) {
        final floor =
            chance(0.03) ? d.floors.length : pick(0, d.floors.length - 1);
        final f = d.floors[floor.clamp(0, d.floors.length - 1)];
        final w = f.width;
        final h = f.height;
        GridPoint anyCell() => GridPoint(pick(-1, w), pick(-1, h));
        GridPoint floorCell() {
          final cells = [
            ...f.corridorCells,
            for (final room in f.rooms)
              GridPoint(room.x + pick(0, room.width - 1),
                  room.y + pick(0, room.height - 1)),
          ];
          if (cells.isEmpty || chance(0.15)) return anyCell();
          return cells[pick(0, cells.length - 1)];
        }

        int roomNumber() {
          if (f.rooms.isEmpty || chance(0.05)) return pick(1, 200);
          return f.rooms[pick(0, f.rooms.length - 1)].number;
        }

        RoomKind anyKind() =>
            RoomKind.values[pick(0, RoomKind.values.length - 1)];
        DoorType? anyDoor() => chance(0.2) ? null : DoorType.values[pick(0, 3)];

        GridEdge edge() {
          if (f.openings.isNotEmpty && chance(0.4)) {
            final o =
                f.openings.values.elementAt(pick(0, f.openings.length - 1));
            return GridEdge(o.x, o.y, o.vertical);
          }
          if (f.rooms.isEmpty || chance(0.2)) {
            return GridEdge(pick(0, w), pick(0, h), chance(0.5));
          }
          final room = f.rooms[pick(0, f.rooms.length - 1)];
          return switch (pick(0, 3)) {
            0 => GridEdge(room.x + pick(0, room.width - 1), room.y, false),
            1 => GridEdge(
                room.x + pick(0, room.width - 1), room.y + room.height, false),
            2 => GridEdge(room.x, room.y + pick(0, room.height - 1), true),
            _ => GridEdge(
                room.x + room.width, room.y + pick(0, room.height - 1), true),
          };
        }

        final EditOp op;
        switch (pick(0, 17)) {
          case 0:
          case 1:
          case 2:
            op = AddRoom(
                GridRect(
                    pick(-1, w - 2), pick(-1, h - 2), pick(1, 7), pick(1, 7)),
                kind: chance(0.3) ? anyKind() : null);
          case 3:
            op = MoveRoom(roomNumber(), pick(-3, 3), pick(-3, 3));
          case 4:
            final n = roomNumber();
            final room = f.roomByNumberOrNull(n);
            op = ResizeRoom(
                n,
                room == null
                    ? GridRect(pick(0, w), pick(0, h), pick(1, 6), pick(1, 6))
                    : GridRect(room.x + pick(-2, 2), room.y + pick(-2, 2),
                        room.width + pick(-2, 2), room.height + pick(-2, 2)));
          case 5:
            op = DeleteRoom(roomNumber());
          case 6:
            op = SetRoomKind(roomNumber(), anyKind());
          case 7:
          case 8:
            op = PaintCorridor([
              for (var i = pick(0, 4); i >= 0; i--)
                chance(0.5) ? floorCell() : anyCell(),
            ]);
          case 9:
            final start = floorCell();
            op = EraseCells([
              for (var i = pick(0, 5); i >= 0; i--)
                GridPoint(start.x + pick(-1, 1), start.y + pick(-1, 1)),
            ]);
          case 10:
            op = SetOpening(edge(), anyDoor());
          case 11:
            op = ToggleTrap(floorCell());
          case 12:
            op = SetStairs(floorCell(),
                chance(0.5) ? StairsDirection.up : StairsDirection.down);
          case 13:
            op = RemoveStairs(
                chance(0.5) ? StairsDirection.up : StairsDirection.down);
          case 14:
            op = ResizeGrid(w + pick(-6, 6), h + pick(-6, 6));
          case 15:
            op = chance(0.6)
                ? AddFloor(blank: chance(0.5))
                : const RemoveFloor();
          default:
            op = const Renumber();
        }

        final where = 'seed $seed step $step ${op.runtimeType} floor $floor';
        final result = applyEdit(d, floor, op);
        final key = '${op.runtimeType} ${result is EditApplied ? 'ok' : 'no'}';
        counts[key] = (counts[key] ?? 0) + 1;
        if (result is EditApplied) {
          appliedCount++;
          final before = d;
          d = generator.build(result.params, floors: result.floors);
          expect(d.custom, isTrue, reason: where);
          if (op is Renumber) {
            for (final e in result.renumbered.entries) {
              expect(before.roomByNumber(e.key), isNotNull, reason: where);
              expect(d.roomByNumber(e.value), isNotNull, reason: where);
            }
          }
          if (op is AddRoom) {
            expect(d.roomByNumber(result.addedRoom!), isNotNull, reason: where);
          }
          for (final n in result.removedRooms) {
            expect(d.roomByNumber(n), isNull, reason: where);
          }
        } else {
          expect((result as EditRefused).reason, isNotEmpty, reason: where);
        }
        checkInvariants(d, where);
      }
    }
    // Every op type got through somewhere.
    for (final type in [
      'AddRoom',
      'MoveRoom',
      'ResizeRoom',
      'DeleteRoom',
      'SetRoomKind',
      'PaintCorridor',
      'EraseCells',
      'SetOpening',
      'ToggleTrap',
      'SetStairs',
      'RemoveStairs',
      'ResizeGrid',
      'AddFloor',
      'RemoveFloor',
      'Renumber',
    ]) {
      expect(counts['$type ok'] ?? 0, greaterThan(0), reason: '$type $counts');
    }
    expect(appliedCount, greaterThan(_seeds * _steps ~/ 3), reason: '$counts');
  });
}
