import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final d = HouseRules.defaults();

  group('copyWith and immutability', () {
    test('copyWith keeps every field it is not given', () {
      final e = d.copyWith(bossBonus: 5);
      expect(e.bossBonus, 5);
      expect(e.copyWith(bossBonus: d.bossBonus), d);
      expect(e.sizes, d.sizes);
      expect(e.scoreBands, d.scoreBands);
      expect(e.caps, d.caps);
      expect(e.itemPools, d.itemPools);
      expect(e.noCombatBonus, d.noCombatBonus);
      expect(e.deadEndGoldMultiplier, d.deadEndGoldMultiplier);
      expect(e.goldPerCrPerRoom, d.goldPerCrPerRoom);
      expect(e.topPrizes, d.topPrizes);
      expect(e.runnerUpMin, d.runnerUpMin);
      expect(e.runnerUpMax, d.runnerUpMax);
    });

    test('collections are unmodifiable everywhere', () {
      for (final r in [
        d,
        d.copyWith(goldPerCrPerRoom: 30),
        d.withPoolItemAdded(Rarity.rare, 'Staff of Power'),
        HouseRules.fromJson(d.toJson()),
      ]) {
        expect(() => r.sizes[DungeonSize.small] = r.sizes[DungeonSize.huge]!,
            throwsUnsupportedError);
        expect(() => r.scoreBands.add(const ScoreBand(40, Rarity.legendary)),
            throwsUnsupportedError);
        expect(() => r.caps.clear(), throwsUnsupportedError);
        expect(
            () => r.itemPools[Rarity.common]!.add('x'), throwsUnsupportedError);
        expect(() => r.itemPools.remove(Rarity.common), throwsUnsupportedError);
      }
    });

    test('caller collections are copied, not shared', () {
      final pool = ['A', 'B'];
      final pools = {...d.itemPools, Rarity.common: pool};
      final e = d.copyWith(itemPools: pools);
      pool.add('C');
      pools.remove(Rarity.rare);
      expect(e.itemPools[Rarity.common], ['A', 'B']);
      expect(e.itemPools[Rarity.rare], d.itemPools[Rarity.rare]);
    });

    test('editing never changes the defaults', () {
      final before = d.toJson();
      var e = d;
      e = e.withSizeBand(
          DungeonSize.small, e.band(DungeonSize.small).copyWith(maxRooms: 5));
      e = e.withScoreRangeMax(0, 10).withCapRowRarity(2, Rarity.legendary);
      e = e
          .withPoolItemAdded(Rarity.common, 'Rope')
          .withPoolItemRemoved(Rarity.rare, 0);
      expect(HouseRules.defaults().toJson(), before);
      expect(HouseRules.defaults(), d);
      expect(e, isNot(d));
    });
  });

  group('size bands', () {
    test('copyWith keeps the stepper extra', () {
      final g = d.band(DungeonSize.gargantuan);
      expect(g.stepperMaxRooms, 24);
      final g2 = g.copyWith(maxRooms: 22);
      expect(g2.maxRooms, 22);
      expect(g2.stepperMaxRooms, 26);
      expect(g2.roomsLabel, '15–22+');
      expect(g.copyWith(maxRooms: 22, stepperMaxRooms: 22).roomsLabel, '15–22');
      final s = d.band(DungeonSize.small).copyWith(maxRooms: 5);
      expect(s.stepperMaxRooms, 5);
      expect(s.minRooms, 2);
      expect(s.minItems, 2);
      expect(s.maxItems, 3);
    });

    test('withSizeBand replaces one size', () {
      final e = d.withSizeBand(
          DungeonSize.medium, d.band(DungeonSize.medium).copyWith(minItems: 4));
      expect(e.band(DungeonSize.medium).minItems, 4);
      for (final s in DungeonSize.values) {
        if (s != DungeonSize.medium) expect(e.band(s), d.band(s));
      }
      expect(e.validate(), isEmpty);
    });

    test('a backwards band is reported, not thrown', () {
      final e = d.withSizeBand(
          DungeonSize.small, d.band(DungeonSize.small).copyWith(minRooms: 5));
      expect(e.validate(), contains(startsWith('Small: rooms')));
      final f = d.withSizeBand(
          DungeonSize.large, d.band(DungeonSize.large).copyWith(maxItems: 2));
      expect(f.validate(), contains(startsWith('Large: items')));
    });
  });

  group('score ranges', () {
    String show(HouseRules r) =>
        r.scoreRanges.map((s) => '${s.min}–${s.max ?? '+'}').join(' ');

    test('defaults match the artboard', () {
      expect(show(d), '2–8 9–14 15–20 21–27 28–+');
      expect(d.scoreRanges.map((s) => s.rarity), Rarity.values);
      expect(d.scoreRanges.last.max, isNull);
    });

    test('raising a maximum moves the next minimum', () {
      final e = d.withScoreRangeMax(0, 10);
      expect(show(e), '2–10 11–14 15–20 21–27 28–+');
      expect(e.validate(), isEmpty);
      expect(e.rarityForScore(10), Rarity.common);
      expect(e.rarityForScore(11), Rarity.uncommon);
    });

    test('changing a minimum moves the previous maximum', () {
      final e = d.withScoreRangeMin(2, 13);
      expect(show(e), '2–8 9–12 13–20 21–27 28–+');
      expect(e.validate(), isEmpty);
      expect(d.withScoreRangeMin(0, 3).scoreRanges.first.min, 3);
    });

    test('out of range indexes change nothing', () {
      expect(identical(d.withScoreRangeMax(4, 40), d), isTrue);
      expect(identical(d.withScoreRangeMax(-1, 4), d), isTrue);
      expect(identical(d.withScoreRangeMin(5, 4), d), isTrue);
    });

    test('min above max is reported by validate, not thrown', () {
      final e = d.withScoreRangeMin(1, 16); // 9–14 becomes 16–14
      expect(e.scoreRanges[1].min, 16);
      expect(e.scoreRanges[1].max, 14);
      expect(e.validate(), contains(startsWith('Score bands must rise')));
      final f = d.withScoreRangeMax(1, 7); // 9–7
      expect(f.validate(), contains(startsWith('Score bands must rise')));
    });
  });

  group('cap rows', () {
    String show(HouseRules r) => r.capRows
        .map((c) => '${c.minCr}–${c.maxCr ?? '+'} ${c.cap?.label ?? 'none'}')
        .join(', ');

    test('defaults match the artboard', () {
      expect(show(d), '1–4 Rare, 5–10 Very Rare, 11–+ none');
      expect(d.capRows.last.isOpen, isTrue);
    });

    test('max edits move the next minimum', () {
      final e = d.withCapRowMax(0, 6);
      expect(show(e), '1–6 Rare, 7–10 Very Rare, 11–+ none');
      expect(e.validate(), isEmpty);
      expect(e.capForCr(6), Rarity.rare);
      expect(
          show(d.withCapRowMax(1, 12)), '1–4 Rare, 5–12 Very Rare, 13–+ none');
      expect(identical(d.withCapRowMax(2, 20), d), isTrue);
    });

    test('min edits move the previous maximum', () {
      expect(
          show(d.withCapRowMin(1, 3)), '1–2 Rare, 3–10 Very Rare, 11–+ none');
      final e = d.withCapRowMin(2, 15); // "Uncapped from CR"
      expect(show(e), '1–4 Rare, 5–14 Very Rare, 15–+ none');
      expect(e.capForCr(14), Rarity.veryRare);
      expect(e.capForCr(15), isNull);
      expect(identical(d.withCapRowMin(0, 2), d), isTrue);
      expect(identical(d.withCapRowMin(3, 2), d), isTrue);
    });

    test('pushing the open row past 30 closes it', () {
      final e = d.withCapRowMin(2, 31);
      expect(show(e), '1–4 Rare, 5–30 Very Rare');
      expect(e.validate(), isEmpty);
      final f = d.withCapRowMax(1, 30);
      expect(show(f), '1–4 Rare, 5–30 Very Rare');
    });

    test('rarity edits', () {
      expect(show(d.withCapRowRarity(0, Rarity.uncommon)),
          '1–4 Uncommon, 5–10 Very Rare, 11–+ none');
      // Capping the open row.
      final capped = d.withCapRowRarity(2, Rarity.legendary);
      expect(show(capped), '1–4 Rare, 5–10 Very Rare, 11–30 Legendary');
      expect(capped.capForCr(30), Rarity.legendary);
      expect(capped.validate(), isEmpty);
      // ...and reopening it.
      final reopened = capped.withCapRowRarity(2, null);
      expect(reopened, d);
      // No cap on the last capped row below 30 joins the open row.
      expect(show(d.withCapRowRarity(1, null)), '1–4 Rare, 5–+ none');
      // No cap between two caps, and No cap on the open row: unchanged.
      expect(identical(d.withCapRowRarity(0, null), d), isTrue);
      expect(identical(d.withCapRowRarity(2, null), d), isTrue);
      expect(identical(d.withCapRowRarity(3, Rarity.rare), d), isTrue);
      // No open row once a cap reaches 30: its index is out of range.
      expect(
          identical(capped.withCapRowRarity(3, Rarity.rare), capped), isTrue);
    });

    test('no caps at all is one open row', () {
      final e = d.copyWith(caps: const []);
      expect(show(e), '1–+ none');
      expect(show(e.withCapRowRarity(0, Rarity.rare)), '1–30 Rare');
      expect(identical(e.withCapRowMin(0, 4), e), isTrue);
    });

    test('backwards and out-of-bounds caps are reported', () {
      final e = d.withCapRowMax(0, 12); // 1–12 then 13–10
      expect(e.capRows[1].minCr, 13);
      expect(e.capRows[1].maxCr, 10);
      expect(e.validate(), contains(startsWith('Rarity caps must rise')));
      expect(d.withCapRowMin(1, 1).validate(),
          contains(startsWith('Rarity caps must rise')));
      expect(d.withCapRowMax(1, 31).validate(),
          contains(startsWith('Rarity caps must rise')));
    });
  });

  group('item pools', () {
    test('add trims and appends', () {
      final e = d.withPoolItemAdded(Rarity.rare, '  Staff of Power ');
      expect(e.itemPools[Rarity.rare]!.last, 'Staff of Power');
      expect(e.itemPools[Rarity.rare]!.length, 5);
      expect(e.itemPools[Rarity.common], d.itemPools[Rarity.common]);
    });

    test('empty, duplicate and too long names are ignored', () {
      expect(identical(d.withPoolItemAdded(Rarity.rare, '   '), d), isTrue);
      expect(identical(d.withPoolItemAdded(Rarity.rare, 'flame tongue'), d),
          isTrue);
      expect(identical(d.withPoolItemAdded(Rarity.rare, ' Flame Tongue '), d),
          isTrue);
      final long = 'x' * (HouseRules.maxItemNameLength + 1);
      expect(identical(d.withPoolItemAdded(Rarity.rare, long), d), isTrue);
      final max = 'y' * HouseRules.maxItemNameLength;
      expect(d.withPoolItemAdded(Rarity.rare, max).itemPools[Rarity.rare]!.last,
          max);
      // Same name in another rarity is fine.
      expect(d.withPoolItemAdded(Rarity.common, 'Flame Tongue').validate(),
          isEmpty);
    });

    test('a full pool takes no more', () {
      var e = d;
      for (var i = 0;
          e.itemPools[Rarity.common]!.length < HouseRules.maxPoolSize;
          i++) {
        e = e.withPoolItemAdded(Rarity.common, 'Item $i');
      }
      expect(
          identical(e.withPoolItemAdded(Rarity.common, 'One more'), e), isTrue);
      expect(e.validate(), isEmpty);
    });

    test('remove by index', () {
      final e = d.withPoolItemRemoved(Rarity.common, 0);
      expect(
          e.itemPools[Rarity.common], d.itemPools[Rarity.common]!.sublist(1));
      expect(identical(d.withPoolItemRemoved(Rarity.common, 4), d), isTrue);
      expect(identical(d.withPoolItemRemoved(Rarity.common, -1), d), isTrue);
    });

    test('an emptied pool is reported', () {
      var e = d;
      for (var i = 0; i < 4; i++) {
        e = e.withPoolItemRemoved(Rarity.uncommon, 0);
      }
      expect(e.itemPools[Rarity.uncommon], isEmpty);
      expect(e.validate(), ['Add at least one Uncommon item.']);
      // The generator would still cope (it names a placeholder item).
      final dungeon = DungeonGenerator(rules: e).generate(const DungeonParams(
          cr: 4, size: DungeonSize.medium, rooms: 5, boss: false));
      expect(dungeon.loot.items, isNotEmpty);
    });

    test('a pool nothing can roll may be empty', () {
      // Every CR is capped at Rare and nothing else rises above Rare.
      final e = d
          .withCapRowRarity(2, Rarity.rare)
          .withCapRowRarity(1, Rarity.rare)
          .copyWith(itemPools: {...d.itemPools, Rarity.legendary: const []});
      expect(e.rollableRarities, {Rarity.common, Rarity.uncommon, Rarity.rare});
      final withVeryRareEmpty =
          e.copyWith(itemPools: {...e.itemPools, Rarity.veryRare: const []});
      expect(withVeryRareEmpty.validate(), isEmpty);
      expect(d.rollableRarities, Rarity.values.toSet());
    });
  });

  test('the generator works with every edited but valid rules', () {
    final edits = <HouseRules>[
      d.withScoreRangeMax(0, 10),
      d.withScoreRangeMin(4, 22),
      d.withCapRowMax(0, 6),
      d.withCapRowMin(2, 31),
      d.withCapRowRarity(2, Rarity.legendary),
      d.withCapRowRarity(1, null),
      d.copyWith(caps: const []),
      d.withSizeBand(DungeonSize.small,
          d.band(DungeonSize.small).copyWith(minRooms: 1, maxItems: 6)),
      d.withSizeBand(DungeonSize.gargantuan,
          d.band(DungeonSize.gargantuan).copyWith(maxRooms: 30)),
      d.withSizeBand(DungeonSize.medium,
          d.band(DungeonSize.medium).copyWith(minItems: 0, maxItems: 0)),
      d.copyWith(topPrizes: 0, runnerUpMin: 0, runnerUpMax: 0),
      d.copyWith(topPrizes: 3, runnerUpMin: 2, runnerUpMax: 5),
      d.copyWith(bossBonus: 0, noCombatBonus: 10, deadEndGoldMultiplier: 5),
      d
          .withPoolItemAdded(Rarity.legendary, 'Sword of Kas')
          .withPoolItemRemoved(Rarity.common, 0)
          .withPoolItemRemoved(Rarity.common, 0)
          .withPoolItemRemoved(Rarity.common, 0),
    ];
    final rng = math.Random(7);
    var made = 0;
    for (final rules in edits) {
      expect(rules.validate(), isEmpty, reason: '$rules');
      final gen = DungeonGenerator(rules: rules);
      for (var i = 0; i < 15; i++) {
        final size = DungeonSize.values[rng.nextInt(5)];
        final band = rules.band(size);
        final rooms = band.minRooms +
            rng.nextInt(band.stepperMaxRooms - band.minRooms + 1);
        final params = DungeonParams(
          cr: 1 + rng.nextInt(30),
          size: size,
          rooms: rooms,
          danger: Danger.values[rng.nextInt(5)],
          boss: rng.nextBool(),
          noCombat: rng.nextBool(),
          deadEnd: rng.nextBool(),
          gridWidth: 40,
          gridHeight: 40,
          seed: rng.nextInt(0x7fffffff),
        );
        final dungeon = gen.generate(params);
        final loot = dungeon.loot;
        expect(
            loot.rolledCount, inInclusiveRange(band.minItems, band.maxItems));
        for (final item in loot.items) {
          final pool = rules.itemPools[item.rarity]!;
          expect(pool, contains(item.name));
        }
        made++;
      }
    }
    expect(made, greaterThanOrEqualTo(200));
  });
}
