import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

/// A room for [DungeonLayout.fromParts] (its index is set there).
Room room(int number, int x, int y, int w, int h,
        [RoomKind kind = RoomKind.empty]) =>
    Room(index: 0, number: number, x: x, y: y, width: w, height: h, kind: kind);

/// A custom dungeon over [floors], with params sized to match.
Dungeon customDungeon(List<DungeonLayout> floors,
    {DungeonParams params = const DungeonParams()}) {
  return DungeonGenerator().build(
      params.copyWith(
          floors: floors.length,
          gridWidth: floors.first.width,
          gridHeight: floors.first.height),
      floors: floors);
}

/// [r] as an [EditApplied], failing the test if it was refused.
EditApplied applied(EditResult r) {
  if (r is EditRefused) fail('refused: ${r.reason}');
  return r as EditApplied;
}

/// The reason [r] was refused, failing the test if it was applied.
String refusal(EditResult r) {
  if (r is! EditRefused) fail('expected a refusal');
  return r.reason;
}

/// The dungeon an applied edit leads to.
Dungeon rebuild(EditApplied a, {HouseRules? rules}) =>
    DungeonGenerator(rules: rules).build(a.params, floors: a.floors);

/// Applies [op] to [d]'s floor [floor] and rebuilds.
Dungeon edit(Dungeon d, EditOp op, [int floor = 0]) =>
    rebuild(applied(applyEdit(d, floor, op)));

/// Loot items as text, for comparing placements.
List<String> itemsText(LootResult r) => [for (final i in r.items) '$i'];

/// Two-room-and-corridor floor used by the edit tests, on a 20 × 20 grid:
/// - room 1 entrance at (2,2) 4×4, stairs at (3,5);
/// - room 2 ending room at (12,2) 4×4;
/// - room 3 fight at (2,10) 4×4 with a trap at (3,12);
/// - a corridor along row 3 from x 6 to 11 (trap at (8,3)), arch into
///   room 1 at 6,3,v and door into room 2 at 12,3,v;
/// - a corridor down column 3 from y 6 to 9, arches at 3,6,h and 3,10,h.
DungeonLayout baseFloor({
  RoomKind first = RoomKind.entrance,
  RoomKind second = RoomKind.end,
  List<int> numbers = const [1, 2, 3],
  GridPoint? stairsDown,
}) =>
    DungeonLayout.fromParts(
      width: 20,
      height: 20,
      rooms: [
        room(numbers[0], 2, 2, 4, 4, first),
        room(numbers[1], 12, 2, 4, 4, second),
        room(numbers[2], 2, 10, 4, 4, RoomKind.combat),
      ],
      corridors: {
        for (var x = 6; x <= 11; x++) GridPoint(x, 3),
        for (var y = 6; y <= 9; y++) GridPoint(3, y),
      },
      openings: {
        '6,3,v': DoorType.arch,
        '12,3,v': DoorType.door,
        '3,6,h': DoorType.arch,
        '3,10,h': DoorType.arch,
      },
      traps: const [GridPoint(8, 3), GridPoint(3, 12)],
      stairs: const GridPoint(3, 5),
      stairsDown: stairsDown,
    );

/// Every invariant an edited dungeon keeps; [where] labels failures.
void checkInvariants(Dungeon d, String where) {
  final floors = d.floors;
  final last = floors.length - 1;
  expect(d.params.floors, floors.length, reason: where);
  final numbers = <int>{};
  var entrances = 0;
  var ends = 0;
  for (var k = 0; k < floors.length; k++) {
    final f = floors[k];
    final at = '$where floor $k';
    expect(f.width, d.params.gridWidth, reason: at);
    expect(f.height, d.params.gridHeight, reason: at);
    var landings = 0;
    var descents = 0;
    for (var i = 0; i < f.rooms.length; i++) {
      final r = f.rooms[i];
      expect(r.index, i, reason: at);
      expect(r.x >= 0 && r.y >= 0, isTrue, reason: '$at $r');
      expect(r.x + r.width <= f.width && r.y + r.height <= f.height, isTrue,
          reason: '$at $r');
      expect(r.width >= 1 && r.height >= 1, isTrue, reason: '$at $r');
      expect(numbers.add(r.number), isTrue, reason: '$at duplicate $r');
      for (var j = i + 1; j < f.rooms.length; j++) {
        expect(r.rect.overlaps(f.rooms[j].rect), isFalse,
            reason: '$at $r overlaps ${f.rooms[j]}');
      }
      switch (r.kind) {
        case RoomKind.entrance:
          entrances++;
          expect(k, 0, reason: '$at entrance');
        case RoomKind.end:
          ends++;
          expect(k, last, reason: '$at end');
        case RoomKind.landing:
          landings++;
          expect(k, greaterThan(0), reason: '$at landing');
        case RoomKind.descent:
          descents++;
          expect(k, lessThan(last), reason: '$at descent');
        default:
      }
    }
    expect(landings, lessThanOrEqualTo(1), reason: '$at landings');
    expect(descents, lessThanOrEqualTo(1), reason: '$at descents');
    final corridors = f.corridorCells;
    for (var y = 0; y < f.height; y++) {
      for (var x = 0; x < f.width; x++) {
        final holders = [
          for (final r in f.rooms)
            if (r.contains(x, y)) r.index
        ];
        expect(holders.length, lessThanOrEqualTo(1), reason: at);
        final want = holders.isNotEmpty
            ? holders.first
            : corridors.contains(GridPoint(x, y))
                ? DungeonLayout.corridorCell
                : DungeonLayout.rockCell;
        if (f.cellAt(x, y) != want) {
          fail('$at cell ($x,$y) is ${f.cellAt(x, y)}, want $want');
        }
      }
    }
    for (final e in f.openings.entries) {
      final o = e.value;
      final edge = GridEdge(o.x, o.y, o.vertical);
      expect(edge.key, e.key, reason: at);
      expect(f.isDoorEdge(edge), isTrue, reason: '$at opening ${e.key}');
      final after = f.cellAt(o.x, o.y);
      final before = f.cellAt(edge.before.x, edge.before.y);
      expect(o.roomIndex, after >= 0 ? after : before, reason: at);
    }
    final seen = <GridPoint>{};
    for (final t in f.traps) {
      expect(f.isFloor(t.x, t.y), isTrue, reason: '$at trap $t');
      expect(seen.add(t), isTrue, reason: '$at trap $t twice');
    }
    for (final s in [f.stairs, f.stairsDown]) {
      if (s != null) expect(f.isFloor(s.x, s.y), isTrue, reason: '$at $s');
    }
  }
  expect(entrances, lessThanOrEqualTo(1), reason: '$where entrances');
  expect(ends, lessThanOrEqualTo(1), reason: '$where ends');
  for (final item in d.loot.items) {
    expect(d.roomByNumber(item.roomNumber), isNotNull,
        reason: '$where item $item');
  }
  expect(() => checkMap(d), returnsNormally, reason: where);
  final rules = HouseRules.defaults();
  final code = ShareCode.encode(d.params, rules, floors: d.floors);
  final back = ShareCode.parse(code);
  expect(back, isA<ShareCodeContent>(), reason: '$where $code');
  final parsed = (back! as ShareCodeContent).floors!;
  expect(parsed, hasLength(floors.length), reason: where);
  for (var k = 0; k < floors.length; k++) {
    expect(parsed[k].sameAs(floors[k]), isTrue,
        reason: '$where share code floor $k');
  }
}
