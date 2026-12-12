import 'models.dart';

/// Room and item ranges for one dungeon size.
class SizeBand {
  const SizeBand({
    required this.minRooms,
    required this.maxRooms,
    int? stepperMaxRooms,
    required this.minItems,
    required this.maxItems,
  }) : stepperMaxRooms = stepperMaxRooms ?? maxRooms;

  /// Rolls land in [minRooms, maxRooms].
  final int minRooms;
  final int maxRooms;

  /// The most rooms the stepper allows. Gargantuan reads "20+", so it can go
  /// past [maxRooms] when set by hand.
  final int stepperMaxRooms;
  final int minItems;
  final int maxItems;

  String get roomsLabel => stepperMaxRooms > maxRooms
      ? '$minRooms–$maxRooms+'
      : '$minRooms–$maxRooms';

  String get itemsLabel => '$minItems–$maxItems';

  /// A copy with the given numbers changed, for the Size bands table
  /// (Rules.dc.html lines 51-63). When [maxRooms] changes and
  /// [stepperMaxRooms] is not given, the band keeps its extra stepper room
  /// (`stepperMaxRooms - maxRooms`), so Gargantuan's "15–20+" (stepper 24)
  /// edited to a maximum of 22 steps up to 26.
  SizeBand copyWith({
    int? minRooms,
    int? maxRooms,
    int? stepperMaxRooms,
    int? minItems,
    int? maxItems,
  }) {
    final newMax = maxRooms ?? this.maxRooms;
    return SizeBand(
      minRooms: minRooms ?? this.minRooms,
      maxRooms: newMax,
      stepperMaxRooms:
          stepperMaxRooms ?? newMax + (this.stepperMaxRooms - this.maxRooms),
      minItems: minItems ?? this.minItems,
      maxItems: maxItems ?? this.maxItems,
    );
  }

  int clampRooms(int rooms) => rooms < minRooms
      ? minRooms
      : (rooms > stepperMaxRooms ? stepperMaxRooms : rooms);

  @override
  bool operator ==(Object other) =>
      other is SizeBand &&
      minRooms == other.minRooms &&
      maxRooms == other.maxRooms &&
      stepperMaxRooms == other.stepperMaxRooms &&
      minItems == other.minItems &&
      maxItems == other.maxItems;

  @override
  int get hashCode =>
      Object.hash(minRooms, maxRooms, stepperMaxRooms, minItems, maxItems);

  Map<String, Object?> toJson() => {
        'minRooms': minRooms,
        'maxRooms': maxRooms,
        'stepperMaxRooms': stepperMaxRooms,
        'minItems': minItems,
        'maxItems': maxItems,
      };

  factory SizeBand.fromJson(Map<String, Object?> json) => SizeBand(
        minRooms: _int(json['minRooms'], 2),
        maxRooms: _int(json['maxRooms'], 4),
        stepperMaxRooms: json['stepperMaxRooms'] == null
            ? null
            : _int(json['stepperMaxRooms'], 4),
        minItems: _int(json['minItems'], 2),
        maxItems: _int(json['maxItems'], 3),
      );
}

/// Loot scores at or above [minScore] give a top prize of [rarity], until
/// the next band starts.
class ScoreBand {
  const ScoreBand(this.minScore, this.rarity);

  final int minScore;
  final Rarity rarity;

  @override
  bool operator ==(Object other) =>
      other is ScoreBand &&
      minScore == other.minScore &&
      rarity == other.rarity;

  @override
  int get hashCode => Object.hash(minScore, rarity);

  Map<String, Object?> toJson() =>
      {'minScore': minScore, 'rarity': rarity.name};

  factory ScoreBand.fromJson(Map<String, Object?> json) => ScoreBand(
        _int(json['minScore'], 2),
        _rarity(json['rarity'], Rarity.common),
      );
}

/// Dungeons of CR [maxCr] or lower can't drop a top prize above [cap].
/// CRs above the last cap have no cap.
class RarityCap {
  const RarityCap(this.maxCr, this.cap);

  final int maxCr;
  final Rarity cap;

