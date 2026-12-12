import 'dart:math' as math;

import 'house_rules.dart';
import 'layout_generator.dart';
import 'loot_calculator.dart';
import 'models.dart';
import 'names.dart';

/// The settings on the generator panel.
class DungeonParams {
  const DungeonParams({
    this.cr = 6,
    this.size = DungeonSize.large,
    this.rooms = 8,
    this.danger = Danger.horde,
    this.boss = true,
    this.noCombat = false,
    this.deadEnd = false,
    this.gridWidth = 25,
    this.gridHeight = 25,
    this.seed = 2013003182,
    this.lootNonce = 0,
  });

  /// Smallest grid side the generator panel accepts, in squares.
  static const int minGrid = 10;

  /// Largest grid side the generator panel accepts, in squares.
  static const int maxGrid = 60;

  /// Pulls a grid side into [minGrid]..[maxGrid].
  static int clampGrid(int value) => value.clamp(minGrid, maxGrid);

  final int cr;
  final DungeonSize size;

  /// Rooms asked for. The map may fit fewer; see [DungeonLayout.crowded].
  final int rooms;
  final Danger danger;
  final bool boss;
  final bool noCombat;
  final bool deadEnd;

  /// Grid size in 5 ft squares.
  final int gridWidth;
  final int gridHeight;

  /// Unsigned 32-bit seed. Show it with [formatSeed].
  final int seed;

  /// Bumped by "Reroll items": new loot, same map.
  final int lootNonce;

  /// No combat only counts for puzzle and trap dungeons.
  bool get noCombatApplies => noCombat && danger.allowsNoCombat;

  /// A boss means a fight, so it can't stack with No combat.
  bool get bossApplies => boss && !noCombatApplies;

  /// Whether the map shows the boss skull on the ending room. A dead end
  /// has no boss lair on the map even though a boss still counts for loot,
  /// so this is narrower than [bossApplies].
  bool get showsBossMarker => bossApplies && !deadEnd;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DungeonParams &&
          cr == other.cr &&
          size == other.size &&
          rooms == other.rooms &&
          danger == other.danger &&
          boss == other.boss &&
          noCombat == other.noCombat &&
          deadEnd == other.deadEnd &&
          gridWidth == other.gridWidth &&
          gridHeight == other.gridHeight &&
          seed == other.seed &&
          lootNonce == other.lootNonce;

  @override
  int get hashCode => Object.hash(cr, size, rooms, danger, boss, noCombat,
      deadEnd, gridWidth, gridHeight, seed, lootNonce);

  DungeonParams copyWith({
    int? cr,
    DungeonSize? size,
    int? rooms,
    Danger? danger,
    bool? boss,
    bool? noCombat,
    bool? deadEnd,
    int? gridWidth,
    int? gridHeight,
    int? seed,
    int? lootNonce,
  }) =>
      DungeonParams(
        cr: cr ?? this.cr,
        size: size ?? this.size,
        rooms: rooms ?? this.rooms,
        danger: danger ?? this.danger,
        boss: boss ?? this.boss,
        noCombat: noCombat ?? this.noCombat,
        deadEnd: deadEnd ?? this.deadEnd,
        gridWidth: gridWidth ?? this.gridWidth,
        gridHeight: gridHeight ?? this.gridHeight,
        seed: seed ?? this.seed,
        lootNonce: lootNonce ?? this.lootNonce,
      );

  /// Switches size and pulls the room count into the new size's range.
  DungeonParams withSize(DungeonSize size, HouseRules rules) =>
      copyWith(size: size, rooms: rules.band(size).clampRooms(rooms));

  Map<String, Object?> toJson() => {
        'cr': cr,
        'size': size.name,
        'rooms': rooms,
        'danger': danger.name,
        'boss': boss,
        'noCombat': noCombat,
        'deadEnd': deadEnd,
        'gridWidth': gridWidth,
        'gridHeight': gridHeight,
        'seed': seed,
        'lootNonce': lootNonce,
      };

  factory DungeonParams.fromJson(Map<String, Object?> json) {
    const d = DungeonParams();
    int readInt(String key, int fallback) {
      final v = json[key];
      return v is num ? v.toInt() : fallback;
    }

    bool readBool(String key, bool fallback) {
      final v = json[key];
      return v is bool ? v : fallback;
    }

    return DungeonParams(
      cr: readInt('cr', d.cr),
      size: DungeonSize.values
          .firstWhere((s) => s.name == json['size'], orElse: () => d.size),
      rooms: readInt('rooms', d.rooms),
      danger: Danger.values
          .firstWhere((x) => x.name == json['danger'], orElse: () => d.danger),
      boss: readBool('boss', d.boss),
      noCombat: readBool('noCombat', d.noCombat),
      deadEnd: readBool('deadEnd', d.deadEnd),
      gridWidth: clampGrid(readInt('gridWidth', d.gridWidth)),
      gridHeight: clampGrid(readInt('gridHeight', d.gridHeight)),
      seed: readInt('seed', d.seed),
      lootNonce: readInt('lootNonce', d.lootNonce),
    );
  }
}

