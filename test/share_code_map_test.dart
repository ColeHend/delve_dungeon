import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';

// DELVE2 codes that carry a hand-edited map.

Map<String, Object?> decode(String code) {
  final body = code.substring(ShareCode.prefix2.length);
  final padded = body.padRight((body.length + 3) ~/ 4 * 4, '=');
  return (jsonDecode(utf8.decode(base64Url.decode(padded))) as Map)
      .cast<String, Object?>();
}

String encodeJson(Object json) =>
    '${ShareCode.prefix2}${base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '')}';

void expectSameFloors(List<DungeonLayout> a, List<DungeonLayout> b) {
  expect(a, hasLength(b.length));
  for (var k = 0; k < a.length; k++) {
    expect(a[k].sameAs(b[k]), isTrue, reason: 'floor $k');
  }
}

void main() {
  final rules = HouseRules.defaults();
  final generator = DungeonGenerator();

  ShareCodeContent roundTrip(Dungeon d, {HouseRules? r}) {
    final code = ShareCode.encode(d.params, r ?? rules, floors: d.floors);
    expect(code, startsWith(ShareCode.prefix2));
    final back = ShareCode.parse(code);
    expect(back, isA<ShareCodeContent>(), reason: code);
    final content = back! as ShareCodeContent;
    expect(content.params, d.params);
    expectSameFloors(content.floors!, d.floors);
    return content;
  }

  group('round trip', () {
    test('a one-floor custom map writes DELVE2 with floors 1', () {
      final d = customDungeon([baseFloor()]);
      final code = ShareCode.encode(d.params, rules, floors: d.floors);
      final json = decode(code);
      expect(json.keys, ['v', 'params', 'rules', 'map']);
      expect(json['v'], 2);
      expect((json['params']! as Map)['floors'], 1);
      final c = roundTrip(d);
      final rebuilt =
          DungeonGenerator(rules: c.rules).build(c.params, floors: c.floors);
      expect(itemsText(rebuilt.loot), itemsText(d.loot));
      expect(rebuilt.name, d.name);
    });

    test('the floor JSON', () {
      final d = customDungeon([baseFloor()]);
      final json = decode(ShareCode.encode(d.params, rules, floors: d.floors));
      final floor =
          ((json['map']! as List).single as Map).cast<String, Object?>();
      expect(floor.keys,
          ['rooms', 'corridors', 'openings', 'traps', 'stairs', 'down']);
      expect(floor['rooms'], [
        [1, 2, 2, 4, 4, 'entrance'],
        [2, 12, 2, 4, 4, 'end'],
        [3, 2, 10, 4, 4, 'combat'],
      ]);
      final rows = (floor['corridors']! as List).cast<String>();
      expect(rows, hasLength(20));
      expect(rows[0], '');
      expect(rows[3], '6.6');
      expect(rows[6], '3.1');
      expect(rows[10], '');
      expect(floor['openings'], [
        [6, 3, 1, 'arch'],
        [12, 3, 1, 'door'],
        [3, 6, 0, 'arch'],
        [3, 10, 0, 'arch'],
      ]);
      expect(floor['traps'], [
        [8, 3],
        [3, 12],
      ]);
      expect(floor['stairs'], [3, 5]);
      expect(floor['down'], isNull);
    });

    test('corridor rows: starting at the edge, base 36, to the far edge', () {
      final l = DungeonLayout.fromParts(
        width: 60,
        height: 10,
        rooms: const [],
        corridors: {
          for (var x = 0; x < 3; x++) GridPoint(x, 0),
          for (var x = 0; x < 60; x++) GridPoint(x, 1),
          for (var x = 20; x < 60; x++) GridPoint(x, 2),
          const GridPoint(5, 3),
          const GridPoint(7, 3),
        },
      );
      final d = customDungeon([l]);
      final json = decode(ShareCode.encode(d.params, rules, floors: d.floors));
      final rows =
          (((json['map']! as List).single as Map)['corridors']! as List)
              .cast<String>();
      expect(rows.sublist(0, 5), ['0.3', '0.1o', 'k.14', '5.1.1.1', '']);
      roundTrip(d);
    });

    test('several floors, blank floors, every door type, traps, stairs', () {
      var d = generator.generate(const DungeonParams(floors: 3, seed: 2024));
      d = edit(d, const AddFloor(blank: true));
      d = edit(d, const AddRoom(GridRect(1, 1, 3, 3)), 3);
      d = edit(d, const AddRoom(GridRect(4, 1, 3, 3)), 3);
      d = edit(d, const PaintCorridor([GridPoint(2, 6), GridPoint(10, 6)]), 3);
      d = edit(d, const PaintCorridor([GridPoint(2, 3), GridPoint(2, 6)]), 3);
      for (final (i, type) in DoorType.values.indexed) {
        final o = d.floors[0].openings.values.elementAt(i);
        d = edit(d, SetOpening(GridEdge(o.x, o.y, o.vertical), type));
      }
      d = edit(d, const SetOpening(GridEdge(4, 2, true), DoorType.secret), 3);
      d = edit(d, const ToggleTrap(GridPoint(5, 6)), 3);
      d = edit(d, const SetStairs(GridPoint(5, 2), StairsDirection.up), 3);
      final c = roundTrip(d);
      expect(c.floors![3].openings['4,2,v']!.type, DoorType.secret);
      expect(c.floors![3].stairs, const GridPoint(5, 2));
      expect(c.floors![2].stairsDown, isNotNull);
      final types = {
        for (final f in c.floors!)
          for (final o in f.openings.values) o.type
      };
      expect(types, DoorType.values.toSet());
      final rebuilt = generator.build(c.params, floors: c.floors);
      expect(itemsText(rebuilt.loot), itemsText(d.loot));

      final blank = customDungeon([
        DungeonLayout.blank(12, 30),
        DungeonLayout.blank(12, 30),
      ]);
      roundTrip(blank);
    });

    test('rules ride along', () {
      final edited = HouseRules.defaults().copyWith(goldPerCrPerRoom: 40);
      final c = roundTrip(customDungeon([baseFloor()]), r: edited);
      expect(c.rules, edited);
    });

    test('a map that started blank says so; nothing else does', () {
      final d = customDungeon([baseFloor()]);
      final code =
          ShareCode.encode(d.params, rules, floors: d.floors, blank: true);
      expect(decode(code).keys, ['v', 'params', 'rules', 'map', 'blank']);
      expect(decode(code)['blank'], isTrue);
      final c = ShareCode.parse(code)! as ShareCodeContent;
      expect(c.blank, isTrue);
      expectSameFloors(c.floors!, d.floors);
      expect(roundTrip(d).blank, isFalse);
      // Without a map there is nothing to mark.
      const p = DungeonParams(floors: 2);
      expect(
          ShareCode.encode(p, rules, blank: true), ShareCode.encode(p, rules));
    });

    test('codes without a map are unchanged', () {
      const p = DungeonParams();
      final plain = ShareCode.encode(p, rules);
      expect(plain, startsWith(ShareCode.prefix));
      expect(ShareCode.encode(p, rules, floors: null), plain);
      final c = ShareCode.parse(plain)! as ShareCodeContent;
      expect(c.floors, isNull);
      const p3 = DungeonParams(floors: 3);
      final three = ShareCode.encode(p3, rules);
      expect(decode(three).keys, ['v', 'params', 'rules']);
      expect((ShareCode.parse(three)! as ShareCodeContent).floors, isNull);
    });
  });

  group('strict parse', () {
    /// A valid two-floor map's JSON, for mutating.
    Map<String, Object?> valid() {
      final d = customDungeon([
        baseFloor(second: RoomKind.descent, stairsDown: const GridPoint(13, 3)),
        DungeonLayout.fromParts(
          width: 20,
          height: 20,
          rooms: [
            room(4, 11, 1, 5, 5, RoomKind.landing),
            room(5, 3, 12, 4, 4, RoomKind.end),
          ],
          corridors: {for (var y = 6; y <= 11; y++) GridPoint(13, y)},
          openings: {'13,6,h': DoorType.arch},
          traps: const [GridPoint(13, 8)],
          stairs: const GridPoint(13, 3),
        ),
      ]);
      return decode(ShareCode.encode(d.params, rules, floors: d.floors));
    }

    test('"blank" must be a bool and come with a map', () {
      final yes = valid()..['blank'] = true;
      expect((ShareCode.parse(encodeJson(yes))! as ShareCodeContent).blank,
          isTrue);
      final no = valid()..['blank'] = false;
      expect((ShareCode.parse(encodeJson(no))! as ShareCodeContent).blank,
          isFalse);
      expect(ShareCode.parse(encodeJson(valid()..['blank'] = 1)), isNull);
      expect(ShareCode.parse(encodeJson(valid()..['blank'] = 'true')), isNull);
      final noMap = valid()
        ..remove('map')
        ..['blank'] = true;
      expect(ShareCode.parse(encodeJson(noMap)), isNull);
    });

    test('the valid map parses', () {
      final c = ShareCode.parse(encodeJson(valid()))! as ShareCodeContent;
      expect(c.floors, hasLength(2));
      expect(c.floors![1].openings['13,6,h']!.roomIndex, 0);
    });

    // Each case edits a fresh copy of the valid JSON.
    final cases = <String, void Function(Map<String, Object?> json)>{
      'map not a list': (j) => j['map'] = {'rooms': []},
      'one floor too few': (j) => (j['map']! as List).removeLast(),
      'one floor too many': (j) =>
          (j['map']! as List).add((j['map']! as List).last),
      'floor not an object': (j) => (j['map']! as List)[1] = [],
      'an unknown floor key': (j) => _floor(j, 1)['notes'] = 'hi',
      'a missing floor key': (j) => _floor(j, 1).remove('traps'),
      'rooms not a list': (j) => _floor(j, 0)['rooms'] = 'x',
      'a room off the grid': (j) => _rooms(j, 1)[1] = [5, 17, 12, 4, 4, 'end'],
      'a room at a negative x': (j) =>
          _rooms(j, 1)[1] = [5, -1, 12, 4, 4, 'end'],
      'a room with no width': (j) => _rooms(j, 1)[1] = [5, 3, 12, 0, 4, 'end'],
      'a room with no height': (j) => _rooms(j, 1)[1] = [5, 3, 12, 4, 0, 'end'],
      'a room at a huge x': (j) =>
          _rooms(j, 1)[1] = [5, 9223372036854775807, 12, 4, 4, 'end'],
      'a room so wide its edge wraps': (j) => _rooms(j, 1)[1] = [
            5,
            4611686018427387904,
            12,
            4611686018427387904,
            4,
            'end',
          ],
      'overlapping rooms': (j) => _rooms(j, 1)[1] = [5, 12, 4, 4, 4, 'end'],
      'a number used twice on a floor': (j) =>
          _rooms(j, 1)[1] = [4, 3, 12, 4, 4, 'end'],
      'a number used on two floors': (j) =>
          _rooms(j, 1)[1] = [1, 3, 12, 4, 4, 'end'],
      'room number 0': (j) => _rooms(j, 1)[1] = [0, 3, 12, 4, 4, 'end'],
      'a fractional room number': (j) =>
          _rooms(j, 1)[1] = [5.5, 3, 12, 4, 4, 'end'],
      'an unknown kind': (j) => _rooms(j, 1)[1] = [5, 3, 12, 4, 4, 'lair'],
      'a short room': (j) => _rooms(j, 1)[1] = [5, 3, 12, 4, 4],
      'too many rooms on a floor': (j) => _fillRooms(j, ShareCode.maxRooms + 1),
      'two entrances': (j) => _rooms(j, 0)[2] = [3, 2, 10, 4, 4, 'entrance'],
      'an entrance below the top floor': (j) =>
          _rooms(j, 1)[1] = [5, 3, 12, 4, 4, 'entrance'],
      'an ending room above the bottom floor': (j) =>
          _rooms(j, 0)[2] = [3, 2, 10, 4, 4, 'end'],
      'two ending rooms': (j) => _rooms(j, 1)[0] = [4, 11, 1, 5, 5, 'end'],
      'a landing on the top floor': (j) =>
          _rooms(j, 0)[2] = [3, 2, 10, 4, 4, 'landing'],
      'two landings on a floor': (j) =>
          _rooms(j, 1)[1] = [5, 3, 12, 4, 4, 'landing'],
      'two stairs down rooms on a floor': (j) =>
          _rooms(j, 0)[2] = [3, 2, 10, 4, 4, 'descent'],
      'stairs down on the bottom floor': (j) =>
          _rooms(j, 1)[1] = [5, 3, 12, 4, 4, 'descent'],
      'corridors not a list': (j) => _floor(j, 0)['corridors'] = '',
      'a corridor row missing': (j) => _rows(j, 0).removeLast(),
      'a corridor row too many': (j) => _rows(j, 0).add(''),
      'a corridor row not a string': (j) => _rows(j, 0)[0] = 0,
      'a bad run': (j) => _rows(j, 0)[0] = '1.!',
      'an uppercase run': (j) => _rows(j, 0)[0] = '1.A',
      'a run over two digits': (j) => _rows(j, 0)[0] = '001.1',
      'a run with a leading zero': (j) => _rows(j, 0)[0] = '01.1',
      'a first run of 00': (j) => _rows(j, 0)[0] = '00.1',
      'a trailing rock run': (j) => _rows(j, 0)[0] = '1.1.1',
      'an empty run': (j) => _rows(j, 0)[0] = '1..1',
      'a zero run inside': (j) => _rows(j, 0)[0] = '1.1.0.1',
      'a row past the width': (j) => _rows(j, 0)[0] = '10.b',
      'a corridor under a room': (j) => _rows(j, 0)[3] = '2.1.3.6',
      'openings not a list': (j) => _floor(j, 0)['openings'] = {},
      'an opening on rock': (j) => _openings(j, 0).add([1, 1, 1, 'arch']),
      'an opening between corridors': (j) =>
          _openings(j, 0).add([8, 3, 1, 'arch']),
      'an opening inside a room': (j) => _openings(j, 0).add([3, 3, 1, 'arch']),
      'an opening on the border': (j) => _openings(j, 0).add([0, 3, 1, 'arch']),
      'an opening with v 2': (j) => _openings(j, 0)[0] = [6, 3, 2, 'arch'],
      'an opening with v true': (j) =>
          _openings(j, 0)[0] = [6, 3, true, 'arch'],
      'an opening with v 1.0': (j) => _openings(j, 0)[0] = [6, 3, 1.0, 'arch'],
      'a fractional opening x': (j) => _openings(j, 0)[0] = [6.5, 3, 1, 'arch'],
      'an unknown door type': (j) => _openings(j, 0)[0] = [6, 3, 1, 'portal'],
      'an opening twice': (j) => _openings(j, 0).add([6, 3, 1, 'door']),
      'a short opening': (j) => _openings(j, 0)[0] = [6, 3, 1],
      'a trap on rock': (j) => (_floor(j, 0)['traps']! as List).add([0, 0]),
      'a trap twice': (j) => (_floor(j, 0)['traps']! as List).add([8, 3]),
      'a trap off the grid': (j) =>
          (_floor(j, 0)['traps']! as List).add([20, 3]),
      'a malformed trap': (j) => (_floor(j, 0)['traps']! as List).add([8]),
      'a trap with a string x': (j) =>
          (_floor(j, 0)['traps']! as List).add(['9', 3]),
      'stairs on rock': (j) => _floor(j, 0)['stairs'] = [0, 0],
      'stairs down on rock': (j) => _floor(j, 0)['down'] = [19, 19],
      'stairs off the grid': (j) => _floor(j, 0)['stairs'] = [25, 3],
      'stairs down off the grid': (j) => _floor(j, 0)['down'] = [25, 3],
      'stairs up and down on one square': (j) => _floor(j, 0)['down'] = [3, 5],
      'stairs down on the last floor': (j) => _floor(j, 1)['down'] = [12, 2],
      'malformed stairs': (j) => _floor(j, 0)['stairs'] = '3,5',
      'stairs with three numbers': (j) => _floor(j, 0)['stairs'] = [3, 5, 0],
    };
    test('a floor of exactly ShareCode.maxRooms rooms parses', () {
      final json = valid();
      _fillRooms(json, ShareCode.maxRooms);
      final c = ShareCode.parse(encodeJson(json))! as ShareCodeContent;
      expect(c.floors![1].rooms, hasLength(ShareCode.maxRooms));
    });

    for (final e in cases.entries) {
      test('${e.key} is null', () {
        final json = jsonDecode(jsonEncode(valid())) as Map<String, Object?>;
        e.value(json);
        final code = encodeJson(json);
        expect(() => ShareCode.parse(code), returnsNormally);
        expect(ShareCode.parse(code), isNull, reason: e.key);
      });
    }

    test('a map in a DELVE1 code is null', () {
      final json = valid();
      final p = (json['params']! as Map).cast<String, Object?>()
        ..remove('floors');
      final one = {
        'v': 1,
        'params': p,
        'rules': json['rules'],
        'map': [(json['map']! as List).first],
      };
      final code =
          '${ShareCode.prefix}${base64Url.encode(utf8.encode(jsonEncode(one))).replaceAll('=', '')}';
      expect(ShareCode.parse(code), isNull);
    });

    test('the grid is the params\' grid', () {
      final json = valid();
      // Room 2 runs to x 16, past a 15-wide grid.
      (json['params']! as Map)['gridWidth'] = 15;
      expect(ShareCode.parse(encodeJson(json)), isNull);
      // 20 corridor rows on a 21-high grid.
      final taller = valid();
      (taller['params']! as Map)['gridHeight'] = 21;
      expect(ShareCode.parse(encodeJson(taller)), isNull);
    });
  });
}

