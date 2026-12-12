import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

// ShareCode: encode / parse round trips, bare seeds and malformed input.

/// Rules with a changed gold rate, a changed size band and a changed score
/// band, so a round trip can't pass by falling back to the defaults.
HouseRules _editedRules() {
  final d = HouseRules.defaults();
  return d.copyWith(
    goldPerCrPerRoom: 40,
    sizes: {
      ...d.sizes,
      DungeonSize.medium:
          const SizeBand(minRooms: 3, maxRooms: 7, minItems: 2, maxItems: 6),
    },
    scoreBands: [
      for (final b in d.scoreBands)
        b.rarity == Rarity.uncommon ? const ScoreBand(8, Rarity.uncommon) : b,
    ],
  );
}

/// 30 settings covering every size and danger, all eight modifier
/// combinations, odd and lopsided grids, big seeds and loot nonces.
List<DungeonParams> _variedParams() {
  const grids = [
    (10, 10),
    (25, 25),
    (13, 47),
    (60, 60),
    (41, 19),
    (60, 11),
    (37, 37),
  ];
  const seeds = [0, 1, 0xFFFFFFFF, 0x77FBFDAE, 0x80000000, 123456789];
  return [
    for (var i = 0; i < 30; i++)
      DungeonParams(
        cr: 1 + (i * 7) % 30,
        size: DungeonSize.values[i % 5],
        danger: Danger.values[(i ~/ 5) % 5],
        rooms: 1 + (i * 3) % 24,
        boss: i & 1 != 0,
        noCombat: i & 2 != 0,
        deadEnd: i & 4 != 0,
        gridWidth: grids[i % grids.length].$1,
        gridHeight: grids[i % grids.length].$2,
        seed: seeds[i % seeds.length] ^ (i * 0x9E3779B1 & 0xFFFFFFFF),
        lootNonce: i % 4 == 0 ? 0 : i * 1000,
      ),
  ];
}

String _lootKey(LootResult l) =>
    '${l.score}|${l.topRarity}|${l.gold}|${l.goldFormula}|${l.items}';

/// base64url without padding of [json], behind the prefix.
String _codeFor(Object? json) =>
    ShareCode.prefix +
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

