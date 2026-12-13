import 'dart:convert';

import 'dungeon_generator.dart';
import 'house_rules.dart';
import 'models.dart';

/// What [ShareCode.parse] found in pasted text: a full share code or a bare
/// seed.
sealed class ParsedShare {
  const ParsedShare();
}

/// A full share code: the settings and the house rules that built the
/// dungeon. Generating [params] with [rules] rebuilds the exact same
/// dungeon (map, name and loot).
final class ShareCodeContent extends ParsedShare {
  /// Creates the decoded content of a share code.
  const ShareCodeContent(
      {required this.params,
      required this.rules,
      this.floors,
      this.blank = false});

  /// The generator settings, seed and loot nonce included.
  final DungeonParams params;

  /// The house rules the sender's dungeon was built with.
  final HouseRules rules;

  /// The sender's hand-edited map, one layout per floor (built with
  /// [DungeonLayout.fromParts]), or null when the map is generated from
  /// [params]. Rebuild with `DungeonGenerator(rules: rules).build(params,
  /// floors: floors)`.
  final List<DungeonLayout>? floors;

  /// Whether the sender's map started blank, so floors added to it start
  /// empty too. Only ever true with [floors].
  final bool blank;
}

/// A seed on its own ("77FB·FDAE", "77fbfdae" or decimal "2013003182").
/// Apply it to the current settings; it carries no other settings or rules.
final class BareSeed extends ParsedShare {
  /// Creates a parsed bare seed.
  const BareSeed(this.seed);

  /// Unsigned 32-bit seed.
  final int seed;
}

/// Encodes a dungeon's settings and house rules as one line of text to
/// paste into chat, and reads it back.
///
/// Format: `DELVE1.` followed by the base64url (no `=` padding) of the UTF-8
/// JSON `{"v":1,"params":<DungeonParams.toJson>,"rules":<HouseRules.toJson>}`.
/// A one-floor dungeon always writes this, byte for byte as before floors
/// existed; its params never hold a `floors` key.
///
/// A dungeon with several floors writes `DELVE2.` and the same base64url
/// JSON with `"v":2` and `floors` (1..[DungeonParams.maxFloors]) in its
/// params. The two prefixes never cross: a `DELVE1.` code must hold `v` 1
/// and a `DELVE2.` code `v` 2.
///
/// A custom (hand-edited or blank) dungeon writes `DELVE2.` with `floors`
/// in its params (1 included) and a `"map"`: a list with one object per
/// floor, top first:
/// - `"rooms"`: `[[number, x, y, width, height, "kind"], …]` in list
///   order, kind as the [RoomKind] name;
/// - `"corridors"`: one string per row, the run lengths of corridor cells
///   in base 36 joined by `.`, alternating rock, corridor, rock… and
///   starting with rock (so the first run may be `0`), without the
///   trailing rock run; `""` for a row with no corridor;
/// - `"openings"`: `[[x, y, v, "type"], …]` where `v` is 1 for a vertical
///   edge and 0 for a horizontal one, type as the [DoorType] name;
/// - `"traps"`: `[[x, y], …]`;
/// - `"stairs"` and `"down"`: `[x, y]` or null.
///
/// A custom map that started blank also writes `"blank":true` beside
/// `"map"` (never without it), so floors added after a paste start empty.
abstract final class ShareCode {
  /// Marks text as a version 1 share code. Matched case-insensitively.
  static const prefix = 'DELVE1.';

  /// The JSON format version inside a [prefix] code.
  static const version = 1;

  /// Marks text as a version 2 share code (several floors or a custom
  /// map). Matched
  /// case-insensitively.
  static const prefix2 = 'DELVE2.';

  /// The JSON format version inside a [prefix2] code.
  static const version2 = 2;

  /// Highest room count a share code may ask for. The generator panel stops
  /// far below this; anything higher is not a code this app wrote.
  static const maxRooms = 100;

  /// Highest challenge rating the generator offers.
  static const maxCr = 30;