Map<String, Object?> _floor(Map<String, Object?> json, int k) =>
    ((json['map']! as List)[k] as Map).cast<String, Object?>();

List<Object?> _rooms(Map<String, Object?> json, int k) =>
    _floor(json, k)['rooms']! as List<Object?>;

List<Object?> _rows(Map<String, Object?> json, int k) =>
    _floor(json, k)['corridors']! as List<Object?>;

List<Object?> _openings(Map<String, Object?> json, int k) =>
    _floor(json, k)['openings']! as List<Object?>;

/// Pads floor 1 of the valid map to [total] rooms with 1×1 rooms on free
/// squares (no overlap, no corridor), so only the count can be wrong.
void _fillRooms(Map<String, Object?> json, int total) {
  final rooms = _rooms(json, 1);
  bool taken(int x, int y) =>
      (x >= 11 && x < 16 && y >= 1 && y < 6) || // room 4
      (x >= 3 && x < 7 && y >= 12 && y < 16) || // room 5
      (x == 13 && y >= 6 && y <= 11); // the corridor
  var n = 100;
  for (var y = 0; y < 20 && rooms.length < total; y++) {
    for (var x = 0; x < 20 && rooms.length < total; x++) {
      if (!taken(x, y)) rooms.add([n++, x, y, 1, 1, 'empty']);
    }
  }
  expect(rooms, hasLength(total));
}
