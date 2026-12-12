import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

final _rules = HouseRules.defaults()
    .copyWith(goldPerCrPerRoom: 40, bossBonus: 5)
    .withPoolItemAdded(Rarity.rare, 'Wand of Wonder');

SavedDungeon _entry({String? title = 'Friday'}) => SavedDungeon(
      id: 'abc123',
      title: title,
      created: DateTime(2026, 12, 1, 9, 30),
      updated: DateTime(2026, 12, 12, 18, 5, 7, 250),
      params: const DungeonParams(
          cr: 9, size: DungeonSize.medium, rooms: 5, seed: 77, lootNonce: 3),
      rules: _rules,
      notes: const {1: 'Entrance: rusted portcullis', 4: 'Boss — "Mother"'},
      purposes: const {2: 'Vault'},
      palette: MapPalette.night,
    );

/// The JSON of [_entry] with [edit] applied.
String _edited(void Function(Map<String, Object?> json) edit) {
  final json = _entry().toJson();
  edit(json);
  return jsonEncode(json);
}

void main() {
  test('JSON round trip keeps every field', () {
    final entry = _entry();
    final back = SavedDungeon.decode(entry.encode());
    expect(back, isNotNull);
    expect(back, entry);
    expect(back!.params, entry.params);
    expect(back.rules, _rules);
    expect(back.notes, entry.notes);
    expect(back.purposes, entry.purposes);
    expect(back.palette, MapPalette.night);
    expect(back.title, 'Friday');
    expect(back.created, entry.created);
    expect(back.updated, entry.updated);
    expect(back.hashCode, entry.hashCode);

    // Untitled, no notes.
    final bare = SavedDungeon(
        id: 'x',
        created: DateTime(2026),
        updated: DateTime(2026),
        params: const DungeonParams(),
        rules: HouseRules.defaults());
    expect(SavedDungeon.decode(bare.encode()), bare);
  });

  test('the record is versioned, uses string room keys and a share code', () {
    final json = _entry().toJson();
    expect(json['v'], 1);
    expect(json['notes'],
        {'1': 'Entrance: rusted portcullis', '4': isA<String>()});
    expect(json['purposes'], {'2': 'Vault'});
    expect(json['palette'], 'Night');
    final code = json['code'] as String;
    expect(code, ShareCode.encode(_entry().params, _rules));
    final parsed = ShareCode.parse(code) as ShareCodeContent;
    expect(parsed.params, _entry().params);
    expect(parsed.rules, _rules);
    expect(_entry(title: null).toJson().containsKey('title'), isFalse);
  });

  test('displayName is the title, else the generated name', () {
    expect(_entry().displayName, 'Friday');
    expect(_entry(title: null).displayName, dungeonName(77));
    expect(_entry().copyWith(clearTitle: true).displayName, dungeonName(77));
  });

  test('skips a bad code, an unknown version or a bad note key', () {
    final bad = {
      'bad code': _edited((j) => j['code'] = 'DELVE1.not-base64!'),
      'bare seed as code': _edited((j) => j['code'] = '77FB·FDAE'),
      'out of range params': _edited((j) => j['code'] =
          ShareCode.encode(const DungeonParams(cr: 99), HouseRules.defaults())),
      'unknown version': _edited((j) => j['v'] = 2),
      'no version': _edited((j) => j.remove('v')),
      'bad note key': _edited((j) => j['notes'] = {'two': 'x'}),
      'zero note key': _edited((j) => j['notes'] = {'0': 'x'}),
      'padded note key': _edited((j) => j['notes'] = {'02': 'x'}),
      'signed note key': _edited((j) => j['notes'] = {'+2': 'x'}),
      'spaced note key': _edited((j) => j['notes'] = {' 2': 'x'}),
      'hex note key': _edited((j) => j['notes'] = {'0x2': 'x'}),
      'non-text note': _edited((j) => j['notes'] = {'2': 5}),
      'bad purpose key': _edited((j) => j['purposes'] = {'x': 'Vault'}),
      'notes not a map': _edited((j) => j['notes'] = ['a']),
      'bad time': _edited((j) => j['updated'] = 'yesterday'),
      'no id': _edited((j) => j.remove('id')),
      'title not text': _edited((j) => j['title'] = 3),
      'not JSON': '{"v": 1,',
      'not an object': '[1, 2]',
    };
    for (final MapEntry(:key, :value) in bad.entries) {
      expect(SavedDungeon.decode(value), isNull, reason: key);
    }
  });

  test('an unknown palette falls back to Classic blue; missing maps are empty',
      () {
    final back = SavedDungeon.decode(_edited((j) {
      j['palette'] = 'Neon pink';
      j.remove('notes');
      j.remove('purposes');
    }));
    expect(back, isNotNull);
    expect(back!.palette, MapPalette.classicBlue);
    expect(back.notes, isEmpty);
    expect(back.purposes, isEmpty);
  });

  test('notes and purposes are copied and read-only', () {
    final notes = {1: 'a'};
    final e = SavedDungeon(
        id: 'x',
        created: DateTime(2026),
        updated: DateTime(2026),
        params: const DungeonParams(),
        rules: HouseRules.defaults(),
        notes: notes);
    notes[2] = 'b';
    expect(e.notes, {1: 'a'});
    expect(() => e.notes[3] = 'c', throwsUnsupportedError);
  });
}