  /// Encodes [params] and [rules] as a share code: [prefix] for one floor,
  /// [prefix2] for several. Pass a custom dungeon's [floors] (one per
  /// [DungeonParams.floors]) to carry its map; that is always a [prefix2]
  /// code, even for one floor. [blank] marks such a map as one that
  /// started blank ([ShareCodeContent.blank]); it is ignored without
  /// [floors].
  static String encode(DungeonParams params, HouseRules rules,
      {List<DungeonLayout>? floors, bool blank = false}) {
    assert(floors == null || floors.length == params.floors,
        'params.floors (${params.floors}) must match ${floors.length} floors');
    final v1 = params.floors == 1 && floors == null;
    final json = jsonEncode({
      'v': v1 ? version : version2,
      // toJson writes floors only when there are several; a version 2 code
      // always holds it.
      'params':
          v1 ? params.toJson() : {...params.toJson(), 'floors': params.floors},
      'rules': rules.toJson(),
      if (floors != null) 'map': [for (final f in floors) _floorJson(f)],
      if (floors != null && blank) 'blank': true,
    });
    final body = base64Url.encode(utf8.encode(json)).replaceAll('=', '');
    return '${v1 ? prefix : prefix2}$body';
  }

  /// Reads pasted [text]: a share code, a bare seed, or neither (null).
  ///
  /// Whitespace and newlines around the text are ignored, and so is
  /// whitespace inside a code (chat apps wrap long lines). The prefix may be
  /// in any case, and the base64 padding may be missing.
  ///
  /// Text without the prefix is tried as a seed: hex with or without the
  /// dot ("77FB·FDAE", "77fbfdae", see [parseSeed]) or a decimal number of
  /// 9 or 10 digits up to 4294967295 ("2013003182"). Text with anything but
  /// hex digits and separators (`·`, `.`, `-`, `_`, `:`, spaces) is not a
  /// seed, so "hello" is null even though [parseSeed] would read its `e`.
  ///
  /// Never throws. Returns null for a malformed code: bad base64, text that
  /// is not JSON, a version other than the prefix's (1 for [prefix], 2 for
  /// [prefix2]), a `floors` key or a `map` in a version 1 code, a version 2
  /// code without `floors` in 1..[DungeonParams.maxFloors], a `map` that is
  /// not exactly what [encode] writes (see [ShareCode]: one floor per
  /// `floors`, rooms inside the grid without overlaps, numbers unique
  /// across the dungeon, at most [maxRooms] rooms a floor, the unique room
  /// kinds where they belong, corridors only on rock, openings only between
  /// two different walkable regions, traps and stairs only on floor, no
  /// unknown keys), missing `params` or `rules`, or
  /// params that are wrong or out of range: an unknown size or danger, a
  /// field of the wrong type, CR outside 1..[maxCr], rooms outside
  /// 1..[maxRooms], a grid side outside [DungeonParams.minGrid]..
  /// [DungeonParams.maxGrid], a seed outside 0..0xFFFFFFFF or a negative
  /// loot nonce. [DungeonParams.fromJson] alone would clamp the grid and
  /// default unknown values, which builds a different dungeon than the one
  /// shared; a code exists to rebuild the exact same one, so a code this app
  /// could not have written is rejected rather than repaired.
  ///
  /// The rules object is read with [HouseRules.fromJson], which fills any
  /// missing rule from the defaults, like a save from an older version.
  static ParsedShare? parse(String text) {
    try {
      final trimmed = text.trim();
      if (trimmed.length >= prefix.length &&
          trimmed.substring(0, prefix.length).toUpperCase() == prefix) {
        return _parseCode(trimmed.substring(prefix.length), version);
      }
      if (trimmed.length >= prefix2.length &&
          trimmed.substring(0, prefix2.length).toUpperCase() == prefix2) {
        return _parseCode(trimmed.substring(prefix2.length), version2);
      }
      return _parseBareSeed(trimmed);
    } catch (_) {
      return null;
    }
  }