  @override
  bool operator ==(Object other) =>
      other is RarityCap && maxCr == other.maxCr && cap == other.cap;

  @override
  int get hashCode => Object.hash(maxCr, cap);

  Map<String, Object?> toJson() => {'maxCr': maxCr, 'cap': cap.name};

  factory RarityCap.fromJson(Map<String, Object?> json) => RarityCap(
        _int(json['maxCr'], 4),
        _rarity(json['cap'], Rarity.rare),
      );
}

/// Every number the generator uses. [HouseRules.defaults] is the table from
/// the design brief; the House rules screen edits a copy of it.
///
/// Rules are immutable: the constructor copies [sizes], [scoreBands],
/// [caps] and [itemPools] (each pool too) into unmodifiable collections, so
/// a draft being edited can never reach back into the rules it came from,
/// and the shared [HouseRules.defaults] can never change.
class HouseRules {
  factory HouseRules({
    required Map<DungeonSize, SizeBand> sizes,
    required List<ScoreBand> scoreBands,
    required List<RarityCap> caps,
    int bossBonus = 3,
    int noCombatBonus = 1,
    int deadEndGoldMultiplier = 2,
    int goldPerCrPerRoom = 25,
    int topPrizes = 1,
    int runnerUpMin = 1,
    int runnerUpMax = 2,
    required Map<Rarity, List<String>> itemPools,
  }) =>
      HouseRules._(
        sizes: Map.unmodifiable(sizes),
        scoreBands: List.unmodifiable(scoreBands),
        caps: List.unmodifiable(caps),
        bossBonus: bossBonus,
        noCombatBonus: noCombatBonus,
        deadEndGoldMultiplier: deadEndGoldMultiplier,
        goldPerCrPerRoom: goldPerCrPerRoom,
        topPrizes: topPrizes,
        runnerUpMin: runnerUpMin,
        runnerUpMax: runnerUpMax,
        itemPools: Map.unmodifiable({
          for (final e in itemPools.entries)
            e.key: List<String>.unmodifiable(e.value),
        }),
      );

  const HouseRules._({
    required this.sizes,
    required this.scoreBands,
    required this.caps,
    this.bossBonus = 3,
    this.noCombatBonus = 1,
    this.deadEndGoldMultiplier = 2,
    this.goldPerCrPerRoom = 25,
    this.topPrizes = 1,
    this.runnerUpMin = 1,
    this.runnerUpMax = 2,
    required this.itemPools,
  });

  factory HouseRules.defaults() => const HouseRules._(
        sizes: {
          DungeonSize.small:
              SizeBand(minRooms: 2, maxRooms: 4, minItems: 2, maxItems: 3),
          DungeonSize.medium:
              SizeBand(minRooms: 4, maxRooms: 6, minItems: 3, maxItems: 5),
          DungeonSize.large:
              SizeBand(minRooms: 6, maxRooms: 10, minItems: 5, maxItems: 7),
          DungeonSize.huge:
              SizeBand(minRooms: 10, maxRooms: 15, minItems: 7, maxItems: 10),
          DungeonSize.gargantuan: SizeBand(
              minRooms: 15,
              maxRooms: 20,
              stepperMaxRooms: 24,
              minItems: 10,
              maxItems: 14),
        },
        scoreBands: [
          ScoreBand(2, Rarity.common),
          ScoreBand(9, Rarity.uncommon),
          ScoreBand(15, Rarity.rare),
          ScoreBand(21, Rarity.veryRare),
          ScoreBand(28, Rarity.legendary),
        ],
        caps: [
          RarityCap(4, Rarity.rare),
          RarityCap(10, Rarity.veryRare),
        ],
        itemPools: {
          Rarity.common: [
            'Potion of Healing',
            'Potion of Climbing',
            'Moon-Touched Sword',
            'Cloak of Many Fashions',
          ],
          Rarity.uncommon: [
            'Bag of Holding',
            '+1 Weapon',
            'Goggles of Night',
            'Potion of Greater Healing',
          ],
          Rarity.rare: [
            'Dragon Slayer',
            'Flame Tongue',
            'Ring of Protection',
            'Cloak of Displacement',
          ],
          Rarity.veryRare: [
            '+3 Weapon',
            'Animated Shield',
            'Belt of Fire Giant Strength',
            'Potion of Supreme Healing',
          ],
          Rarity.legendary: [
            'Holy Avenger',
            'Vorpal Sword',
            'Luck Blade',
            'Ring of Three Wishes',
          ],
        },
      );

