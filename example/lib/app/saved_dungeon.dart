import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';

import 'prefs.dart';

/// One saved dungeon on the landing screen: everything needed to open it
/// again exactly as it was left. The dungeon itself is not stored; [params]
/// and the [rules] it was built with rebuild it, over [floors] for a
/// hand-edited or blank map (what a share code carries, see [code]).
///
/// Saved as JSON (see [toJson]) by `SavedDungeonStore`, one record per
/// entry.
@immutable
class SavedDungeon {
  /// An entry. [notes] and [purposes] are copied and made unmodifiable.
  SavedDungeon({
    required this.id,
    this.title,
    required this.created,
    required this.updated,
    required this.params,
    required this.rules,
    Map<int, String> notes = const {},
    Map<int, String> purposes = const {},
    this.palette = MapPalette.classicBlue,
    List<DungeonLayout>? floors,
    this.blankOrigin = false,
  })  : notes = Map.unmodifiable(notes),
        purposes = Map.unmodifiable(purposes),
        floors = floors == null ? null : List.unmodifiable(floors);

  /// The JSON format version of a record.
  static const version = 1;

  /// Stable id; the record lives under `delve.dungeon.<id>`.
  final String id;

  /// The name the user gave the entry, or null for the generated one.
  final String? title;

  /// When the entry was first saved.
  final DateTime created;

  /// When the dungeon was last changed (opening it does not count). The
  /// landing lists the newest first.
  final DateTime updated;

  /// The generator settings, seed and loot nonce included.
  final DungeonParams params;

  /// The house rules the dungeon was built with: its own snapshot, kept
  /// even when the saved House rules change later.
  final HouseRules rules;

  /// DM notes by room number.
  final Map<int, String> notes;

  /// Purpose label overrides by room number.
  final Map<int, String> purposes;

  /// The map style the dungeon was last shown in.
  final MapPalette palette;

  /// The hand-edited (or blank) map, one layout per floor, or null for a
  /// map generated from [params]. Rebuild with
  /// `DungeonGenerator(rules: rules).build(params, floors: floors)`.
  final List<DungeonLayout>? floors;

  /// Whether the map started blank (adding a floor then adds a blank one).
  final bool blankOrigin;

  /// [params], [rules] and [floors] as a share code ([ShareCode.encode]);
  /// this is how they are saved, so a record gets the share code's strict
  /// validation when it is read back.
  late final String code =
      ShareCode.encode(params, rules, floors: floors, blank: blankOrigin);

  /// What to call the entry: [title], or the generated dungeon name.
  String get displayName => title ?? dungeonName(params.seed);

  /// A copy with the given fields replaced. Pass `title: null` with
  /// [clearTitle] true to go back to the generated name, and [clearFloors]
  /// true to go back to a generated map (null [floors] keeps the old ones).
  SavedDungeon copyWith({
    String? id,
    String? title,
    bool clearTitle = false,
    DateTime? created,
    DateTime? updated,
    DungeonParams? params,
    HouseRules? rules,
    Map<int, String>? notes,
    Map<int, String>? purposes,
    MapPalette? palette,
    List<DungeonLayout>? floors,
    bool clearFloors = false,
    bool? blankOrigin,
  }) =>
      SavedDungeon(
        id: id ?? this.id,
        title: clearTitle ? null : title ?? this.title,
        created: created ?? this.created,
        updated: updated ?? this.updated,
        params: params ?? this.params,
        rules: rules ?? this.rules,
        notes: notes ?? this.notes,
        purposes: purposes ?? this.purposes,
        palette: palette ?? this.palette,
        floors: clearFloors ? null : floors ?? this.floors,
        blankOrigin: blankOrigin ?? this.blankOrigin,
      );

  /// The record as JSON: `{"v": 1, "id", "title"?, "created", "updated",
  /// "code", "notes", "purposes", "palette", "blank"?}`. Times are ISO 8601
  /// in UTC, room numbers are string keys (JSON object keys are strings),
  /// the palette is its [MapPalette.name] and `"blank": true` is written
  /// only for a map that started blank. A custom map travels in the code.
  Map<String, Object?> toJson() => {
        'v': version,
        'id': id,
        if (title != null) 'title': title,
        'created': created.toUtc().toIso8601String(),
        'updated': updated.toUtc().toIso8601String(),
        'code': code,
        'notes': {for (final e in notes.entries) '${e.key}': e.value},
        'purposes': {for (final e in purposes.entries) '${e.key}': e.value},
        'palette': palette.name,
        if (blankOrigin) 'blank': true,
      };

