import 'dart:math' as math;

import 'house_rules.dart';
import 'models.dart';
import 'rng.dart';

/// One line of the loot score sum, e.g. "Boss +3".
class ScoreTerm {
  const ScoreTerm(this.label, this.value);

  final String label;
  final int value;
}

/// A magic item placed in a room.
class LootItem {
  const LootItem({
    required this.name,
    required this.rarity,
    required this.roomNumber,
    required this.isTopPrize,
  });

  final String name;
  final Rarity rarity;
  final int roomNumber;
  final bool isTopPrize;

  @override
  String toString() =>
      '$name|${rarity.label}|$roomNumber${isTopPrize ? '|top' : ''}';
}

/// Everything the loot panel shows.
class LootResult {
  const LootResult({
    required this.score,
    required this.terms,
    required this.scoreRarity,
    required this.cap,
    required this.topRarity,
    required this.rolledCount,
    required this.items,
    required this.deadEnd,
    required this.gold,
    required this.goldFormula,
  });

  /// CR + rooms + modifiers.
  final int score;
  final List<ScoreTerm> terms;

  /// The band the score lands in, before the cap.
  final Rarity scoreRarity;

  /// The cap for this CR, or null for none.
  final Rarity? cap;

  /// The top prize's rarity after the cap. With a dead end there is no top
  /// prize, but the other items are still placed relative to this.
  final Rarity topRarity;

  /// The rolled item count, including a top prize a dead end removed.
  final int rolledCount;

  /// Items to place. A dead end leaves the top prize out.
  final List<LootItem> items;
  final bool deadEnd;
  final int gold;

  /// e.g. "6 × 8 rooms × 25 × 2".
  final String goldFormula;

  /// True when the cap lowered the top prize.
  bool get capped {
    final c = cap;
    return c != null && scoreRarity.index > c.index;
  }

  LootItem? get topPrize {
    for (final item in items) {
      if (item.isTopPrize) return item;
    }
    return null;
  }

  List<LootItem> itemsInRoom(int roomNumber) => [
        for (final item in items)
          if (item.roomNumber == roomNumber) item
      ];
}

/// Applies [HouseRules] to a dungeon. Seeded, so the same seed, settings and
/// room count always give the same items in the same rooms.
class LootCalculator {
  const LootCalculator(this.rules);

  final HouseRules rules;

  /// [roomCount] is the number of rooms actually placed on the map (every
  /// floor), which can be lower than the number asked for on a crowded grid.
  /// [lootNonce] bumps the item roll without touching the map ("Reroll
  /// items").
  ///
  /// [floors] rolls the size's item count once per floor. [placeIn] lists
  /// the room numbers the non-top items cycle through (default rooms
  /// 2..[roomCount] - 1) and [topRoom] is the top prize's room (default
  /// [roomCount]). With the defaults the result is exactly what a
  /// one-floor dungeon always got. With no rooms at all nothing is placed.
  LootResult calculate({
    required int cr,
    required DungeonSize size,
    required int roomCount,
    required bool boss,
    required bool noCombat,
    required bool deadEnd,
    required int seed,
    int lootNonce = 0,
    int floors = 1,
    List<int>? placeIn,
    int? topRoom,
  }) {
    final band = rules.band(size);
    final n = roomCount;

    final terms = <ScoreTerm>[
      ScoreTerm('CR', cr),
      ScoreTerm('Rooms', n),
      if (boss) ScoreTerm('Boss', rules.bossBonus),
      if (noCombat) ScoreTerm('No combat', rules.noCombatBonus),
    ];
    var score = 0;
    for (final t in terms) {
      score += t.value;
    }
    final scoreRarity = rules.rarityForScore(score);
    final cap = rules.capForCr(cr);
    final top =
        cap != null && cap.index < scoreRarity.index ? cap : scoreRarity;

    final r = Mulberry32(((seed ^ 0xA5A5) & 0xFFFFFFFF) + lootNonce * 7919);
    var count = r.nextInt(band.minItems, band.maxItems);
    // One more roll per extra floor, straight after the first, so a
    // one-floor dungeon makes exactly the draws it always made.
    for (var f = 1; f < floors; f++) {
      count += r.nextInt(band.minItems, band.maxItems);
    }
    final tops = math.min(rules.topPrizes, count);
    final afterTop = count - tops;
    var runners = afterTop >= 2
        ? r.nextInt(rules.runnerUpMin, rules.runnerUpMax)
        : rules.runnerUpMin;
    runners = math.max(0, math.min(runners, afterTop));

    final rarities = <Rarity>[
      for (var i = 0; i < tops; i++) top,
      for (var i = 0; i < runners; i++) top.lowered(1),
      for (var i = 0; i < afterTop - runners; i++) top.lowered(2),
    ];

    // Shuffle every pool, lowest rarity first, even unused ones: the number
    // of draws must not depend on which rarities come up.
    final bags = <Rarity, List<String>>{
      for (final rarity in Rarity.values)
        rarity: r.shuffle(List<String>.of(rules.itemPools[rarity] ?? const [])),
    };
    final usedFromBag = <Rarity, int>{
      for (final rarity in Rarity.values) rarity: 0,
    };

    // Runner-ups and the rest go in rooms 2..n-1 (not the entrance, not the
    // ending room), or [placeIn], cycling through them in a shuffled order.
    final topAt = topRoom ?? n;
    final candidates = placeIn != null
        ? List<int>.of(placeIn)
        : <int>[for (var q = 2; q < n; q++) q];
    if (candidates.isEmpty && n > 0) candidates.add(topRoom ?? math.max(1, n));
    final roomCycle = r.shuffle(List<int>.of(candidates));

    final all = <LootItem>[];
    // No rooms, nowhere to put anything.
    for (var i = 0; n > 0 && roomCycle.isNotEmpty && i < rarities.length; i++) {
      final rarity = rarities[i];
      final bag = bags[rarity]!;
      final used = usedFromBag[rarity]!;
      final name =
          bag.isEmpty ? '${rarity.label} item' : bag[used % bag.length];
      usedFromBag[rarity] = used + 1;
      final isTop = i < tops;
      all.add(LootItem(
        name: name,
        rarity: rarity,
        roomNumber:
            isTop ? topAt : roomCycle[(i - tops) % roomCycle.length],
        isTopPrize: isTop,
      ));
    }

    final multiplier = deadEnd ? rules.deadEndGoldMultiplier : 1;
    final gold = cr * n * rules.goldPerCrPerRoom * multiplier;
    final formula = '$cr × $n rooms × ${rules.goldPerCrPerRoom}'
        '${deadEnd ? ' × ${rules.deadEndGoldMultiplier}' : ''}';

    return LootResult(
      score: score,
      terms: terms,
      scoreRarity: scoreRarity,
      cap: cap,
      topRarity: top,
      rolledCount: count,
      items: deadEnd
          ? [
              for (final it in all)
                if (!it.isTopPrize) it
            ]
          : all,
      deadEnd: deadEnd,
      gold: gold,
      goldFormula: formula,
    );
  }
}