  final Map<DungeonSize, SizeBand> sizes;
  final List<ScoreBand> scoreBands;
  final List<RarityCap> caps;

  /// Loot score added when the ending room holds a boss.
  final int bossBonus;

  /// Loot score added for a puzzle or trap dungeon with no combat.
  final int noCombatBonus;

  /// Dead end: no top prize, gold multiplied by this.
  final int deadEndGoldMultiplier;

  /// Gold = CR × rooms × this.
  final int goldPerCrPerRoom;

  /// Items at the top prize rarity, all in the ending room.
  final int topPrizes;

  /// Items one rarity below the top prize, rolled in this range.
  final int runnerUpMin;
  final int runnerUpMax;
  final Map<Rarity, List<String>> itemPools;

  SizeBand band(DungeonSize size) => sizes[size]!;

  /// Most rooms any size band may ask for (the grid caps out at 60×60).
  static const maxRoomsLimit = 100;

  /// Most loot items any size band may ask for.
  static const maxItemsLimit = 50;

  /// Highest loot score a score band may start at.
  static const maxScoreLimit = 200;

  /// Most top prizes or runner-ups per dungeon.
  static const maxPrizesLimit = 20;

  /// Most entries in one rarity's item pool, and the longest item name.
  static const maxPoolSize = 200;
  static const maxItemNameLength = 80;

  /// What is wrong with these rules, in plain words; empty when they are
  /// usable. Ranges must run low to high, and every number stays within
  /// the limits above, so rules read from a share code (or typed on the
  /// House rules page) can never ask the generator for a runaway amount of
  /// rooms or loot.
  List<String> validate() {
    final problems = <String>[];
    bool within(int v, int lo, int hi) => v >= lo && v <= hi;
    for (final size in DungeonSize.values) {
      final b = sizes[size];
      if (b == null) {
        problems.add('${size.label}: missing.');
        continue;
      }
      if (!within(b.minRooms, 1, maxRoomsLimit) ||
          !within(b.maxRooms, b.minRooms, maxRoomsLimit) ||
          !within(b.stepperMaxRooms, b.maxRooms, maxRoomsLimit)) {
        problems.add('${size.label}: rooms must run low to high, '
            '1–$maxRoomsLimit.');
      }
      if (!within(b.minItems, 0, maxItemsLimit) ||
          !within(b.maxItems, b.minItems, maxItemsLimit)) {
        problems.add('${size.label}: items must run low to high, '
            '0–$maxItemsLimit.');
      }
    }
    for (var i = 0; i < scoreBands.length; i++) {
      final s = scoreBands[i].minScore;
      if (!within(s, 0, maxScoreLimit) ||
          (i > 0 && s <= scoreBands[i - 1].minScore)) {
        problems.add('Score bands must rise, 0–$maxScoreLimit.');
        break;
      }
    }
    for (var i = 0; i < caps.length; i++) {
      final cr = caps[i].maxCr;
      if (!within(cr, 1, 30) || (i > 0 && cr <= caps[i - 1].maxCr)) {
        problems.add('Rarity caps must rise, CR 1–30.');
        break;
      }
    }
    if (!within(bossBonus, 0, 50) || !within(noCombatBonus, 0, 50)) {
      problems.add('Modifier bonuses must be 0–50.');
    }
    if (!within(deadEndGoldMultiplier, 1, 10)) {
      problems.add('Dead end gold multiplier must be 1–10.');
    }
    if (!within(goldPerCrPerRoom, 0, 10000)) {
      problems.add('Gold per CR per room must be 0–10000.');
    }
    if (!within(topPrizes, 0, maxPrizesLimit) ||
        !within(runnerUpMin, 0, maxPrizesLimit) ||
        !within(runnerUpMax, runnerUpMin, maxPrizesLimit)) {
      problems.add('Prize counts must run low to high, 0–$maxPrizesLimit.');
    }
    for (final pool in itemPools.values) {
      if (pool.length > maxPoolSize ||
          pool.any((n) => n.isEmpty || n.length > maxItemNameLength)) {
        problems.add('Item pools hold up to $maxPoolSize names of '
            '1–$maxItemNameLength characters.');
        break;
      }
    }
    // An empty pool would still generate (the loot calculator names the item
    // "Rare item"), but that is almost always a pool emptied by mistake.
    for (final rarity in rollableRarities) {
      if ((itemPools[rarity] ?? const []).isEmpty) {
        problems.add('Add at least one ${rarity.label} item.');
      }
    }
    return problems;
  }

