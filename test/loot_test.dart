import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

// Expected values come from the JavaScript prototype in the design file.
void main() {
  final calc = LootCalculator(HouseRules.defaults());

  List<String> rows(LootResult r) => r.items.map((i) => '$i').toList();

  test('desktop example: CR 6, Large, 8 rooms, boss', () {
    final r = calc.calculate(
        cr: 6,
        size: DungeonSize.large,
        roomCount: 8,
        boss: true,
        noCombat: false,
        deadEnd: false,
        seed: 2013003182);
    expect(r.score, 17);
    expect(r.scoreRarity, Rarity.rare);
    expect(r.topRarity, Rarity.rare);
    expect(r.capped, isFalse);
    expect(r.rolledCount, 5);
    expect(rows(r), [
      'Flame Tongue|Rare|8|top',
      'Potion of Greater Healing|Uncommon|3',
      'Potion of Climbing|Common|2',
      'Moon-Touched Sword|Common|4',
      'Cloak of Many Fashions|Common|7',
    ]);
    expect(r.gold, 1200);
    expect(r.goldFormula, '6 × 8 rooms × 25');
  });

  test('your worked example: Medium, CR 4, 5 rooms scores 9, Uncommon, 500 gp',
      () {
    final r = calc.calculate(
        cr: 4,
        size: DungeonSize.medium,
        roomCount: 5,
        boss: false,
        noCombat: false,
        deadEnd: false,
        seed: 2237996292);
    expect(r.score, 9);
    expect(r.topRarity, Rarity.uncommon);
    expect(rows(r), [
      '+1 Weapon|Uncommon|5|top',
      'Cloak of Many Fashions|Common|4',
      'Moon-Touched Sword|Common|2',
      'Potion of Healing|Common|3',
    ]);
    expect(r.gold, 500);
  });

  test('cap: CR 4 with 15 rooms and a boss scores 22 but stops at Rare', () {
    final r = calc.calculate(
        cr: 4,
        size: DungeonSize.huge,
        roomCount: 15,
        boss: true,
        noCombat: false,
        deadEnd: false,
        seed: 2013003182);
    expect(r.score, 22);
    expect(r.scoreRarity, Rarity.veryRare);
    expect(r.topRarity, Rarity.rare);
    expect(r.capped, isTrue);
    expect(rows(r), [
      'Flame Tongue|Rare|15|top',
      'Potion of Greater Healing|Uncommon|4',
      'Potion of Climbing|Common|14',
      'Moon-Touched Sword|Common|5',
      'Cloak of Many Fashions|Common|2',
      'Potion of Healing|Common|9',
      'Potion of Climbing|Common|11',
      'Moon-Touched Sword|Common|3',
    ]);
    expect(r.gold, 1500);
  });

  test('dead end: no top prize, double gold', () {
    final r = calc.calculate(
        cr: 6,
        size: DungeonSize.large,
        roomCount: 8,
        boss: true,
        noCombat: false,
        deadEnd: true,
        seed: 2013003182);
    expect(r.topPrize, isNull);
    expect(r.rolledCount, 5);
    expect(rows(r), [
      'Potion of Greater Healing|Uncommon|3',
      'Potion of Climbing|Common|2',
      'Moon-Touched Sword|Common|4',
      'Cloak of Many Fashions|Common|7',
    ]);
    expect(r.gold, 2400);
    expect(r.goldFormula, '6 × 8 rooms × 25 × 2');
  });

  test('reroll keeps the score and changes the items', () {
    final r = calc.calculate(
        cr: 6,
        size: DungeonSize.large,
        roomCount: 8,
        boss: true,
        noCombat: false,
        deadEnd: false,
        seed: 2013003182,
        lootNonce: 1);
    expect(r.score, 17);
    expect(rows(r), [
      'Flame Tongue|Rare|8|top',
      'Potion of Greater Healing|Uncommon|5',
      '+1 Weapon|Uncommon|2',
      'Potion of Climbing|Common|4',
      'Moon-Touched Sword|Common|3',
      'Cloak of Many Fashions|Common|6',
    ]);
  });

  test('small dungeon never drops below Common', () {
    final r = calc.calculate(
        cr: 1,
        size: DungeonSize.small,
        roomCount: 2,
        boss: false,
        noCombat: false,
        deadEnd: false,
        seed: 12345);
    expect(r.score, 3);
    expect(rows(r), [
      'Potion of Healing|Common|2|top',
      'Potion of Climbing|Common|2',
      'Cloak of Many Fashions|Common|2',
    ]);
    expect(r.gold, 50);
  });

  test('params: No combat only for puzzle and traps, and it blocks the boss',
      () {
    const puzzle = DungeonParams(
        cr: 3,
        size: DungeonSize.medium,
        rooms: 5,
        danger: Danger.puzzle,
        boss: true,
        noCombat: true,
        seed: 2237996292);
    expect(puzzle.noCombatApplies, isTrue);
    expect(puzzle.bossApplies, isFalse);
    expect(puzzle.copyWith(danger: Danger.horde).noCombatApplies, isFalse);
    expect(puzzle.copyWith(danger: Danger.horde).bossApplies, isTrue);

    final d = DungeonGenerator().generate(puzzle);
    expect(d.loot.score, 9);
    expect(d.loot.terms.map((t) => t.label), ['CR', 'Rooms', 'No combat']);
    expect(d.loot.gold, 375);
    expect(d.layout.placedRooms, 5);
  });
}
