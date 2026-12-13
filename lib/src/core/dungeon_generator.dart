import 'dart:math' as math;

import 'house_rules.dart';
import 'layout_generator.dart';
import 'loot_calculator.dart';
import 'models.dart';
import 'names.dart';
import 'rng.dart';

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
    this.floors = 1,
  });

  /// Most floors a dungeon can have.
  static const int maxFloors = 5;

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

  /// Floors, 1..[maxFloors]. [rooms] and [size] describe one floor, so
  /// three floors of 8 rooms hold 24 rooms and roll the size's items three
  /// times.
  final int floors;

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
          lootNonce == other.lootNonce &&
          floors == other.floors;

  @override
  int get hashCode => Object.hash(cr, size, rooms, danger, boss, noCombat,
      deadEnd, gridWidth, gridHeight, seed, lootNonce, floors);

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
    int? floors,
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
        floors: floors ?? this.floors,
      );

  /// Switches size and pulls the room count into the new size's range.
  DungeonParams withSize(DungeonSize size, HouseRules rules) =>
      copyWith(size: size, rooms: rules.band(size).clampRooms(rooms));

  /// The settings as JSON. `floors` is left out when it is 1, so a
  /// one-floor dungeon's JSON (and its `DELVE1.` share code) is exactly what
  /// it was before floors existed.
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
        if (floors != 1) 'floors': floors,
      };

  /// Reads [toJson]. A missing value takes the default; grid sides are
  /// pulled into [minGrid]..[maxGrid] and floors into 1..[maxFloors].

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
      floors: readInt('floors', d.floors).clamp(1, maxFloors),
    );
  }
}

/// A dungeon: its settings, name, floors and loot.
class Dungeon {
  /// [floors] must not be empty; the list is copied and frozen.
  Dungeon({
    required this.params,
    required this.name,
    required List<DungeonLayout> floors,
    required this.loot,
    this.custom = false,
  })  : assert(floors.isNotEmpty),
        floors = List.unmodifiable(floors);

  final DungeonParams params;
  final String name;

  /// The floors, top first. Room numbers are unique across them.
  final List<DungeonLayout> floors;
  final LootResult loot;

  /// True for a map that was not built from [params] alone (hand-edited or
  /// started blank). Generated dungeons are false.
  final bool custom;

  /// The top floor. A one-floor dungeon's whole map.
  DungeonLayout get layout => floors.first;

  /// Rooms placed on every floor.
  int get totalRooms {
    var n = 0;
    for (final f in floors) {
      n += f.placedRooms;
    }
    return n;
  }

  /// True when any floor is short of the rooms asked for.
  bool get crowded => floors.any((f) => f.crowded);

  /// The room numbered [n] on any floor, with the floor's index (0 is the
  /// top floor), or null if no floor has it.
  ({int floor, Room room})? roomByNumber(int n) {
    for (var i = 0; i < floors.length; i++) {
      final room = floors[i].roomByNumberOrNull(n);
      if (room != null) return (floor: i, room: room);
    }
    return null;
  }

  /// The index of the floor holding room [roomNumber], or null.
  int? floorOf(int roomNumber) => roomByNumber(roomNumber)?.floor;

  /// The dungeon's final room, where the top prize and the boss go: its
  /// [RoomKind.end] room (deepest floor first), else the highest-numbered
  /// room on the deepest floor that has rooms (the only room of a one-room
  /// dungeon), else null when no floor has rooms.
  /// A custom dungeon goes by list order instead of the highest number (the
  /// last room on that floor), so renumbering never moves the final room.
  Room? get finalRoom => _finalRoomOf(floors, custom: custom);

  /// "CR 6 · Large · 8 rooms · Horde", or with several floors
  /// "CR 6 · Large · 3 floors · 24 rooms · Horde".
  String get summary => 'CR ${params.cr} · ${params.size.label} · '
      '${floors.length > 1 ? '${floors.length} floors · ' : ''}'
      '$totalRooms rooms · ${params.danger.label}';

  /// [summary] plus the grid: "CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)"
  String get meta => '$summary · ${layout.width}×${layout.height} '
      '(${layout.width * 5}×${layout.height * 5} ft)';

  /// The room's label for lists and sheets. The ending room reads as
  /// Boss lair, Dead end or Final vault depending on the modifiers; every
  /// other kind, stairs down and landing included, reads as its
  /// [RoomKind.label].
  String roomLabel(Room room) {
    if (room.kind != RoomKind.end) return room.kind.label;
    if (params.bossApplies) return 'Boss lair';
    if (params.deadEnd) return 'Dead end';
    return 'Final vault';
  }
}

Room? _finalRoomOf(List<DungeonLayout> floors, {required bool custom}) {
  for (var i = floors.length - 1; i >= 0; i--) {
    final end = floors[i].endingRoom;
    if (end != null) return end;
  }
  for (var i = floors.length - 1; i >= 0; i--) {
    final rooms = floors[i].rooms;
    if (rooms.isEmpty) continue;
    // A materialised floor is sorted by number and AddRoom appends the next
    // number, so the last room is the highest-numbered one until Renumber
    // changes numbers, which must not move the top prize.
    if (custom) return rooms.last;
    var best = rooms.first;
    for (final r in rooms) {
      if (r.number > best.number) best = r;
    }
    return best;
  }
  return null;
}

/// Builds dungeons with one set of house rules.
class DungeonGenerator {
  DungeonGenerator(
      {HouseRules? rules, this.layoutGenerator = const LayoutGenerator()})
      : rules = rules ?? HouseRules.defaults();

  final HouseRules rules;
  final LayoutGenerator layoutGenerator;