  /// Every rarity some dungeon from CR 1 to 30 can drop under these rules:
  /// each score band's rarity after that CR's cap (when [topPrizes] is
  /// above zero), the rarity below it (when runner-ups can roll) and the
  /// one two below it (the rest). Lowest first. [validate] asks for at
  /// least one item in each of these pools.
  Set<Rarity> get rollableRarities {
    final out = <Rarity>{};
    final bandRarities = {for (final b in scoreBands) b.rarity};
    // A score below every band rolls Common.
    if (bandRarities.isEmpty) bandRarities.add(Rarity.common);
    for (var cr = 1; cr <= 30; cr++) {
      final cap = capForCr(cr);
      for (final r in bandRarities) {
        final top = cap != null && cap.index < r.index ? cap : r;
        if (topPrizes > 0) out.add(top);
        if (runnerUpMin > 0 || runnerUpMax > 0) out.add(top.lowered(1));
        out.add(top.lowered(2));
      }
    }
    return {
      for (final r in Rarity.values)
        if (out.contains(r)) r,
    };
  }

  /// Rules are equal when every number, band, cap and item pool matches
  /// (order of score bands, caps and pool entries included), so rules read
  /// back from [toJson] equal the rules that wrote it.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HouseRules &&
          bossBonus == other.bossBonus &&
          noCombatBonus == other.noCombatBonus &&
          deadEndGoldMultiplier == other.deadEndGoldMultiplier &&
          goldPerCrPerRoom == other.goldPerCrPerRoom &&
          topPrizes == other.topPrizes &&
          runnerUpMin == other.runnerUpMin &&
          runnerUpMax == other.runnerUpMax &&
          _mapEquals(sizes, other.sizes, (a, b) => a == b) &&
          _listEquals(scoreBands, other.scoreBands) &&
          _listEquals(caps, other.caps) &&
          _mapEquals(itemPools, other.itemPools, _listEquals);

  @override
  int get hashCode => Object.hash(
        bossBonus,
        noCombatBonus,
        deadEndGoldMultiplier,
        goldPerCrPerRoom,
        topPrizes,
        runnerUpMin,
        runnerUpMax,
        Object.hashAllUnordered(
            [for (final e in sizes.entries) Object.hash(e.key, e.value)]),
        Object.hashAll(scoreBands),
        Object.hashAll(caps),
        Object.hashAllUnordered([
          for (final e in itemPools.entries)
            Object.hash(e.key, Object.hashAll(e.value)),
        ]),
      );

  /// The rarity band a loot score lands in, before any cap.
  Rarity rarityForScore(int score) {
    ScoreBand? best;
    for (final b in scoreBands) {
      if (score >= b.minScore && (best == null || b.minScore > best.minScore)) {
        best = b;
      }
    }
    return best?.rarity ?? Rarity.common;
  }

  /// The highest top prize a CR allows, or null for no cap.
  Rarity? capForCr(int cr) {
    RarityCap? best;
    for (final c in caps) {
      if (cr <= c.maxCr && (best == null || c.maxCr < best.maxCr)) best = c;
    }
    return best?.cap;
  }

