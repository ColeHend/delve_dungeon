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

  int clampRooms(int rooms) => rooms < minRooms
      ? minRooms
      : (rooms > stepperMaxRooms ? stepperMaxRooms : rooms);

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

  Map<String, Object?> toJson() => {'minScore': minScore, 'rarity': rarity.name};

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

  Map<String, Object?> toJson() => {'maxCr': maxCr, 'cap': cap.name};

  factory RarityCap.fromJson(Map<String, Object?> json) => RarityCap(
        _int(json['maxCr'], 4),
        _rarity(json['cap'], Rarity.rare),
      );
}

/// Every number the generator uses. [HouseRules.defaults] is the table from
/// the design brief; the House rules screen edits a copy of it.
class HouseRules {
  const HouseRules({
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

  factory HouseRules.defaults() => const HouseRules(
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

int _int(Object? value, int fallback) => value is num ? value.toInt() : fallback;

Rarity _rarity(Object? value, Rarity fallback) {
  for (final r in Rarity.values) {
    if (r.name == value) return r;
  }
  return fallback;
}