  /// Builds every floor of [params]. Floor k uses `floorSeed(seed, k)`,
  /// numbers its rooms on from the floors above and builds its landing
  /// around the stairs down of floor k - 1. The top floor of a one-floor
  /// dungeon is exactly the layout floors-less versions built.
  ///
  /// A [DungeonParams.floors] outside 1..[DungeonParams.maxFloors] is
  /// pulled into that range (and the dungeon's params say so).
  Dungeon generate(DungeonParams params) {
    if (params.floors < 1 || params.floors > DungeonParams.maxFloors) {
      params = params.copyWith(
          floors: params.floors.clamp(1, DungeonParams.maxFloors));
    }
    final floors = <DungeonLayout>[];
    var placed = 0;
    for (var k = 0; k < params.floors; k++) {
      final layout = layoutGenerator.generate(
        width: params.gridWidth,
        height: params.gridHeight,
        rooms: params.rooms,
        seed: floorSeed(params.seed, k),
        danger: params.danger,
        floor: k,
        numberOffset: placed,
        arrival: k == 0 ? null : floors[k - 1].stairsDown,
        hasFloorBelow: k < params.floors - 1,
      );
      floors.add(layout);
      placed += layout.placedRooms;
    }
    return _assemble(params, floors, custom: false);
  }

  /// The one entry point for a dungeon: generates [params] when [floors] is
  /// null, otherwise builds a custom dungeon over [floors] (as given, never
  /// regenerated) with loot rolled from them and the name from the seed.
  /// Loot for custom floors cycles through each floor's rooms in list order
  /// (see `materialise`), not number order.
  ///
  /// [floors] must not be empty and must hold [DungeonParams.floors] floors.
  Dungeon build(DungeonParams params, {List<DungeonLayout>? floors}) {
    if (floors == null) return generate(params);
    assert(floors.isNotEmpty, 'a dungeon needs at least one floor');
    assert(floors.length == params.floors,
        'params.floors (${params.floors}) must match ${floors.length} floors');
    return _assemble(params, floors, custom: true);
  }

  /// New items, same map.
  Dungeon rerollLoot(Dungeon dungeon) => _assemble(
      dungeon.params.copyWith(lootNonce: dungeon.params.lootNonce + 1),
      dungeon.floors,
      custom: dungeon.custom,
      name: dungeon.name);

  /// Recomputes loot only, e.g. after toggling a modifier or changing CR,
  /// which never move rooms. A change to the grid, rooms, seed, danger or
  /// floors regenerates a generated dungeon. A custom dungeon is never
  /// regenerated here: it keeps its floors and only its loot is rebuilt,
  /// and its [DungeonParams.floors] stays the number of floors it has.
  Dungeon withParams(Dungeon dungeon, DungeonParams params) {
    if (dungeon.custom) {
      return _assemble(
          params.copyWith(floors: dungeon.floors.length), dungeon.floors,
          custom: true);
    }
    final sameMap = params.gridWidth == dungeon.params.gridWidth &&
        params.gridHeight == dungeon.params.gridHeight &&
        params.rooms == dungeon.params.rooms &&
        params.seed == dungeon.params.seed &&
        params.danger == dungeon.params.danger &&
        params.floors == dungeon.params.floors;
    if (!sameMap) return generate(params);
    return _assemble(params, dungeon.floors, custom: false, name: dungeon.name);
  }

  /// The loot [generate] would roll for [params], assuming all
  /// [DungeonParams.rooms] fit on every floor. Lets the UI show the loot
  /// score and top rarity live without building a layout. Placement is not
  /// meaningful here; the score, item count and gold are.
  LootResult previewLoot(DungeonParams params) =>
      _calc(params, params.rooms * params.floors);

  Dungeon _assemble(DungeonParams params, List<DungeonLayout> floors,
          {required bool custom, String? name}) =>
      Dungeon(
        params: params,
        name: name ?? dungeonName(params.seed),
        floors: floors,
        loot: _lootFor(params, floors, custom: custom),
        custom: custom,
      );

  /// Loot over every floor: the top prize in the final room, the rest
  /// cycling through every other room except the dungeon's entrance.
  LootResult _lootFor(DungeonParams p, List<DungeonLayout> floors,
      {required bool custom}) {
    final finalRoom = _finalRoomOf(floors, custom: custom)?.number;
    final entrance = floors.first.entrance?.number;
    // Floor by floor. A generated floor stores rooms in placement order but
    // numbers them by depth, and loot has always cycled through rooms in
    // number order, so sorting by number keeps one-floor loot exactly as it
    // was. A custom floor goes by list order instead: materialising a
    // generated map sorts its rooms by number (so its loot stays put), and
    // after that renumbering changes numbers but not list order, so items
    // stay in the same physical rooms.
    final placeIn = <int>[
      for (final f in floors)
        for (final r in custom ? f.rooms : f.roomsByNumber)
          if (r.number != entrance && r.number != finalRoom) r.number,
    ];
    var n = 0;
    for (final f in floors) {
      n += f.placedRooms;
    }
    return LootCalculator(rules).calculate(
      cr: p.cr,
      size: p.size,
      roomCount: n,
      boss: p.bossApplies,
      noCombat: p.noCombatApplies,
      deadEnd: p.deadEnd,
      seed: p.seed,
      lootNonce: p.lootNonce,
      floors: floors.length,
      placeIn: placeIn,
      topRoom: finalRoom,
    );
  }

  LootResult _calc(DungeonParams p, int roomCount) =>
      LootCalculator(rules).calculate(
        cr: p.cr,
        size: p.size,
        roomCount: roomCount,
        boss: p.bossApplies,
        noCombat: p.noCombatApplies,
        deadEnd: p.deadEnd,
        seed: p.seed,
        lootNonce: p.lootNonce,
        floors: p.floors,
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