  /// "CR 1–4" style label for the cap band a CR falls in, or null.
  String? capRuleLabel(int cr) {
    final sorted = [...caps]..sort((a, b) => a.maxCr.compareTo(b.maxCr));
    var low = 1;
    for (final c in sorted) {
      if (cr <= c.maxCr) return 'CR $low–${c.maxCr}';
      low = c.maxCr + 1;
    }
    return null;
  }

  /// "CR 1–4" style label like [capRuleLabel], but a CR past the last cap
  /// row reads "CR 11+" instead of null (design: "CR 11+ has no rarity cap").
  String capRuleLabelOrOpen(int cr) {
    final label = capRuleLabel(cr);
    if (label != null) return label;
    final lastMax = caps.isEmpty
        ? 0
        : caps.map((c) => c.maxCr).reduce((a, b) => a > b ? a : b);
    return 'CR ${lastMax + 1}+';
  }

  /// One entry per score band, lowest first. Each band runs up to the next
  /// band's minimum minus one; the last runs up to [ceiling].
  List<LadderBand> scoreLadder({int ceiling = 32}) {
    final sorted = [...scoreBands]
      ..sort((a, b) => a.minScore.compareTo(b.minScore));
    final bands = <LadderBand>[];
    for (var i = 0; i < sorted.length; i++) {
      final min = sorted[i].minScore;
      final next = i + 1 < sorted.length ? sorted[i + 1].minScore - 1 : ceiling;
      // Rules being edited can hold two bands with the same minimum, or a
      // minimum above the ceiling; keep every band at least one score wide.
      bands.add(LadderBand(
          rarity: sorted[i].rarity, min: min, max: next < min ? min : next));
    }
    return bands;
  }

  /// Where a score sits along the ladder, 0 to 1, centred on its square.
  /// ladderPosition(9) is about 0.2419 with the defaults.
  /// Returns 0 when there are no score bands.
  double ladderPosition(int score, {int ceiling = 32}) {
    final ladder = scoreLadder(ceiling: ceiling);
    if (ladder.isEmpty || ceiling < ladder.first.min) return 0;
    final first = ladder.first.min;
    final clamped = score < first ? first : (score > ceiling ? ceiling : score);
    return (clamped - first + 0.5) / (ceiling - first + 1);
  }

  /// A copy with the given fields replaced; every other field is kept. The
  /// result's collections are fresh unmodifiable copies, so neither this
  /// rules object nor the caller's maps and lists are shared with it.
  HouseRules copyWith({
    Map<DungeonSize, SizeBand>? sizes,
    List<ScoreBand>? scoreBands,
    List<RarityCap>? caps,
    int? bossBonus,
    int? noCombatBonus,
    int? deadEndGoldMultiplier,
    int? goldPerCrPerRoom,
    int? topPrizes,
    int? runnerUpMin,
    int? runnerUpMax,
    Map<Rarity, List<String>>? itemPools,
  }) =>
      HouseRules(
        sizes: sizes ?? this.sizes,
        scoreBands: scoreBands ?? this.scoreBands,
        caps: caps ?? this.caps,
        bossBonus: bossBonus ?? this.bossBonus,
        noCombatBonus: noCombatBonus ?? this.noCombatBonus,
        deadEndGoldMultiplier:
            deadEndGoldMultiplier ?? this.deadEndGoldMultiplier,
        goldPerCrPerRoom: goldPerCrPerRoom ?? this.goldPerCrPerRoom,
        topPrizes: topPrizes ?? this.topPrizes,
        runnerUpMin: runnerUpMin ?? this.runnerUpMin,
        runnerUpMax: runnerUpMax ?? this.runnerUpMax,
        itemPools: itemPools ?? this.itemPools,
      );

  // ---------------------------------------------------------------------
  // Editing helpers for the House rules page (Rules.dc.html). None of them
  // throw: an edit that makes the rules unusable (a range running
  // backwards, a number past its limit) still returns rules, and
  // [validate] says what is wrong. An index out of range returns `this`.
  // ---------------------------------------------------------------------