  // Hex digit groups with single separators between them, so "-1" or
  // "1-" is not a seed.
  static final _seedChars =
      RegExp(r'^[0-9A-Fa-f]+(?:[·.\-_:\s]+[0-9A-Fa-f]+)*$');
  static final _separators = RegExp(r'[·.\-_:\s]');
  static final _digits = RegExp(r'^[0-9]+$');

  static BareSeed? _parseBareSeed(String text) {
    if (text.isEmpty || !_seedChars.hasMatch(text)) return null;
    final bare = text.replaceAll(_separators, '');
    if (bare.isEmpty) return null;
    if (bare.length > 8) {
      if (bare.length > 10 || !_digits.hasMatch(bare)) return null;
      final value = int.parse(bare);
      return value <= 0xFFFFFFFF ? BareSeed(value) : null;
    }
    final seed = parseSeed(bare);
    return seed == null ? null : BareSeed(seed);
  }

  static ShareCodeContent? _parseCode(String body, int expectedVersion) {
    var b64 = body
        .replaceAll(RegExp(r'\s'), '')
        .replaceAll('+', '-')
        .replaceAll('/', '_')
        .replaceAll('=', '');
    if (b64.isEmpty || b64.length % 4 == 1) return null;
    b64 = b64.padRight(b64.length + (4 - b64.length % 4) % 4, '=');
    final decoded = jsonDecode(utf8.decode(base64Url.decode(b64)));
    if (decoded is! Map || decoded['v'] != expectedVersion) return null;
    // Only version 2 carries a map.
    if (expectedVersion == version && decoded.containsKey('map')) return null;
    final paramsJson = decoded['params'];
    final rulesJson = decoded['rules'];
    if (paramsJson is! Map || rulesJson is! Map) return null;
    final int floors;
    if (expectedVersion == version) {
      // Version 1 never writes floors.
      if (paramsJson.containsKey('floors')) return null;
      floors = 1;
    } else {
      final f = paramsJson['floors'];
      if (f is! int || f < 1 || f > DungeonParams.maxFloors) return null;
      floors = f;
    }
    final params = _readParams(paramsJson.cast<String, Object?>(), floors);
    if (params == null) return null;
    final rules = HouseRules.fromJson(rulesJson.cast<String, Object?>());
    // Rules this app could not have written (runaway item counts, ranges
    // running backwards) are refused like out-of-range params.
    if (rules.validate().isNotEmpty) return null;
    // "blank" only ever comes with a map, as a bool.
    final blank = decoded['blank'];
    if (decoded.containsKey('blank') &&
        (blank is! bool || !decoded.containsKey('map'))) {
      return null;
    }
    if (!decoded.containsKey('map')) {
      return ShareCodeContent(params: params, rules: rules);
    }
    final map = _readMap(decoded['map'], params);
    if (map == null) return null;
    return ShareCodeContent(
        params: params, rules: rules, floors: map, blank: blank == true);
  }

  static const _floorKeys = {
    'rooms',
    'corridors',
    'openings',
    'traps',
    'stairs',
    'down',
  };

  static Map<String, Object?> _floorJson(DungeonLayout l) {
    final openings = l.openings.values.toList()
      ..sort((a, b) {
        var c = a.y.compareTo(b.y);
        if (c != 0) return c;
        c = a.x.compareTo(b.x);
        if (c != 0) return c;
        return (a.vertical ? 1 : 0).compareTo(b.vertical ? 1 : 0);
      });
    List<int>? point(GridPoint? p) => p == null ? null : [p.x, p.y];
    return {
      'rooms': [
        for (final r in l.rooms)
          [r.number, r.x, r.y, r.width, r.height, r.kind.name],
      ],
      'corridors': [for (var y = 0; y < l.height; y++) _corridorRow(l, y)],
      'openings': [
        for (final o in openings) [o.x, o.y, o.vertical ? 1 : 0, o.type.name],
      ],
      'traps': [for (final t in l.traps) point(t)],
      'stairs': point(l.stairs),
      'down': point(l.stairsDown),
    };
  }