void main() {
  group('round trip', () {
    test('defaults', () {
      const params = DungeonParams();
      final rules = HouseRules.defaults();
      final code = ShareCode.encode(params, rules);
      expect(code, startsWith('DELVE1.'));
      expect(code, isNot(contains('=')));
      expect(code.substring(7), matches(RegExp(r'^[A-Za-z0-9_-]+$')));

      final parsed = ShareCode.parse(code);
      expect(parsed, isA<ShareCodeContent>());
      final content = parsed! as ShareCodeContent;
      expect(content.params, params);
      expect(content.rules, rules);
      expect(content.rules.toJson(), rules.toJson());
    });

    test('the JSON inside is {"v":1,"params":...,"rules":...}', () {
      const params = DungeonParams(seed: 42, cr: 3);
      final code = ShareCode.encode(params, HouseRules.defaults());
      final body = code.substring(7);
      final padded = body.padRight((body.length + 3) ~/ 4 * 4, '=');
      final json = jsonDecode(utf8.decode(base64Url.decode(padded))) as Map;
      expect(json.keys, ['v', 'params', 'rules']);
      expect(json['v'], 1);
      expect(json['params'], params.toJson());
      expect(json['rules'], jsonDecode(jsonEncode(HouseRules.defaults())));
    });

    test('every size x danger x modifier combination', () {
      final rules = HouseRules.defaults();
      for (final size in DungeonSize.values) {
        for (final danger in Danger.values) {
          for (var m = 0; m < 8; m++) {
            final p = DungeonParams(
              size: size,
              danger: danger,
              boss: m & 1 != 0,
              noCombat: m & 2 != 0,
              deadEnd: m & 4 != 0,
            );
            final c = ShareCode.parse(ShareCode.encode(p, rules));
            expect((c! as ShareCodeContent).params, p);
          }
        }
      }
    });

    for (final (label, rules) in [
      ('default rules', HouseRules.defaults()),
      ('edited rules', _editedRules()),
    ]) {
      test('30 varied settings with $label rebuild the same dungeon', () {
        final params = _variedParams();
        expect(params.toSet(), hasLength(30));
        final generator = DungeonGenerator(rules: rules);
        for (final p in params) {
          final code = ShareCode.encode(p, rules);
          final content = ShareCode.parse(code)! as ShareCodeContent;
          expect(content.params, p, reason: code);
          expect(content.rules, rules);
          expect(content.rules.toJson(), rules.toJson());

          final original = generator.generate(p);
          final rebuilt =
              DungeonGenerator(rules: content.rules).generate(content.params);
          expect(rebuilt.summary, original.summary);
          expect(rebuilt.name, original.name);
          expect(rebuilt.params.seed, original.params.seed);
          expect(_lootKey(rebuilt.loot), _lootKey(original.loot));
        }
      });
    }

    test('edited rules really differ and change the loot', () {
      final edited = _editedRules();
      expect(edited, isNot(HouseRules.defaults()));
      expect(edited.hashCode, isNot(HouseRules.defaults().hashCode));
      const p = DungeonParams();
      expect(
        _lootKey(DungeonGenerator(rules: edited).generate(p).loot),
        isNot(_lootKey(DungeonGenerator().generate(p).loot)),
      );
      final content =
          ShareCode.parse(ShareCode.encode(p, edited))! as ShareCodeContent;
      expect(content.rules, isNot(HouseRules.defaults()));
      expect(content.rules.goldPerCrPerRoom, 40);
      expect(content.rules.band(DungeonSize.medium).maxRooms, 7);
    });
  });

  group('lenient reading', () {
    final code = ShareCode.encode(const DungeonParams(), HouseRules.defaults());

    ShareCodeContent? content(String text) {
      final parsed = ShareCode.parse(text);
      return parsed is ShareCodeContent ? parsed : null;
    }

    test('whitespace and newlines around the code', () {
      expect(content('  \n\t$code \r\n ')?.params, const DungeonParams());
    });

    test('line breaks inside the code (wrapped by a chat app)', () {
      final wrapped = '${code.substring(0, 40)}\n${code.substring(40, 90)} '
          '${code.substring(90)}';
      expect(content(wrapped)?.params, const DungeonParams());
    });

    test('lowercase or mixed-case prefix', () {
      expect(content('delve1.${code.substring(7)}')?.params,
          const DungeonParams());
      expect(content('Delve1.${code.substring(7)}')?.params,
          const DungeonParams());
    });

    test('padding present or missing', () {
      // Every remainder of the base64 length needs a different padding.
      for (var cr = 1; cr <= 12; cr++) {
        final p = DungeonParams(cr: cr, seed: cr * 977);
        final c = ShareCode.encode(p, HouseRules.defaults());
        final body = c.substring(7);
        final padded = body.padRight((body.length + 3) ~/ 4 * 4, '=');
        expect(content(c)?.params, p);
        expect(content('DELVE1.$padded')?.params, p);
      }
    });

    test('missing rule fields fall back to the defaults', () {
      final c = _codeFor({
        'v': 1,
        'params': const DungeonParams(seed: 9).toJson(),
        'rules': {'goldPerCrPerRoom': 30},
      });
      final parsed = content(c)!;
      expect(parsed.params.seed, 9);
      expect(parsed.rules.goldPerCrPerRoom, 30);
      expect(parsed.rules.band(DungeonSize.large),
          HouseRules.defaults().band(DungeonSize.large));
    });
  });

  group('bare seeds', () {
    for (final text in [
      '77FB·FDAE',
      '77fbfdae',
      '77FBFDAE',
      '77fb·fdae',
      '77FB FDAE',
      ' 77FB-FDAE\n',
      '2013003182',
    ]) {
      test('"$text" is seed 0x77FBFDAE', () {
        final parsed = ShareCode.parse(text);
        expect(parsed, isA<BareSeed>());
        expect((parsed! as BareSeed).seed, 0x77FBFDAE);
        expect(formatSeed((parsed as BareSeed).seed), '77FB·FDAE');
      });
    }

    test('short hex and big decimals', () {
      expect((ShareCode.parse('00000001')! as BareSeed).seed, 1);
      expect((ShareCode.parse('4294967295')! as BareSeed).seed, 0xFFFFFFFF);
      expect(ShareCode.parse('4294967296'), isNull);
      expect(ShareCode.parse('12345678901'), isNull);
      expect(ShareCode.parse('77FBFDAE0'), isNull);
    });
  });

  group('malformed input returns null without throwing', () {
    final validParams = const DungeonParams().toJson();
    final validRules = HouseRules.defaults().toJson();
    final cases = <String, String>{
      'empty': '',
      'blank': '   \n ',
      'hello': 'hello',
      'prefix only': 'DELVE1.',
      'prefix with junk': 'DELVE1.!!!',
      'one base64 char': 'DELVE1.A',
      'wrong prefix version':
          'DELVE2.${ShareCode.encode(const DungeonParams(), HouseRules.defaults()).substring(7)}',
      'base64 of non-JSON':
          'DELVE1.${base64Url.encode(utf8.encode('not json at all'))}',
      'base64 of non-UTF-8': 'DELVE1.${base64Url.encode([0xFF, 0xFE, 0xFD])}',
      'JSON array': _codeFor([1, 2, 3]),
      'JSON missing params': _codeFor({'v': 1, 'rules': validRules}),
      'JSON missing rules': _codeFor({'v': 1, 'params': validParams}),
      'params not an object': _codeFor({'v': 1, 'params': 'x', 'rules': {}}),
      'v:2': _codeFor({'v': 2, 'params': validParams, 'rules': validRules}),
      'v missing': _codeFor({'params': validParams, 'rules': validRules}),
      'v as a string': _codeFor({'v': '1', 'params': validParams, 'rules': {}}),
    };
    // Out of range or wrong values in params. DungeonParams.fromJson would
    // clamp the grid into 10..60 and default an unknown size or a missing
    // field, building a different dungeon from the one shared; parse
    // rejects the code instead.
    final badParams = <String, Object?>{
      'cr': 0,
      'cr ': 31,
      'rooms': 0,
      'rooms ': 101,
      'gridWidth': 9,
      'gridWidth ': 200,
      'gridHeight': 61,
      'seed': -1,
      'seed ': 0x100000000,
      'lootNonce': -3,
      'size': 'tiny',
      'danger': 'dragons',
      'boss': 'yes',
      'cr  ': 6.5,
      'deadEnd': null,
    };
    for (final e in badParams.entries) {
      final key = e.key.trim();
      cases['params $key = ${e.value}'] = _codeFor({
        'v': 1,
        'params': {...validParams, key: e.value},
        'rules': validRules,
      });
    }
    cases['params missing seed'] = _codeFor({
      'v': 1,
      'params': {...validParams}..remove('seed'),
      'rules': validRules,
    });

    for (final e in cases.entries) {
      test(e.key, () {
        expect(() => ShareCode.parse(e.value), returnsNormally);
        expect(ShareCode.parse(e.value), isNull, reason: e.value);
      });
    }

    test('fromJson alone would have clamped the grid', () {
      // Documents the difference: the lenient reader repairs, parse rejects.
      final json = {...validParams, 'gridWidth': 200};
      expect(DungeonParams.fromJson(json).gridWidth, DungeonParams.maxGrid);
      expect(
          ShareCode.parse(
              _codeFor({'v': 1, 'params': json, 'rules': validRules})),
          isNull);
    });
  });

  test('HouseRules equality follows the JSON', () {
    final a = HouseRules.defaults();
    final b = HouseRules.fromJson(
        jsonDecode(jsonEncode(a.toJson())) as Map<String, Object?>);
    expect(b, a);
    expect(b.hashCode, a.hashCode);
    expect(a.copyWith(bossBonus: 4), isNot(a));
    expect(
        a.copyWith(itemPools: {
          ...a.itemPools,
          Rarity.rare: [...a.itemPools[Rarity.rare]!, 'Staff of Power'],
        }),
        isNot(a));
    expect(a.copyWith(caps: const [RarityCap(4, Rarity.rare)]), isNot(a));
  });

  group('rules', () {
    test('the defaults are valid', () {
      expect(HouseRules.defaults().validate(), isEmpty);
    });

    Map<String, Object?> rulesWith(void Function(Map<String, Object?>) edit) {
      final json = jsonDecode(jsonEncode(HouseRules.defaults().toJson()))
          as Map<String, Object?>;
      edit(json);
      return json;
    }

    String codeWith(Map<String, Object?> rules) {
      final body = jsonEncode(
          {'v': 1, 'params': const DungeonParams().toJson(), 'rules': rules});
      return ShareCode.prefix +
          base64Url.encode(utf8.encode(body)).replaceAll('=', '');
    }

    final hostile = <String, void Function(Map<String, Object?>)>{
      'runaway items': (j) => ((j['sizes'] as Map)['small'] as Map)
        ..['minItems'] = 2
        ..['maxItems'] = 200000,
      'items backwards': (j) => ((j['sizes'] as Map)['large'] as Map)
        ..['minItems'] = 7
        ..['maxItems'] = 5,
      'runaway rooms': (j) =>
          ((j['sizes'] as Map)['huge'] as Map)['maxRooms'] = 500,
      'falling score bands': (j) =>
          ((j['scoreBands'] as List)[2] as Map)['minScore'] = 1,
      'cap CR 99': (j) => ((j['caps'] as List)[0] as Map)['maxCr'] = 99,
      'runner-ups backwards': (j) => j
        ..['runnerUpMin'] = 3
        ..['runnerUpMax'] = 1,
      'huge top prizes': (j) => j['topPrizes'] = 1 << 40,
      'negative gold': (j) => j['goldPerCrPerRoom'] = -5,
    };
    for (final e in hostile.entries) {
      test('a code with ${e.key} is refused', () {
        final rules = rulesWith(e.value);
        expect(HouseRules.fromJson(rules).validate(), isNotEmpty);
        expect(ShareCode.parse(codeWith(rules)), isNull);
      });
    }

    test('edited but sane rules still load', () {
      final rules = rulesWith((j) => j['goldPerCrPerRoom'] = 40);
      expect(ShareCode.parse(codeWith(rules)), isA<ShareCodeContent>());
    });

    test('stray separators are not seeds', () {
      for (final t in ['-1', '1-', '·', '12--', ':77FB']) {
        expect(ShareCode.parse(t), isNull, reason: t);
      }
      expect(ShareCode.parse('77FB FDAE'), isA<BareSeed>());
    });
  });
}