  /// A copy with [size]'s band replaced (Size bands, lines 51-63).
  HouseRules withSizeBand(DungeonSize size, SizeBand band) =>
      copyWith(sizes: {...sizes, size: band});

  /// The Loot score bands table (lines 64-76), one row per score band in
  /// list order: each runs from its minimum to the next band's minimum
  /// minus one, and the last runs "and up" (max null). The defaults read
  /// 2–8, 9–14, 15–20, 21–27, 28+.
  List<ScoreRange> get scoreRanges => [
        for (var i = 0; i < scoreBands.length; i++)
          ScoreRange(
            rarity: scoreBands[i].rarity,
            min: scoreBands[i].minScore,
            max: i + 1 < scoreBands.length
                ? scoreBands[i + 1].minScore - 1
                : null,
          ),
      ];

  /// Sets row [index]'s minimum score ("Common score band, minimum"). The
  /// previous row's maximum follows, as `min - 1`, because a row's maximum
  /// is the next band's minimum minus one.
  HouseRules withScoreRangeMin(int index, int min) {
    if (index < 0 || index >= scoreBands.length) return this;
    final bands = [...scoreBands];
    bands[index] = ScoreBand(min, bands[index].rarity);
    return copyWith(scoreBands: bands);
  }

  /// Sets row [index]'s maximum score ("Common score band, maximum"): the
  /// next row's minimum becomes `max + 1`. The last row has no maximum
  /// ("and up"), so editing it returns `this`.
  HouseRules withScoreRangeMax(int index, int max) {
    if (index < 0 || index + 1 >= scoreBands.length) return this;
    final bands = [...scoreBands];
    bands[index + 1] = ScoreBand(max + 1, bands[index + 1].rarity);
    return copyWith(scoreBands: bands);
  }

  /// The Rarity cap table (lines 77-87): one row per [RarityCap] in list
  /// order, from 1 (first row) or the previous cap's CR plus one, up to the
  /// cap's CR; then, when the last cap stops below CR 30, an open row
  /// ("11 and up", "No cap"). A cap reaching CR 30 leaves no open row. The
  /// defaults read 1–4 Rare, 5–10 Very Rare, 11+ No cap.
  ///
  /// Row `i < caps.length` is `caps[i]`; the open row, if any, is
  /// `caps.length`.
  List<CapRow> get capRows {
    final rows = <CapRow>[];
    var low = 1;
    for (final c in caps) {
      rows.add(CapRow(minCr: low, maxCr: c.maxCr, cap: c.cap));
      low = c.maxCr + 1;
    }
    if (caps.isEmpty || caps.last.maxCr < 30) rows.add(CapRow(minCr: low));
    return rows;
  }

  /// Sets row [index]'s lowest CR ("Uncapped from CR" on the open row),
  /// which moves the previous row's maximum to `minCr - 1`. The first row
  /// always starts at CR 1, so `index` 0 returns `this` (show that field
  /// read-only). Moving the open row's start past 30 caps the previous
  /// row at 30, and the open row goes away.
  HouseRules withCapRowMin(int index, int minCr) {
    if (index <= 0 || index > caps.length) return this;
    final list = [...caps];
    list[index - 1] = RarityCap(minCr - 1, list[index - 1].cap);
    return copyWith(caps: list);
  }

  /// Sets capped row [index]'s highest CR, which moves the next row's
  /// minimum to `maxCr + 1`. The open row has no maximum, so its index
  /// returns `this`. Raising the last cap to 30 removes the open row.
  HouseRules withCapRowMax(int index, int maxCr) {
    if (index < 0 || index >= caps.length) return this;
    final list = [...caps];
    list[index] = RarityCap(maxCr, list[index].cap);
    return copyWith(caps: list);
  }