  /// Row [y]'s corridor cells as base-36 run lengths: rock, corridor,
  /// rock… without the trailing rock run.
  static String _corridorRow(DungeonLayout l, int y) {
    final runs = <int>[];
    var corridor = false;
    var length = 0;
    for (var x = 0; x < l.width; x++) {
      final c = l.cellAt(x, y) == DungeonLayout.corridorCell;
      if (c != corridor) {
        runs.add(length);
        length = 0;
        corridor = c;
      }
      length++;
    }
    if (corridor) runs.add(length);
    return runs.map((r) => r.toRadixString(36)).join('.');
  }

  static final _run = RegExp(r'^(0|[1-9a-z][0-9a-z]?)$');

  static List<DungeonLayout>? _readMap(Object? map, DungeonParams params) {
    if (map is! List || map.length != params.floors) return null;
    final w = params.gridWidth;
    final h = params.gridHeight;
    final last = map.length - 1;
    final numbers = <int>{};
    var entrances = 0;
    var ends = 0;
    bool inside(int x, int y) => x >= 0 && y >= 0 && x < w && y < h;
    final out = <DungeonLayout>[];
    for (var k = 0; k < map.length; k++) {
      final f = map[k];
      if (f is! Map ||
          f.length != _floorKeys.length ||
          !_floorKeys.every(f.containsKey)) {
        return null;
      }
      const rock = DungeonLayout.rockCell;
      const corridor = DungeonLayout.corridorCell;
      final grid = List<List<int>>.generate(h, (_) => List.filled(w, rock));

      final roomsJson = f['rooms'];
      if (roomsJson is! List || roomsJson.length > maxRooms) return null;
      final rooms = <Room>[];
      var landings = 0;
      var descents = 0;
      for (final e in roomsJson) {
        if (e is! List || e.length != 6) return null;
        final [n, x, y, rw, rh, kindName] = e;
        if (n is! int || x is! int || y is! int || rw is! int || rh is! int) {
          return null;
        }
        RoomKind? kind;
        for (final kk in RoomKind.values) {
          if (kk.name == kindName) kind = kk;
        }
        if (kind == null || n < 1 || n > 0x7FFFFFFF || !numbers.add(n)) {
          return null;
        }
        // Compared without adding, so huge values can't overflow past it.
        if (rw < 1 ||
            rh < 1 ||
            x < 0 ||
            y < 0 ||
            x >= w ||
            y >= h ||
            rw > w - x ||
            rh > h - y) {
          return null;
        }
        final ok = switch (kind) {
          RoomKind.entrance => k == 0 && ++entrances == 1,
          RoomKind.end => k == last && ++ends == 1,
          RoomKind.landing => k > 0 && ++landings == 1,
          RoomKind.descent => k < last && ++descents == 1,
          _ => true,
        };
        if (!ok) return null;
        for (var yy = y; yy < y + rh; yy++) {
          for (var xx = x; xx < x + rw; xx++) {
            if (grid[yy][xx] != rock) return null;
            grid[yy][xx] = rooms.length;
          }
        }
        rooms.add(Room(
            index: rooms.length,
            number: n,
            x: x,
            y: y,
            width: rw,
            height: rh,
            kind: kind));
      }

      final rows = f['corridors'];
      if (rows is! List || rows.length != h) return null;
      final corridors = <GridPoint>{};
      for (var y = 0; y < h; y++) {
        final row = rows[y];
        if (row is! String) return null;
        if (row.isEmpty) continue;
        final runs = row.split('.');
        if (runs.length.isOdd) return null;
        var x = 0;
        for (var i = 0; i < runs.length; i++) {
          if (!_run.hasMatch(runs[i])) return null;
          final len = int.parse(runs[i], radix: 36);
          if (len == 0 && i > 0) return null;
          if (i.isOdd) {
            for (var xx = x; xx < x + len; xx++) {
              if (xx >= w || grid[y][xx] != rock) return null;
              grid[y][xx] = corridor;
              corridors.add(GridPoint(xx, y));
            }
          }
          x += len;
        }
        if (x > w) return null;
      }

      bool walkable(GridPoint p) => inside(p.x, p.y) && grid[p.y][p.x] != rock;
      GridPoint? readPoint(Object? v) {
        if (v is! List || v.length != 2) return null;
        final [x, y] = v;
        if (x is! int || y is! int) return null;
        final p = GridPoint(x, y);
        return walkable(p) ? p : null;
      }

      final openingsJson = f['openings'];
      if (openingsJson is! List) return null;
      final openings = <String, DoorType>{};
      for (final e in openingsJson) {
        if (e is! List || e.length != 4) return null;
        final [x, y, v, typeName] = e;
        if (x is! int || y is! int || v is! int || (v != 0 && v != 1)) {
          return null;
        }
        DoorType? type;
        for (final t in DoorType.values) {
          if (t.name == typeName) type = t;
        }
        if (type == null) return null;
        final edge = GridEdge(x, y, v == 1);
        final a = edge.before;
        final b = edge.after;
        if (!walkable(a) || !walkable(b) || grid[a.y][a.x] == grid[b.y][b.x]) {
          return null;
        }
        if (openings.containsKey(edge.key)) return null;
        openings[edge.key] = type;
      }

      final trapsJson = f['traps'];
      if (trapsJson is! List) return null;
      final traps = <GridPoint>[];
      final seen = <GridPoint>{};
      for (final t in trapsJson) {
        final p = readPoint(t);
        if (p == null || !seen.add(p)) return null;
        traps.add(p);
      }

      final stairsJson = f['stairs'];
      final downJson = f['down'];
      final stairs = stairsJson == null ? null : readPoint(stairsJson);
      final down = downJson == null ? null : readPoint(downJson);
      if ((stairsJson != null && stairs == null) ||
          (downJson != null && down == null) ||
          (down != null && (k == last || down == stairs))) {
        return null;
      }

      out.add(DungeonLayout.fromParts(
        width: w,
        height: h,
        rooms: rooms,
        corridors: corridors,
        openings: openings,
        traps: traps,
        stairs: stairs,
        stairsDown: down,
      ));
    }
    return out;
  }

