import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = HouseRules.defaults();
  final generator = DungeonGenerator();

  test('Dungeon.meta appends grid to summary', () {
    final d = generator.generate(const DungeonParams());
    expect(d.meta, '${d.summary} · 25×25 (125×125 ft)');
    expect(d.meta, startsWith('CR 6 · Large · '));
  });

  test('showsBossMarker needs a boss and no dead end', () {
    expect(const DungeonParams().showsBossMarker, isTrue);
    expect(const DungeonParams(deadEnd: true).showsBossMarker, isFalse);
    expect(const DungeonParams(boss: false).showsBossMarker, isFalse);
    expect(const DungeonParams(deadEnd: true).bossApplies, isTrue);
  });

  test('grid clamp', () {
    expect(DungeonParams.clampGrid(5), 10);
    expect(DungeonParams.clampGrid(99), 60);
    expect(DungeonParams.clampGrid(30), 30);
    final p = DungeonParams.fromJson({'gridWidth': 200, 'gridHeight': 1});
    expect([p.gridWidth, p.gridHeight], [60, 10]);
  });

  test('params equality and hashCode', () {
    const a = DungeonParams();
    expect(a, const DungeonParams());
    expect(a.hashCode, const DungeonParams().hashCode);
    final variants = [
      a.copyWith(cr: 7),
      a.copyWith(size: DungeonSize.huge),
      a.copyWith(rooms: 9),
      a.copyWith(danger: Danger.values.last),
      a.copyWith(boss: false),
      a.copyWith(noCombat: true),
      a.copyWith(deadEnd: true),
      a.copyWith(gridWidth: 26),
      a.copyWith(gridHeight: 26),
      a.copyWith(seed: 1),
      a.copyWith(lootNonce: 1),
    ];
    for (final v in variants) {
      expect(v, isNot(a));
    }
  });

  test('score ladder', () {
    final l = rules.scoreLadder();
    expect([for (final b in l) '${b.min}-${b.max}'],
        ['2-8', '9-14', '15-20', '21-27', '28-32']);
    expect(l.first.rarity, Rarity.common);
    expect(l.last.rarity, Rarity.legendary);
    expect(l[0].width, 7);
    expect(rules.scoreLadder(ceiling: 40).last.max, 40);
    expect(rules.ladderPosition(9), closeTo(0.2419, 0.0001));
    expect(rules.ladderPosition(-5), closeTo(0.5 / 31, 1e-9));
    expect(rules.ladderPosition(99), closeTo(30.5 / 31, 1e-9));

    // Rules mid-edit: no bands, or bands that collide or pass the ceiling.
    final empty = rules.copyWith(scoreBands: const []);
    expect(empty.scoreLadder(), isEmpty);
    expect(empty.ladderPosition(9), 0);
    final odd = rules.copyWith(scoreBands: const [
      ScoreBand(2, Rarity.common),
      ScoreBand(9, Rarity.uncommon),
      ScoreBand(9, Rarity.rare),
      ScoreBand(40, Rarity.legendary),
    ]);
    expect(odd.scoreLadder().every((b) => b.width >= 1), isTrue);
  });

  test('open cap label', () {
    expect(rules.capRuleLabelOrOpen(3), 'CR 1–4');
    expect(rules.capRuleLabelOrOpen(7), 'CR 5–10');
    expect(rules.capRuleLabelOrOpen(11), 'CR 11+');
    expect(rules.capRuleLabel(20), isNull);
  });

  test('Side labels', () {
    expect([for (final s in Side.values) s.label],
        ['north', 'east', 'south', 'west']);
  });

  test('sideOf on hand-built opening', () {
    const room = Room(
        index: 0,
        number: 1,
        x: 5,
        y: 5,
        width: 3,
        height: 2,
        kind: RoomKind.entrance);
    Opening o(int x, int y, bool v) => Opening(
        x: x,
        y: y,
        vertical: v,
        roomIndex: 0,
        onLoop: false,
        type: DoorType.door);
    expect(o(5, 5, true).sideOf(room), Side.west);
    expect(o(8, 5, true).sideOf(room), Side.east);
    expect(o(6, 5, false).sideOf(room), Side.north);
    expect(o(6, 7, false).sideOf(room), Side.south);
  });

  test('openingsFor and sideOf on generated dungeons', () {
    final seen = <Side>{};
    for (var seed = 1; seed < 40 && seen.length < 4; seed++) {
      final layout = generator.generate(DungeonParams(seed: seed)).layout;
      for (final room in layout.rooms) {
        final ops = layout.openingsFor(room);
        for (final o in ops) {
          final side = o.sideOf(room);
          seen.add(side);
          // The cell just inside the wall belongs to the room.
          final (ix, iy) = switch (side) {
            Side.west => (o.x, o.y),
            Side.east => (o.x - 1, o.y),
            Side.north => (o.x, o.y),
            Side.south => (o.x, o.y - 1),
          };
          expect(room.contains(ix, iy), isTrue, reason: '$room $side');
        }
        expect(
            ops.where((o) => o.roomIndex == room.index).length,
            layout.openings.values
                .where((o) => o.roomIndex == room.index)
                .length);
      }
    }
    expect(seen, Side.values.toSet());
  });

  test('previewLoot matches generate', () {
    const p = DungeonParams(cr: 8, rooms: 6, size: DungeonSize.medium);
    final d = generator.generate(p);
    expect(d.layout.placedRooms, 6);
    final l = generator.previewLoot(p);
    expect(l.score, d.loot.score);
    expect(l.topRarity, d.loot.topRarity);
    expect(l.gold, d.loot.gold);
  });
}