  /// Sets row [index]'s highest top prize ("Cap for CR 1 to 4: Rare").
  ///
  /// * A capped row and a rarity: changes that cap.
  /// * The open row and a rarity: caps it, adding `RarityCap(30, cap)`.
  /// * The last capped row and null ("No cap"): removes that cap, so its
  ///   CRs join the open row (which reopens if the cap reached CR 30).
  /// * Anything else returns `this`: the open row is already uncapped, and
  ///   a CR between two caps can't be uncapped (the next cap up would
  ///   apply), so offer "No cap" only on the last capped row and the open
  ///   row.
  HouseRules withCapRowRarity(int index, Rarity? cap) {
    if (index < 0 || index > caps.length) return this;
    final list = [...caps];
    if (index == caps.length) {
      // The open row (exists only when the last cap stops below 30).
      if (cap == null || capRows.length == caps.length) return this;
      list.add(RarityCap(30, cap));
    } else if (cap != null) {
      list[index] = RarityCap(list[index].maxCr, cap);
    } else if (index == caps.length - 1) {
      list.removeLast();
    } else {
      return this;
    }
    return copyWith(caps: list);
  }

  /// Adds [name] to the end of [rarity]'s pool (Item pools, lines
  /// 119-148). The name is trimmed; an empty name, one already in the pool
  /// (any case), one longer than [maxItemNameLength] or a full pool
  /// ([maxPoolSize]) returns `this` unchanged.
  HouseRules withPoolItemAdded(Rarity rarity, String name) {
    final trimmed = name.trim();
    final pool = itemPools[rarity] ?? const <String>[];
    final lower = trimmed.toLowerCase();
    if (trimmed.isEmpty ||
        trimmed.length > maxItemNameLength ||
        pool.length >= maxPoolSize ||
        pool.any((n) => n.toLowerCase() == lower)) {
      return this;
    }
    return copyWith(itemPools: {
      ...itemPools,
      rarity: [...pool, trimmed],
    });
  }

  /// Removes the item at [index] from [rarity]'s pool ("Remove Potion of
  /// Healing").
  HouseRules withPoolItemRemoved(Rarity rarity, int index) {
    final pool = itemPools[rarity] ?? const <String>[];
    if (index < 0 || index >= pool.length) return this;
    return copyWith(itemPools: {
      ...itemPools,
      rarity: [...pool]..removeAt(index),
    });
  }

  Map<String, Object?> toJson() => {
        'sizes': {
          for (final e in sizes.entries) e.key.name: e.value.toJson(),
        },
        'scoreBands': [for (final b in scoreBands) b.toJson()],
        'caps': [for (final c in caps) c.toJson()],
        'bossBonus': bossBonus,
        'noCombatBonus': noCombatBonus,
        'deadEndGoldMultiplier': deadEndGoldMultiplier,
        'goldPerCrPerRoom': goldPerCrPerRoom,
        'topPrizes': topPrizes,
        'runnerUpMin': runnerUpMin,
        'runnerUpMax': runnerUpMax,
        'itemPools': {
          for (final e in itemPools.entries) e.key.name: [...e.value],
        },
      };

  /// Reads rules saved by [toJson]. Anything missing falls back to the
  /// defaults, so older saves keep working when new rules are added.
  factory HouseRules.fromJson(Map<String, Object?> json) {
    final d = HouseRules.defaults();

    final sizes = Map<DungeonSize, SizeBand>.of(d.sizes);
    final sizesJson = json['sizes'];
    if (sizesJson is Map) {
      for (final size in DungeonSize.values) {
        final entry = sizesJson[size.name];
        if (entry is Map) {
          sizes[size] = SizeBand.fromJson(entry.cast<String, Object?>());
        }
      }
    }

    final bandsJson = json['scoreBands'];
    final bands = bandsJson is List
        ? [
            for (final b in bandsJson)
              if (b is Map) ScoreBand.fromJson(b.cast<String, Object?>()),
          ]
        : d.scoreBands;

    final capsJson = json['caps'];
    final caps = capsJson is List
        ? [
            for (final c in capsJson)
              if (c is Map) RarityCap.fromJson(c.cast<String, Object?>()),
          ]
        : d.caps;

    final pools = Map<Rarity, List<String>>.of(d.itemPools);
    final poolsJson = json['itemPools'];
    if (poolsJson is Map) {
      for (final rarity in Rarity.values) {
        final list = poolsJson[rarity.name];
        if (list is List) pools[rarity] = [for (final s in list) '$s'];
      }
    }

    return HouseRules(
      sizes: sizes,
      scoreBands: bands,
      caps: caps,
      bossBonus: _int(json['bossBonus'], d.bossBonus),
      noCombatBonus: _int(json['noCombatBonus'], d.noCombatBonus),
      deadEndGoldMultiplier:
          _int(json['deadEndGoldMultiplier'], d.deadEndGoldMultiplier),
      goldPerCrPerRoom: _int(json['goldPerCrPerRoom'], d.goldPerCrPerRoom),
      topPrizes: _int(json['topPrizes'], d.topPrizes),
      runnerUpMin: _int(json['runnerUpMin'], d.runnerUpMin),
      runnerUpMax: _int(json['runnerUpMax'], d.runnerUpMax),
      itemPools: pools,
    );
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b, bool Function(V, V) equals) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (!b.containsKey(e.key)) return false;
    if (!equals(e.value, b[e.key] as V)) return false;
  }
  return true;
}