  static DungeonParams? _readParams(Map<String, Object?> json, int floors) {
    int? readInt(String key, int min, int max) {
      final v = json[key];
      return v is int && v >= min && v <= max ? v : null;
    }

    T? readEnum<T extends Enum>(String key, List<T> values) {
      final v = json[key];
      for (final e in values) {
        if (e.name == v) return e;
      }
      return null;
    }

    final cr = readInt('cr', 1, maxCr);
    final size = readEnum('size', DungeonSize.values);
    final rooms = readInt('rooms', 1, maxRooms);
    final danger = readEnum('danger', Danger.values);
    final boss = json['boss'];
    final noCombat = json['noCombat'];
    final deadEnd = json['deadEnd'];
    final width =
        readInt('gridWidth', DungeonParams.minGrid, DungeonParams.maxGrid);
    final height =
        readInt('gridHeight', DungeonParams.minGrid, DungeonParams.maxGrid);
    final seed = readInt('seed', 0, 0xFFFFFFFF);
    final nonce = readInt('lootNonce', 0, 0x7FFFFFFF);
    if (cr == null ||
        size == null ||
        rooms == null ||
        danger == null ||
        boss is! bool ||
        noCombat is! bool ||
        deadEnd is! bool ||
        width == null ||
        height == null ||
        seed == null ||
        nonce == null) {
      return null;
    }
    return DungeonParams(
      cr: cr,
      size: size,
      rooms: rooms,
      danger: danger,
      boss: boss,
      noCombat: noCombat,
      deadEnd: deadEnd,
      gridWidth: width,
      gridHeight: height,
      seed: seed,
      lootNonce: nonce,
      floors: floors,
    );
  }
}