  /// [toJson] as text.
  String encode() => jsonEncode(toJson());

  /// Reads a record written by [toJson], or null when it cannot be used: a
  /// version other than [version], a missing or wrong field, a time that
  /// does not parse, a share code [ShareCode.parse] refuses (or a bare
  /// seed), or a note or purpose whose key is not a room number or whose
  /// value is not text. An unknown palette name falls back to Classic blue
  /// ([DelvePrefs.paletteByName]). Times come back in local time.
  ///
  /// Never throws; the reason a record is refused is logged.
  static SavedDungeon? fromJson(Object? json) {
    try {
      if (json is! Map) return _refuse('not an object');
      if (json['v'] != version) return _refuse('version ${json['v']}');
      final id = json['id'];
      final title = json['title'];
      if (id is! String || id.isEmpty) return _refuse('no id');
      if (title != null && title is! String) return _refuse('bad title');
      final created = _readTime(json['created']);
      final updated = _readTime(json['updated']);
      if (created == null || updated == null) return _refuse('bad time');
      final code = json['code'];
      final parsed = code is String ? ShareCode.parse(code) : null;
      if (parsed is! ShareCodeContent) return _refuse('bad share code');
      final notes = _readRoomMap(json['notes']);
      final purposes = _readRoomMap(json['purposes']);
      if (notes == null || purposes == null) {
        return _refuse('bad notes or purposes');
      }
      final palette = json['palette'];
      final blank = json['blank'];
      return SavedDungeon(
        id: id,
        title: title as String?,
        created: created,
        updated: updated,
        params: parsed.params,
        rules: parsed.rules,
        notes: notes,
        purposes: purposes,
        palette: DelvePrefs.paletteByName(palette is String ? palette : null),
        floors: parsed.floors,
        // Older records keep it only beside the code.
        blankOrigin: blank == true || parsed.blank,
      );
    } catch (e) {
      return _refuse('$e');
    }
  }

  /// Reads [text] written by [encode]; null (logged) when it is not JSON or
  /// [fromJson] refuses it. Never throws.
  static SavedDungeon? decode(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } catch (e) {
      return _refuse('not JSON ($e)');
    }
    return fromJson(json);
  }

  static SavedDungeon? _refuse(String why) {
    debugPrint('SavedDungeon: skipping a saved dungeon ($why)');
    return null;
  }

  static DateTime? _readTime(Object? v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;

  // A missing map reads as empty (older records may leave it out); a
  // present one must be all room-number keys and text values. Room numbers
  // go as high as a share code's map allows (1..0x7FFFFFFF).
  static final _roomKey = RegExp(r'^[1-9][0-9]{0,9}$');

  static Map<int, String>? _readRoomMap(Object? v) {
    if (v == null) return const {};
    if (v is! Map) return null;
    final out = <int, String>{};
    for (final MapEntry(:key, :value) in v.entries) {
      // Canonical room numbers only: "02", "+2", " 2" or "0x2" would all
      // parse to 2 and silently merge.
      final n = key is String && _roomKey.hasMatch(key) ? int.parse(key) : null;
      if (n == null || n > 0x7FFFFFFF || value is! String) return null;
      out[n] = value;
    }
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is SavedDungeon &&
      other.id == id &&
      other.title == title &&
      other.created == created &&
      other.updated == updated &&
      other.code == code &&
      mapEquals(other.notes, notes) &&
      mapEquals(other.purposes, purposes) &&
      other.palette == palette &&
      other.blankOrigin == blankOrigin;

  @override
  int get hashCode => Object.hash(
      id,
      title,
      created,
      updated,
      code,
      Object.hashAllUnordered(notes.entries.map((e) => (e.key, e.value))),
      Object.hashAllUnordered(purposes.entries.map((e) => (e.key, e.value))),
      palette,
      blankOrigin);

  @override
  String toString() => 'SavedDungeon($id, $displayName)';
}
