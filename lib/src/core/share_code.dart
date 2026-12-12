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
  const ShareCodeContent({required this.params, required this.rules});

  /// The generator settings, seed and loot nonce included.
  final DungeonParams params;

  /// The house rules the sender's dungeon was built with.
  final HouseRules rules;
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
abstract final class ShareCode {
  /// Marks text as a version 1 share code. Matched case-insensitively.
  static const prefix = 'DELVE1.';

  /// The JSON format version inside the code.
  static const version = 1;

  /// Highest room count a share code may ask for. The generator panel stops
  /// far below this; anything higher is not a code this app wrote.
  static const maxRooms = 100;

  /// Highest challenge rating the generator offers.
  static const maxCr = 30;

  /// Encodes [params] and [rules] as a share code.
  static String encode(DungeonParams params, HouseRules rules) {
    final json = jsonEncode({
      'v': version,
      'params': params.toJson(),
      'rules': rules.toJson(),
    });
    final body = base64Url.encode(utf8.encode(json)).replaceAll('=', '');
    return '$prefix$body';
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
  /// is not JSON, a version other than 1, missing `params` or `rules`, or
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
        return _parseCode(trimmed.substring(prefix.length));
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

  static ShareCodeContent? _parseCode(String body) {
    var b64 = body
        .replaceAll(RegExp(r'\s'), '')
        .replaceAll('+', '-')
        .replaceAll('/', '_')
        .replaceAll('=', '');
    if (b64.isEmpty || b64.length % 4 == 1) return null;
    b64 = b64.padRight(b64.length + (4 - b64.length % 4) % 4, '=');
    final decoded = jsonDecode(utf8.decode(base64Url.decode(b64)));
    if (decoded is! Map || decoded['v'] != version) return null;
    final paramsJson = decoded['params'];
    final rulesJson = decoded['rules'];
    if (paramsJson is! Map || rulesJson is! Map) return null;
    final params = _readParams(paramsJson.cast<String, Object?>());
    if (params == null) return null;
    final rules = HouseRules.fromJson(rulesJson.cast<String, Object?>());
    // Rules this app could not have written (runaway item counts, ranges
    // running backwards) are refused like out-of-range params.
    if (rules.validate().isNotEmpty) return null;
    return ShareCodeContent(params: params, rules: rules);
  }

  static DungeonParams? _readParams(Map<String, Object?> json) {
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
    );
  }
}
