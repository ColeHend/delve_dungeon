import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = HouseRules.defaults();

  test('score bands', () {
    expect(rules.rarityForScore(2), Rarity.common);
    expect(rules.rarityForScore(8), Rarity.common);
    expect(rules.rarityForScore(9), Rarity.uncommon);
    expect(rules.rarityForScore(14), Rarity.uncommon);
    expect(rules.rarityForScore(15), Rarity.rare);
    expect(rules.rarityForScore(20), Rarity.rare);
    expect(rules.rarityForScore(21), Rarity.veryRare);
    expect(rules.rarityForScore(27), Rarity.veryRare);
    expect(rules.rarityForScore(28), Rarity.legendary);
    expect(rules.rarityForScore(60), Rarity.legendary);
  });

  test('rarity caps', () {
    expect(rules.capForCr(1), Rarity.rare);
    expect(rules.capForCr(4), Rarity.rare);
    expect(rules.capForCr(5), Rarity.veryRare);
    expect(rules.capForCr(10), Rarity.veryRare);
    expect(rules.capForCr(11), isNull);
    expect(rules.capRuleLabel(3), 'CR 1–4');
    expect(rules.capRuleLabel(7), 'CR 5–10');
    expect(rules.capRuleLabel(20), isNull);
  });

  test('size bands', () {
    expect(rules.band(DungeonSize.gargantuan).roomsLabel, '15–20+');
    expect(rules.band(DungeonSize.medium).roomsLabel, '4–6');
    const params = DungeonParams(size: DungeonSize.large, rooms: 8);
    expect(params.withSize(DungeonSize.small, rules).rooms, 4);
    expect(params.withSize(DungeonSize.huge, rules).rooms, 10);
  });

  test('house rules survive a JSON round trip', () {
    final edited = rules.copyWith(
      bossBonus: 4,
      goldPerCrPerRoom: 30,
      itemPools: {
        ...rules.itemPools,
        Rarity.rare: [
          ...rules.itemPools[Rarity.rare]!,
          'Dragon Slayer Gauntlets'
        ],
      },
    );
    final back = HouseRules.fromJson(
        jsonDecode(jsonEncode(edited.toJson())) as Map<String, Object?>);
    expect(back.bossBonus, 4);
    expect(back.goldPerCrPerRoom, 30);
    expect(back.itemPools[Rarity.rare]!.last, 'Dragon Slayer Gauntlets');
    expect(back.band(DungeonSize.gargantuan).stepperMaxRooms, 24);
    expect(back.toJson(), edited.toJson());
  });

  test('missing keys fall back to the defaults', () {
    final back = HouseRules.fromJson({'bossBonus': 5});
    expect(back.bossBonus, 5);
    expect(back.noCombatBonus, 1);
    expect(back.rarityForScore(15), Rarity.rare);
  });

  test('params survive a JSON round trip', () {
    const params = DungeonParams(
        cr: 9,
        size: DungeonSize.huge,
        rooms: 12,
        danger: Danger.traps,
        noCombat: true,
        deadEnd: true,
        gridWidth: 30,
        gridHeight: 40,
        seed: 4294967295,
        lootNonce: 3);
    final back = DungeonParams.fromJson(
        jsonDecode(jsonEncode(params.toJson())) as Map<String, Object?>);
    expect(back.toJson(), params.toJson());
  });

  test('helpers', () {
    expect(formatSeed(2013003182), '77FB·FDAE');
    expect(parseSeed('77FB·FDAE'), 2013003182);
    expect(parseSeed('xyz'), isNull);
    expect(columnLabel(0), 'A');
    expect(columnLabel(24), 'Y');
    expect(columnLabel(26), 'AA');
    expect(suggestedGridSize(8), 30);
    expect(suggestedGridSize(18), 35);
    expect(formatGp(1200), '1,200 gp');
    expect(formatGp(36000), '36,000 gp');
    expect(formatGp(50), '50 gp');
    expect(dungeonName(2013003182), 'Undercroft of the Weeping Bell');
    expect(dungeonName(2237996292), 'Cisterns of the Weeping Bell');
  });

  test('generator: same seed, same dungeon; reroll keeps the map', () {
    final generator = DungeonGenerator();
    final a = generator.generate(const DungeonParams());
    final b = generator.generate(const DungeonParams());
    expect(a.name, 'Undercroft of the Weeping Bell');
    expect(a.loot.score, 17);
    expect(a.loot.gold, 1200);
    expect(a.layout.walls.map((w) => '$w'), b.layout.walls.map((w) => '$w'));
    expect(a.loot.items.map((i) => '$i'), b.loot.items.map((i) => '$i'));
    expect(a.roomLabel(a.layout.endingRoom!), 'Boss lair');

    final rerolled = generator.rerollLoot(a);
    expect(identical(rerolled.layout, a.layout), isTrue);
    expect(rerolled.params.lootNonce, 1);
    expect(rerolled.loot.items.length, 6);

    final dead =
        generator.withParams(a, a.params.copyWith(boss: false, deadEnd: true));
    expect(identical(dead.layout, a.layout), isTrue);
    expect(dead.roomLabel(dead.layout.endingRoom!), 'Dead end');
    expect(dead.loot.gold, 2400);
  });
}