/// A generated dungeon: its settings, name, map and loot.
class Dungeon {
  const Dungeon({
    required this.params,
    required this.name,
    required this.layout,
    required this.loot,
  });

  final DungeonParams params;
  final String name;
  final DungeonLayout layout;
  final LootResult loot;

  /// "CR 6 · Large · 8 rooms · Horde"
  String get summary => 'CR ${params.cr} · ${params.size.label} · '
      '${layout.placedRooms} rooms · ${params.danger.label}';

  /// [summary] plus the grid: "CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)"
  String get meta => '$summary · ${layout.width}×${layout.height} '
      '(${layout.width * 5}×${layout.height * 5} ft)';

  /// The room's label for lists and sheets. The ending room reads as
  /// Boss lair, Dead end or Final vault depending on the modifiers.
  String roomLabel(Room room) {
    if (room.kind != RoomKind.end) return room.kind.label;
    if (params.bossApplies) return 'Boss lair';
    if (params.deadEnd) return 'Dead end';
    return 'Final vault';
  }
}

/// Builds dungeons with one set of house rules.
class DungeonGenerator {
  DungeonGenerator(
      {HouseRules? rules, this.layoutGenerator = const LayoutGenerator()})
      : rules = rules ?? HouseRules.defaults();

  final HouseRules rules;
  final LayoutGenerator layoutGenerator;

  Dungeon generate(DungeonParams params) {
    final layout = layoutGenerator.generate(
      width: params.gridWidth,
      height: params.gridHeight,
      rooms: params.rooms,
      seed: params.seed,
      danger: params.danger,
    );
    return Dungeon(
      params: params,
      name: dungeonName(params.seed),
      layout: layout,
      loot: _loot(params, layout.placedRooms),
    );
  }

  /// New items, same map.
  Dungeon rerollLoot(Dungeon dungeon) {
    final params =
        dungeon.params.copyWith(lootNonce: dungeon.params.lootNonce + 1);
    return Dungeon(
      params: params,
      name: dungeon.name,
      layout: dungeon.layout,
      loot: _loot(params, dungeon.layout.placedRooms),
    );
  }

  /// Recomputes loot only, e.g. after toggling a modifier or changing CR,
  /// which never move rooms.
  Dungeon withParams(Dungeon dungeon, DungeonParams params) {
    final sameMap = params.gridWidth == dungeon.params.gridWidth &&
        params.gridHeight == dungeon.params.gridHeight &&
        params.rooms == dungeon.params.rooms &&
        params.seed == dungeon.params.seed &&
        params.danger == dungeon.params.danger;
    if (!sameMap) return generate(params);
    return Dungeon(
      params: params,
      name: dungeon.name,
      layout: dungeon.layout,
      loot: _loot(params, dungeon.layout.placedRooms),
    );
  }

  /// The loot [generate] would roll for [params], assuming all
  /// [DungeonParams.rooms] fit on the map. Lets the UI show the loot score
  /// and top rarity live without building a layout.
  LootResult previewLoot(DungeonParams params) => _loot(params, params.rooms);

  LootResult _loot(DungeonParams p, int roomCount) =>
      LootCalculator(rules).calculate(
        cr: p.cr,
        size: p.size,
        roomCount: roomCount,
        boss: p.bossApplies,
        noCombat: p.noCombatApplies,
        deadEnd: p.deadEnd,
        seed: p.seed,
        lootNonce: p.lootNonce,
      );

  /// A fresh random seed.
  static int randomSeed([math.Random? random]) =>
      (random ?? math.Random()).nextInt(0x100000000);
}

/// The smallest square grid likely to fit [requestedRooms], for the
/// "only 12 of 18 rooms fit" warning.
int suggestedGridSize(int requestedRooms) =>
    math.min(60, math.max(30, (math.sqrt(requestedRooms * 55) / 5).ceil() * 5));

/// Column letters for map edges: A..Z, then AA, AB...
String columnLabel(int index) {
  const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  if (index < 26) return letters[index];
  return letters[index ~/ 26 - 1] + letters[index % 26];
}

/// "77FB·FDAE"
String formatSeed(int seed) {
  final hex =
      (seed & 0xFFFFFFFF).toRadixString(16).toUpperCase().padLeft(8, '0');
  return '${hex.substring(0, 4)}·${hex.substring(4)}';
}

/// "1,200 gp"
String formatGp(int gp) {
  final digits = gp.abs().toString();
  final out = StringBuffer(gp < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '$out gp';
}

/// Reads a seed typed or pasted as hex, with or without the dot.
int? parseSeed(String text) {
  final hex = text.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (hex.isEmpty || hex.length > 8) return null;
  return int.tryParse(hex, radix: 16);
}