int _int(Object? value, int fallback) =>
    value is num ? value.toInt() : fallback;

Rarity _rarity(Object? value, Rarity fallback) {
  for (final r in Rarity.values) {
    if (r.name == value) return r;
  }
  return fallback;
}

/// One rung of [HouseRules.scoreLadder]: scores [min]..[max] give [rarity].
class LadderBand {
  const LadderBand(
      {required this.rarity, required this.min, required this.max});

  /// Top prize rarity for scores in this band.
  final Rarity rarity;

  /// Lowest score in the band.
  final int min;

  /// Highest score in the band; for the last band, the ladder's ceiling.
  final int max;

  /// How many scores the band covers.
  int get width => max - min + 1;

  @override
  String toString() => 'LadderBand(${rarity.name}, $min-$max)';
}

/// One row of the Loot score bands table (Rules.dc.html lines 64-76):
/// scores [min]..[max] give a top prize of [rarity]. The last row's [max]
/// is null and reads "and up".
///
/// Rows come straight from [HouseRules.scoreBands] in list order, so a row
/// being edited can read backwards (min above max); [HouseRules.validate]
/// reports that.
class ScoreRange {
  const ScoreRange({required this.rarity, required this.min, this.max});

  /// Top prize rarity for scores in this row.
  final Rarity rarity;

  /// Lowest score in the row (the score band's minimum).
  final int min;

  /// Highest score in the row (next band's minimum minus one), or null for
  /// the last row, "and up".
  final int? max;

  @override
  bool operator ==(Object other) =>
      other is ScoreRange &&
      rarity == other.rarity &&
      min == other.min &&
      max == other.max;

  @override
  int get hashCode => Object.hash(rarity, min, max);

  @override
  String toString() => 'ScoreRange(${rarity.name}, $min–${max ?? 'and up'})';
}

/// One row of the Rarity cap table (Rules.dc.html lines 77-87): dungeons of
/// CR [minCr]..[maxCr] get a top prize no higher than [cap].
///
/// The last row can be open: [maxCr] null ("and up") and [cap] null
/// ("No cap"). See [HouseRules.capRows].
class CapRow {
  const CapRow({required this.minCr, this.maxCr, this.cap});

  /// Lowest CR in the row: 1 for the first row, else the previous row's
  /// maximum plus one.
  final int minCr;

  /// Highest CR in the row, or null for the open row ("and up").
  final int? maxCr;

  /// Highest top prize for the row, or null for "No cap".
  final Rarity? cap;

  /// True for the open "and up" row with no cap.
  bool get isOpen => maxCr == null;

  @override
  bool operator ==(Object other) =>
      other is CapRow &&
      minCr == other.minCr &&
      maxCr == other.maxCr &&
      cap == other.cap;

  @override
  int get hashCode => Object.hash(minCr, maxCr, cap);

  @override
  String toString() =>
      'CapRow($minCr–${maxCr ?? 'and up'}, ${cap?.name ?? 'no cap'})';
}
