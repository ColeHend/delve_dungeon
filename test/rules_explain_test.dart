import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

String strongOf(ExplainStep step) =>
    step.parts.where((p) => p.strong).map((p) => p.text).join();

void main() {
  final d = HouseRules.defaults();

  test('the artboard setup reads exactly as Rules.dc.html line 158', () {
    const params =
        DungeonParams(cr: 4, rooms: 5, size: DungeonSize.medium, boss: false);
    final steps = explainLoot(d, params);
    expect(steps.map((s) => s.title),
        ['Loot score', 'Rarity band', 'Cap', 'Items', 'Gold']);
    expect(steps.map((s) => s.text), [
      'CR 4 + 5 rooms = 9',
      '9 is in 9–14, so Uncommon',
      'CR 1–4 allows up to Rare, not reached',
      'Medium rolls 3–5: 1 Uncommon, the rest Common',
      '4 × 5 × 25 = 500 gp',
    ]);
    expect(steps[0].parts, const [
      ExplainPart('CR 4 + 5 rooms = '),
      ExplainPart('9', strong: true),
    ]);
    expect(strongOf(steps[1]), 'Uncommon');
    expect(strongOf(steps[2]), '');
    expect(strongOf(steps[3]), '');
    expect(steps[4].parts, const [
      ExplainPart('4 × 5 × 25 = '),
      ExplainPart('500 gp', strong: true),
    ]);
  });

  test('modifiers, caps, the open band and dead ends', () {
    var steps = explainLoot(
        d,
        const DungeonParams(
            cr: 3, rooms: 10, size: DungeonSize.large, boss: true));
    expect(steps[0].text, 'CR 3 + 10 rooms + boss 3 = 16');
    expect(steps[1].text, '16 is in 15–20, so Rare');
    expect(steps[2].text, 'CR 1–4 allows up to Rare, just reached');
    expect(
        steps[3].text,
        'Large rolls 5–7: 1 Rare, 1–2 Uncommon, '
        'the rest Common');

    steps = explainLoot(
        d,
        const DungeonParams(
            cr: 4, rooms: 15, size: DungeonSize.huge, boss: false));
    expect(steps[1].text, '19 is in 15–20, so Rare');
    steps = explainLoot(
        d,
        const DungeonParams(
            cr: 2, rooms: 20, size: DungeonSize.gargantuan, boss: false));
    expect(steps[1].text, '22 is in 21–27, so Very Rare');
    expect(steps[2].text, 'CR 1–4 allows up to Rare, so capped at Rare');
    expect(strongOf(steps[2]), 'Rare');
    expect(
        steps[3].text,
        'Gargantuan rolls 10–14: 1 Rare, 1–2 Uncommon, '
        'the rest Common');

    steps = explainLoot(
        d,
        const DungeonParams(
            cr: 12,
            rooms: 20,
            size: DungeonSize.gargantuan,
            danger: Danger.puzzle,
            boss: true,
            noCombat: true,
            deadEnd: true));
    // No combat applies to a puzzle dungeon, so the boss doesn't.
    expect(steps[0].text, 'CR 12 + 20 rooms + no combat 1 = 33');
    expect(steps[1].text, '33 is in 28 and up, so Legendary');
    expect(steps[2].text, 'CR 11 and up has no cap');
    expect(
        steps[3].text,
        'Gargantuan rolls 10–14. Dead end: no top prize, '
        '1–2 Very Rare, the rest Rare');
    expect(steps[4].text, '12 × 20 × 25 × 2 = 12,000 gp');

    steps = explainLoot(
        d,
        const DungeonParams(
            cr: 1,
            rooms: 1,
            size: DungeonSize.small,
            boss: false,
            deadEnd: true));
    expect(steps[0].text, 'CR 1 + 1 room = 2');
    expect(
        steps[3].text,
        'Small rolls 2–3. Dead end: no top prize, '
        'the rest Common');
    steps = explainLoot(
        d,
        const DungeonParams(
            cr: 1, rooms: 3, size: DungeonSize.small, boss: false));
    expect(steps[3].text, 'Small rolls 2–3: all Common');
  });

  test('edited rules', () {
    final e = d
        .withScoreRangeMin(0, 5)
        .copyWith(caps: const [], topPrizes: 2, runnerUpMin: 0, runnerUpMax: 0);
    final steps = explainLoot(
        e,
        const DungeonParams(
            cr: 1, rooms: 2, size: DungeonSize.small, boss: false));
    expect(steps[1].text, '3 is below 5, so Common');
    expect(steps[2].text, 'CR 1 and up has no cap');
    expect(steps[3].text, 'Small rolls 2–3: all Common');
    final r = explainLoot(
        e,
        const DungeonParams(
            cr: 10, rooms: 10, size: DungeonSize.large, boss: false));
    expect(r[3].text, 'Large rolls 5–7: 2 Rare, the rest Common');
  });

  for (final floors in [1, 2, 3]) {
    test(
        'explanations agree with the generator'
        '${floors == 1 ? '' : ' ($floors floors)'}', () {
      final rulesSets = <HouseRules>[
        d,
        d.withScoreRangeMax(0, 10).withScoreRangeMin(4, 30),
        d.withCapRowMax(0, 6).withCapRowRarity(2, Rarity.legendary),
        d.withCapRowRarity(1, null).copyWith(
            topPrizes: 2,
            runnerUpMin: 0,
            runnerUpMax: 3,
            bossBonus: 5,
            noCombatBonus: 4,
            deadEndGoldMultiplier: 3,
            goldPerCrPerRoom: 40),
        d
            .withSizeBand(DungeonSize.small,
                d.band(DungeonSize.small).copyWith(minItems: 1, maxItems: 1))
            .withSizeBand(DungeonSize.medium,
                d.band(DungeonSize.medium).copyWith(minItems: 0, maxItems: 2))
            .copyWith(topPrizes: 0),
        d.copyWith(topPrizes: 4, runnerUpMin: 2, runnerUpMax: 2),
      ];
      final rng = math.Random(42);
      final rarityByLabel = {for (final r in Rarity.values) r.label: r};
      for (var i = 0; i < 300; i++) {
        final size = DungeonSize.values[rng.nextInt(5)];
        for (final rules in rulesSets) {
          expect(rules.validate(), isEmpty);
          final band = rules.band(size);
          final params = DungeonParams(
            cr: 1 + rng.nextInt(30),
            size: size,
            rooms: band.minRooms +
                rng.nextInt(band.stepperMaxRooms - band.minRooms + 1),
            danger: Danger.values[rng.nextInt(5)],
            boss: rng.nextBool(),
            noCombat: rng.nextBool(),
            deadEnd: rng.nextInt(4) == 0,
            seed: rng.nextInt(0x7fffffff),
            lootNonce: rng.nextInt(3),
            floors: floors,
          );
          final loot = DungeonGenerator(rules: rules).previewLoot(params);
          final steps = explainLoot(rules, params);
          final why = '${params.toJson()} ${steps.join(' | ')}';

          expect(strongOf(steps[0]), '${loot.score}', reason: why);
          expect(strongOf(steps[1]), loot.scoreRarity.label, reason: why);

          final capText = steps[2].text;
          if (loot.cap == null) {
            expect(capText, endsWith('has no cap'), reason: why);
          } else {
            expect(capText, contains('allows up to ${loot.cap!.label}, '),
                reason: why);
            expect(capText.contains('so capped at'), loot.capped, reason: why);
          }

          // Items: the rolled count is in the stated range, and each group
          // with a stated count matches the items of its rarity.
          final m = RegExp(r'^(\w+) rolls (\d+)(?:–(\d+))?'
                  r'(?: per floor × (\d+) = (\d+)(?:–(\d+))?)?([:.]) (.*)$')
              .firstMatch(steps[3].text);
          expect(m, isNotNull, reason: why);
          expect(m!.group(1), size.label);
          final oneLo = int.parse(m.group(2)!);
          final oneHi = int.parse(m.group(3) ?? m.group(2)!);
          expect(m.group(4), floors == 1 ? isNull : '$floors', reason: why);
          final lo = floors == 1 ? oneLo : int.parse(m.group(5)!);
          final hi = floors == 1 ? oneHi : int.parse(m.group(6) ?? m.group(5)!);
          expect((lo, hi), (oneLo * floors, oneHi * floors), reason: why);
          expect(loot.rolledCount, inInclusiveRange(lo, hi), reason: why);
          var rest = m.group(8)!;
          if (params.deadEnd) {
            expect(rest, startsWith('Dead end: no top prize, '), reason: why);
            rest = rest.substring('Dead end: no top prize, '.length);
            expect(loot.topPrize, isNull);
          }
          final named = <Rarity>{};
          if (rest != 'nothing' && rest != 'nothing else') {
            for (final g in rest.split(', ')) {
              final gm = RegExp(r'^(all|the rest|(\d+)(?:–(\d+))?) (.+)$')
                  .firstMatch(g);
              expect(gm, isNotNull, reason: why);
              final rarity = rarityByLabel[gm!.group(4)];
              expect(rarity, isNotNull, reason: why);
              named.add(rarity!);
              if (gm.group(2) != null) {
                final n = loot.items.where((it) => it.rarity == rarity).length;
                expect(
                    n,
                    inInclusiveRange(int.parse(gm.group(2)!),
                        int.parse(gm.group(3) ?? gm.group(2)!)),
                    reason: why);
              }
            }
          }
          for (final item in loot.items) {
            expect(named, contains(item.rarity), reason: why);
          }
          if (!params.deadEnd && loot.topPrize != null) {
            expect(loot.topPrize!.rarity, loot.topRarity);
            expect(named, contains(loot.topRarity), reason: why);
          }

          expect(strongOf(steps[4]), formatGp(loot.gold), reason: why);
          expect(steps[4].text,
              startsWith(loot.goldFormula.replaceAll(' rooms', '')),
              reason: why);
        }
      }
    });
  }

  test('several floors count every room and roll per floor', () {
    const params = DungeonParams(
        cr: 6, rooms: 8, size: DungeonSize.large, boss: false, floors: 3);
    final steps = explainLoot(d, params);
    expect(steps[0].text, 'CR 6 + 24 rooms = 30');
    expect(
        steps[3].text, startsWith('Large rolls 5–7 per floor × 3 = 15–21: '));
    expect(steps[4].text, '6 × 24 × 25 = 3,600 gp');
  });

  test('generate agrees when every room fits', () {
    final rng = math.Random(3);
    var checked = 0;
    for (var i = 0; i < 60; i++) {
      final params = DungeonParams(
        cr: 1 + rng.nextInt(30),
        size: DungeonSize.medium,
        rooms: 4 + rng.nextInt(3),
        boss: rng.nextBool(),
        deadEnd: rng.nextBool(),
        gridWidth: 40,
        gridHeight: 40,
        seed: rng.nextInt(0x7fffffff),
      );
      final dungeon = DungeonGenerator().generate(params);
      if (dungeon.layout.placedRooms != params.rooms) continue;
      final steps = explainLoot(d, params);
      expect(strongOf(steps[0]), '${dungeon.loot.score}');
      expect(strongOf(steps[1]), dungeon.loot.scoreRarity.label);
      expect(strongOf(steps[4]), formatGp(dungeon.loot.gold));
      checked++;
    }
    expect(checked, greaterThan(40));
  });
}
