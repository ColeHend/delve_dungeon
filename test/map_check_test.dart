import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// checkMap: soft warnings about a map, floor by floor.

List<String> messages(Dungeon d) => [for (final i in checkMap(d)) i.message];

void main() {
  final generator = DungeonGenerator();

  test('a tidy custom map has no issues', () {
    expect(checkMap(customDungeon([baseFloor()])), isEmpty);
  });

  test('blank maps have nothing to warn about but missing stairs', () {
    expect(checkMap(customDungeon([DungeonLayout.blank(20, 20)])), isEmpty);
    final two = customDungeon(
        [DungeonLayout.blank(20, 20), DungeonLayout.blank(20, 20)]);
    expect(messages(two), ['Floor 1 has no stairs down']);
  });

  test('one floor: unreachable rooms, no entrance, no ending', () {
    final d = edit(
        customDungeon([baseFloor()]), const AddRoom(GridRect(12, 12, 3, 3)));
    final issues = checkMap(d);
    expect(issues, hasLength(1));
    expect(issues.single.kind, MapIssueKind.unreachable);
    expect(issues.single.roomNumber, 4);
    expect(issues.single.floor, 0);
    expect(issues.single.message, "Room 4 can't be reached from the entrance");

    final none = customDungeon(
        [baseFloor(first: RoomKind.combat, second: RoomKind.combat)]);
    expect(messages(none), ['No entrance', 'No ending room']);
    expect([for (final i in checkMap(none)) i.kind],
        [MapIssueKind.noEntrance, MapIssueKind.noEnding]);
  });

  test('a lone room on the deepest floor is its own ending', () {
    final lone = customDungeon([
      DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [room(1, 2, 2, 3, 3, RoomKind.entrance)],
          stairs: const GridPoint(3, 4)),
    ]);
    expect(checkMap(lone), isEmpty);
    expect(
        checkMap(generator.generate(const DungeonParams(rooms: 1))), isEmpty);
    final pair = edit(lone, const AddRoom(GridRect(10, 10, 3, 3)));
    expect(messages(pair), contains('No ending room'));
  });

  test('several floors name the floor', () {
    // Floor 2 has a landing but no stairs up, an unreachable room and no
    // ending room; floor 1 has no stairs down.
    final d = customDungeon([
      baseFloor(second: RoomKind.descent),
      DungeonLayout.fromParts(width: 20, height: 20, rooms: [
        room(4, 2, 2, 3, 3, RoomKind.landing),
        room(9, 10, 10, 3, 3),
      ]),
    ]);
    final issues = checkMap(d);
    expect([
      for (final i in issues) i.message
    ], [
      'Floor 1 has no stairs down',
      "Floor 2: room 9 can't be reached from the landing",
      'No ending room',
      'Floor 2 has no stairs up',
    ]);
    expect([for (final i in issues) i.floor], [0, 1, 1, 1]);
    expect([
      for (final i in issues) i.kind
    ], [
      MapIssueKind.noStairsDown,
      MapIssueKind.unreachable,
      MapIssueKind.noEnding,
      MapIssueKind.noStairsUp,
    ]);
    expect(issues[1].roomNumber, 9);
  });

  test('unreachable rooms on the top floor of several', () {
    final d = edit(edit(customDungeon([baseFloor()]), const AddFloor()),
        const AddRoom(GridRect(12, 12, 3, 3)));
    expect(
        messages(d).first,
        "Floor 1: room ${d.layout.rooms.last.number} "
        "can't be reached from the entrance");
  });

  test('a crowded generated floor', () {
    const p = DungeonParams(rooms: 30, gridWidth: 10, gridHeight: 10);
    final one = generator.generate(p);
    final n = one.layout.placedRooms;
    expect(messages(one), ['Only $n of 30 rooms fit']);
    expect(checkMap(one).single.kind, MapIssueKind.crowded);
    final two = generator.generate(p.copyWith(floors: 2));
    expect(messages(two), [
      'Floor 1: only ${two.floors[0].placedRooms} of 30 rooms fit',
      'Floor 2: only ${two.floors[1].placedRooms} of 30 rooms fit',
    ]);
    // Materialised (custom) floors are never crowded.
    expect(checkMap(edit(two, const Renumber())), isEmpty);
  });

  test('generated dungeons only ever warn about crowding', () {
    for (var seed = 1; seed <= 150; seed++) {
      for (var floors = 1; floors <= 3; floors++) {
        final p = DungeonParams(
          seed: seed * 104729,
          floors: floors,
          rooms: 1 + seed % 14,
          gridWidth: 15 + seed % 30,
          gridHeight: 15 + (seed * 7) % 30,
          danger: Danger.values[seed % Danger.values.length],
        );
        final d = generator.generate(p);
        final issues = checkMap(d);
        expect(issues.where((i) => i.kind != MapIssueKind.crowded), isEmpty,
            reason: '$p seed $seed floors $floors: $issues');
      }
    }
  });
}
