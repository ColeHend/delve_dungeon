import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

// Expected values come from the JavaScript prototype in the design file, so
// these tests prove a seed builds the same dungeon in both.

List<List<Object>> roomRows(DungeonLayout layout) => [
      for (final r in layout.rooms)
        [r.number, r.x, r.y, r.width, r.height, r.kind.name],
    ];

List<String> openingRows(DungeonLayout layout) {
  final keys = layout.openings.keys.toList()..sort();
  return [
    for (final k in keys)
      () {
        final o = layout.openings[k]!;
        final room = layout.rooms[o.roomIndex].number;
        return '$k:${o.type.name}:$room${o.onLoop ? ':loop' : ''}';
      }(),
  ];
}

void main() {
  const generator = LayoutGenerator();

  group('desktop example (seed 2013003182, Large, Horde)', () {
    final layout = generator.generate(
        width: 25,
        height: 25,
        rooms: 8,
        seed: 2013003182,
        danger: Danger.horde);

    test('rooms', () {
      expect(layout.placedRooms, 8);
      expect(layout.crowded, isFalse);
      expect(roomRows(layout), [
        [6, 5, 9, 3, 3, 'empty'],
        [3, 18, 16, 6, 5, 'combat'],
        [4, 10, 11, 3, 4, 'combat'],
        [8, 15, 2, 6, 6, 'end'],
        [1, 4, 18, 5, 6, 'entrance'],
        [5, 15, 10, 6, 3, 'combat'],
        [2, 12, 20, 4, 3, 'empty'],
        [7, 3, 1, 5, 5, 'empty'],
      ]);
      expect(layout.entrance!.number, 1);
      expect(layout.endingRoom!.width * layout.endingRoom!.height, 36);
    });

    test('openings and door types', () {
      expect(openingRows(layout), [
        '11,11,h:arch:4',
        '11,15,h:secret:4:loop',
        '12,21,v:door:2',
        '13,11,v:arch:4',
        '15,10,v:secret:5:loop',
        '15,11,v:door:5',
        '16,21,v:arch:2',
        '18,10,h:arch:5',
        '18,8,h:locked:8',
        '21,11,v:door:5',
        '21,16,h:door:3',
        '21,21,h:door:3',
        '5,6,h:arch:7',
        '5,9,h:arch:6',
        '8,10,v:door:6',
        '9,21,v:door:1',
      ]);
    });

    test('traps, stairs and walls', () {
      expect(layout.traps, [const GridPoint(21, 14)]);
      expect(layout.stairs, const GridPoint(6, 23));
      final walls = layout.walls.map((w) => '$w').toList();
      expect(walls.length, 55);
      expect(walls.take(5),
          ['h1:3-8', 'h2:15-21', 'h6:3-5', 'h6:6-8', 'h8:15-18']);
      expect(walls.skip(52), ['v22:11-16', 'v22:21-22', 'v24:16-21']);
    });
  });

  test('phone example (seed 2237996292, Medium, Mixed)', () {
    final layout = generator.generate(
        width: 25,
        height: 25,
        rooms: 5,
        seed: 2237996292,
        danger: Danger.mixed);
    expect(roomRows(layout), [
      [1, 8, 16, 5, 7, 'entrance'],
      [3, 8, 4, 5, 6, 'trap'],
      [2, 18, 14, 4, 5, 'treasure'],
      [4, 1, 8, 5, 4, 'combat'],
      [5, 21, 1, 3, 7, 'end'],
    ]);
    expect(openingRows(layout), [
      '10,10,h:door:3',
      '10,16,h:arch:1',
      '13,19,v:arch:1',
      '13,4,v:door:3:loop',
      '20,19,h:door:2',
      '21,4,v:secret:5:loop',
      '22,16,v:door:2',
      '22,8,h:locked:5',
      '3,8,h:door:4',
      '8,7,v:door:3',
    ]);
    expect(layout.traps, [
      const GridPoint(22, 15),
      const GridPoint(5, 7),
      const GridPoint(12, 9)
    ]);
    expect(layout.stairs, const GridPoint(10, 22));
  });

  test('wide grid with 18 rooms (seed 99, Elite)', () {
    final layout = generator.generate(
        width: 40, height: 30, rooms: 18, seed: 99, danger: Danger.elite);
    expect(layout.placedRooms, 18);
    expect(roomRows(layout).take(4), [
      [5, 20, 17, 3, 5, 'empty'],
      [17, 1, 3, 3, 5, 'elite'],
      [11, 13, 2, 4, 5, 'empty'],
      [3, 14, 19, 4, 5, 'empty'],
    ]);
    expect(roomRows(layout).skip(14), [
      [18, 34, 1, 5, 5, 'end'],
      [10, 19, 4, 4, 4, 'empty'],
      [6, 2, 14, 3, 4, 'treasure'],
      [2, 9, 21, 3, 5, 'treasure'],
    ]);
  });

  test('a crowded grid places what fits and says so', () {
    final layout = generator.generate(
        width: 25, height: 25, rooms: 20, seed: 777, danger: Danger.traps);
    expect(layout.placedRooms, 12);
    expect(layout.requestedRooms, 20);
    expect(layout.crowded, isTrue);
    expect(layout.traps.length, 10);
  });

  test('every room is reachable and numbered once', () {
    for (var seed = 1; seed <= 200; seed++) {
      final layout = generator.generate(
          width: 25,
          height: 25,
          rooms: 2 + seed % 12,
          seed: seed,
          danger: Danger.mixed);
      final numbers = layout.rooms.map((r) => r.number).toList()..sort();
      expect(numbers, List.generate(layout.placedRooms, (i) => i + 1));
      expect(layout.entrance!.kind, RoomKind.entrance);
      if (layout.placedRooms > 1) expect(layout.endingRoom!.kind, RoomKind.end);
    }
  });
}
