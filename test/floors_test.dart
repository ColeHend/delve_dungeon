import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fingerprint.dart';

// Multi-floor generation: the top floor stays what one-floor dungeons always
// were, deeper floors line their stairs up and number on, and loot counts
// every floor.

List<List<Object>> roomRows(DungeonLayout layout) => [
      for (final r in layout.rooms)
        [r.number, r.x, r.y, r.width, r.height, r.kind.name],
    ];

/// The layout as text ([layoutText] leaves out stairs down) with the
/// descent kind read as the ending room, for comparing a deeper dungeon's
/// top floor with a one-floor layout.
String withoutDescent(DungeonLayout l) =>
    layoutText(l).replaceAll(' descent\n', ' end\n');

void main() {
  const layouts = LayoutGenerator();
  final generator = DungeonGenerator();

  group('floorSeed', () {
    test('floor 0 is the seed itself', () {
      for (final s in [0, 1, 2013003182, 0xFFFFFFFF]) {
        expect(floorSeed(s, 0), s);
      }
      expect(floorSeed(0x100000005, 0), 5);
    });

    test('pinned values', () {
      expect([for (var f = 0; f < 5; f++) floorSeed(0, f)],
          [0, 2462723854, 1020716019, 454327756, 1275600319]);
      expect([for (var f = 0; f < 5; f++) floorSeed(2013003182, f)],
          [2013003182, 85423096, 3656094847, 1505262044, 2165446950]);
      expect([for (var f = 0; f < 5; f++) floorSeed(0xFFFFFFFF, f)],
          [4294967295, 920564995, 4230986166, 697614773, 1778835764]);
    });

    test('imul is the low 32 bits of the product', () {
      expect(Mulberry32.imul(0xFFFFFFFF, 0xFFFFFFFF), 1);
      expect(Mulberry32.imul(0x9E3779B9, 3), (0x9E3779B9 * 3) & 0xFFFFFFFF);
      expect(Mulberry32.imul(123456789, 987654321),
          (123456789 * 987654321) & 0xFFFFFFFF);
    });
  });

  group('one floor is unchanged', () {
    // Recorded from the generator before floors existed (commit 783c6df):
    // every layout, name, summary and loot for 600 settings.
    test('fingerprint of 600 one-floor dungeons', () {
      final layoutsText = StringBuffer();
      final rest = StringBuffer();
      for (final p in fingerprintParams()) {
        final d = generator.generate(p);
        expect(d.floors, hasLength(1));
        expect(d.custom, isFalse);
        layoutsText.write(layoutText(d.layout));
        rest.write('${d.name} ${d.summary} ${lootText(d.loot)}\n');
      }
      expect(fnv1a(layoutsText.toString()), 0xc324328b);
      expect(fnv1a(rest.toString()), 0x7a3c6771);
    });
  });

  group('top floor of a deeper dungeon', () {
    test('equals the one-floor layout but for the descent', () {
      for (var seed = 1; seed <= 200; seed++) {
        for (final rooms in const [1, 2, 8]) {
          for (var floors = 1; floors <= 5; floors++) {
            final p = DungeonParams(
              seed: seed,
              rooms: rooms,
              floors: floors,
              danger: Danger.values[seed % 5],
            );
            final top = generator.generate(p).layout;
            final direct = layouts.generate(
              width: p.gridWidth,
              height: p.gridHeight,
              rooms: rooms,
              seed: seed,
              danger: p.danger,
            );
            final why = 'seed $seed rooms $rooms floors $floors';
            expect(direct.stairsDown, isNull);
            if (floors == 1) {
              expect(layoutText(top), layoutText(direct), reason: why);
              expect(top.stairsDown, isNull, reason: why);
              continue;
            }
            expect(withoutDescent(top), layoutText(direct), reason: why);
            expect(top.stairsDown, isNotNull, reason: why);
            expect(top.endingRoom, isNull, reason: why);
            if (top.placedRooms == 1) {
              expect(top.rooms.single.kind, RoomKind.entrance, reason: why);
              expect(
                  top.rooms.single
                      .contains(top.stairsDown!.x, top.stairsDown!.y),
                  isTrue,
                  reason: why);
              expect(top.stairsDown, isNot(top.stairs), reason: why);
            } else {
              final down = top.descentRoom!;
              expect(down.number, top.placedRooms, reason: why);
              expect(
                  top.stairsDown, GridPoint(down.x + down.width ~/ 2, down.y),
                  reason: why);
            }
          }
        }
      }
    });
  });

  group('deeper floors', () {
    test('the default dungeon with 2 floors', () {
      final d = generator.generate(const DungeonParams(floors: 2));
      expect(d.floors, hasLength(2));
      expect(d.floors[0].stairsDown, const GridPoint(18, 2));
      expect(d.floors[1].stairs, const GridPoint(18, 2));
      expect(d.floors[1].stairsDown, isNull);
      expect(roomRows(d.floors[1]), [
        [9, 18, 2, 3, 3, 'landing'],
        [15, 3, 4, 5, 6, 'combat'],
        [16, 3, 14, 4, 6, 'end'],
        [10, 17, 9, 6, 4, 'combat'],
        [12, 12, 12, 3, 3, 'treasure'],
        [11, 16, 17, 6, 6, 'empty'],
        [13, 12, 6, 3, 3, 'combat'],
        [14, 10, 19, 4, 3, 'combat'],
      ]);
      expect(d.summary, 'CR 6 · Large · 2 floors · 16 rooms · Horde');
      expect(d.totalRooms, 16);
      expect(d.finalRoom!.number, 16);
    });

    test('seed 99, 3 floors of 6 rooms on a 30 x 20 grid', () {
      final d = generator.generate(const DungeonParams(
          floors: 3,
          seed: 99,
          rooms: 6,
          danger: Danger.mixed,
          gridWidth: 30,
          gridHeight: 20));
      expect(roomRows(d.floors[1]), [
        [7, 25, 5, 3, 6, 'landing'],
        [9, 11, 10, 5, 4, 'empty'],
        [12, 1, 3, 3, 5, 'descent'],
        [8, 13, 2, 3, 6, 'empty'],
        [10, 1, 11, 3, 4, 'treasure'],
        [11, 6, 9, 3, 6, 'treasure'],
      ]);
      expect(d.floors[1].stairs, const GridPoint(27, 8));
      expect(d.floors[1].stairsDown, const GridPoint(2, 3));
      expect(roomRows(d.floors[2]), [
        [13, 1, 2, 5, 5, 'landing'],
        [17, 14, 4, 6, 4, 'combat'],
        [18, 26, 1, 3, 3, 'end'],
        [15, 9, 11, 3, 5, 'empty'],
        [14, 1, 14, 4, 5, 'trap'],
        [16, 21, 14, 6, 4, 'puzzle'],
      ]);
    });

    test('phone example seed with 2 floors of Traps', () {
      final d = generator.generate(const DungeonParams(
          floors: 2,
          seed: 2237996292,
          rooms: 5,
          size: DungeonSize.medium,
          danger: Danger.traps));
      expect(roomRows(d.floors[1]), [
        [6, 17, 1, 6, 4, 'landing'],
        [7, 19, 13, 3, 7, 'trap'],
        [8, 12, 14, 5, 3, 'treasure'],
        [9, 10, 19, 6, 4, 'trap'],
        [10, 1, 13, 5, 5, 'end'],
      ]);
    });

    test('stairs line up, numbers run on, kinds sit where they belong', () {
      for (var seed = 1; seed <= 150; seed++) {
        final floors = 2 + seed % 4;
        final p = DungeonParams(
          seed: seed * 7919,
          floors: floors,
          rooms: 1 + seed % 10,
          danger: Danger.values[seed % 5],
          gridWidth: 12 + seed % 30,
          gridHeight: 12 + seed % 23,
        );
        final d = generator.generate(p);
        final why = '${p.toJson()}';
        expect(d.floors, hasLength(floors), reason: why);
        final all = <int>[];
        var above = 0;
        for (var k = 0; k < floors; k++) {
          final f = d.floors[k];
          final numbers = f.rooms.map((r) => r.number).toList()..sort();
          expect(numbers.first, above + 1, reason: why);
          expect(numbers, List.generate(f.placedRooms, (i) => above + i + 1),
              reason: why);
          all.addAll(numbers);
          above += f.placedRooms;

          final way = f.entrance!;
          expect(way.number, numbers.first, reason: why);
          expect(way.kind, k == 0 ? RoomKind.entrance : RoomKind.landing,
              reason: why);
          expect(way.contains(f.stairs!.x, f.stairs!.y), isTrue, reason: why);
          if (k > 0) {
            final down = d.floors[k - 1].stairsDown!;
            expect(f.stairs, down, reason: why);
            expect(f.roomAt(down.x, down.y), way, reason: why);
          }
          final last = k == floors - 1;
          expect(f.stairsDown == null, last, reason: why);
          if (!last) {
            expect(f.endingRoom, isNull, reason: why);
            final holder = f.roomAt(f.stairsDown!.x, f.stairsDown!.y)!;
            expect(
                holder.kind, f.placedRooms == 1 ? way.kind : RoomKind.descent,
                reason: why);
            expect(f.stairsDown, isNot(f.stairs), reason: why);
          } else if (f.placedRooms > 1) {
            expect(f.endingRoom, isNotNull, reason: why);
            expect(f.descentRoom, isNull, reason: why);
          }
          for (final r in f.rooms) {
            if (k == 0) expect(r.kind, isNot(RoomKind.landing), reason: why);
            if (k > 0) expect(r.kind, isNot(RoomKind.entrance), reason: why);
            if (!last) expect(r.kind, isNot(RoomKind.end), reason: why);
            if (last) expect(r.kind, isNot(RoomKind.descent), reason: why);
          }
        }
        expect(all, List.generate(d.totalRooms, (i) => i + 1), reason: why);
        for (final n in all) {
          final hit = d.roomByNumber(n)!;
          expect(hit.room.number, n);
          expect(d.floors[hit.floor].rooms, contains(hit.room));
          expect(d.floorOf(n), hit.floor);
        }
        expect(d.roomByNumber(d.totalRooms + 1), isNull);
      }
    });

    test('an arrival is clamped into the grid', () {
      final l = layouts.generate(
          width: 20,
          height: 20,
          rooms: 4,
          seed: 5,
          danger: Danger.horde,
          floor: 1,
          numberOffset: 10,
          arrival: const GridPoint(40, -3));
      expect(l.stairs, const GridPoint(18, 1));
      expect(l.entrance!.kind, RoomKind.landing);
      expect(l.entrance!.number, 11);
      expect(l.roomAt(18, 1), l.entrance);
    });
  });

  group('finalRoom', () {
    test('the end room on the last floor', () {
      for (var seed = 1; seed <= 40; seed++) {
        final d = generator.generate(DungeonParams(seed: seed, floors: 3));
        final end = d.floors.last.endingRoom;
        if (end == null) continue;
        expect(d.finalRoom, end);
        expect(d.floors[0].endingRoom, isNull);
        expect(d.floors[1].endingRoom, isNull);
        expect(d.floors[0].descentRoom, isNotNull);
      }
    });

    test('a one-room, one-floor dungeon ends in room 1', () {
      final d = generator.generate(const DungeonParams(rooms: 1));
      expect(d.finalRoom!.number, 1);
      expect(d.layout.endingRoom, isNull);
      expect(d.layout.entrance!.number, 1);
      expect(d.loot.topPrize?.roomNumber ?? 1, 1);
    });

    test('a one-room floor at the bottom is the final room', () {
      final d = generator.generate(const DungeonParams(rooms: 1, floors: 3));
      expect(d.totalRooms, 3);
      expect(d.finalRoom!.number, 3);
      expect(d.floors.last.rooms.single.kind, RoomKind.landing);
    });
  });

  group('loot across floors', () {
    test('one floor: identical to the calculator without the new arguments',
        () {
      final calc = LootCalculator(HouseRules.defaults());
      for (final p in fingerprintParams().take(300)) {
        final d = generator.generate(p);
        final old = calc.calculate(
          cr: p.cr,
          size: p.size,
          roomCount: d.layout.placedRooms,
          boss: p.bossApplies,
          noCombat: p.noCombatApplies,
          deadEnd: p.deadEnd,
          seed: p.seed,
          lootNonce: p.lootNonce,
        );
        expect(lootText(d.loot), lootText(old), reason: '${p.toJson()}');
      }
    });

    test('several floors: count, top prize, placement and gold', () {
      final rules = HouseRules.defaults();
      for (var seed = 1; seed <= 120; seed++) {
        final p = DungeonParams(
          seed: seed * 31,
          floors: 2 + seed % 4,
          rooms: 1 + seed % 9,
          size: DungeonSize.values[seed % 5],
          danger: Danger.values[(seed ~/ 5) % 5],
          boss: seed % 2 == 0,
          deadEnd: seed % 5 == 0,
          cr: 1 + seed % 20,
        );
        final d = generator.generate(p);
        final why = '${p.toJson()}';
        final band = rules.band(p.size);
        expect(
            d.loot.rolledCount,
            inInclusiveRange(
                band.minItems * p.floors, band.maxItems * p.floors),
            reason: why);
        final finalRoom = d.finalRoom!.number;
        final entrance = d.layout.entrance!.number;
        for (final item in d.loot.items) {
          expect(d.roomByNumber(item.roomNumber), isNotNull, reason: why);
          if (item.isTopPrize) {
            expect(item.roomNumber, finalRoom, reason: why);
          } else if (d.totalRooms > 2) {
            expect(item.roomNumber, isNot(entrance), reason: why);
            expect(item.roomNumber, isNot(finalRoom), reason: why);
          }
        }
        expect(d.loot.topPrize == null, p.deadEnd || d.loot.rolledCount == 0,
            reason: why);
        final multiplier = p.deadEnd ? rules.deadEndGoldMultiplier : 1;
        expect(d.loot.gold,
            p.cr * d.totalRooms * rules.goldPerCrPerRoom * multiplier,
            reason: why);
        expect(
            d.loot.goldFormula, startsWith('${p.cr} × ${d.totalRooms} rooms'));
        expect(d.loot.terms.firstWhere((t) => t.label == 'Rooms').value,
            d.totalRooms);
      }
    });

    test('2 floors of 1 room do not crash', () {
      final d = generator.generate(const DungeonParams(rooms: 1, floors: 2));
      expect(d.totalRooms, 2);
      // Room 1 is the entrance and room 2 the final room, so nothing is
      // left but the final room.
      for (final item in d.loot.items) {
        expect(item.roomNumber, 2);
      }
    });

    test('no rooms at all places nothing', () {
      final r = LootCalculator(HouseRules.defaults()).calculate(
          cr: 5,
          size: DungeonSize.large,
          roomCount: 0,
          boss: true,
          noCombat: false,
          deadEnd: false,
          seed: 1,
          floors: 2,
          placeIn: const [],
          topRoom: null);
      expect(r.items, isEmpty);
      expect(r.gold, 0);
      expect(r.score, 5 + HouseRules.defaults().bossBonus);
      expect(r.rolledCount, greaterThan(0));
    });

    test('previewLoot counts rooms on every floor', () {
      final one = generator.previewLoot(const DungeonParams(rooms: 6));
      final three =
          generator.previewLoot(const DungeonParams(rooms: 6, floors: 3));
      expect(three.terms.firstWhere((t) => t.label == 'Rooms').value, 18);
      expect(three.gold, one.gold * 3);
    });
  });

  group('build and the dungeon API', () {
    test('build over generated floors matches the generated dungeon', () {
      for (final p in const [
        DungeonParams(),
        DungeonParams(floors: 3, seed: 99),
        DungeonParams(rooms: 1, floors: 2, deadEnd: true),
      ]) {
        final g = generator.generate(p);
        final b = generator.build(p, floors: g.floors);
        expect(b.custom, isTrue);
        expect(g.custom, isFalse);
        expect(b.name, g.name);
        expect([for (final f in b.floors) layoutText(f)],
            [for (final f in g.floors) layoutText(f)]);
        expect(identical(b.floors.first, g.floors.first), isTrue);
        // A custom dungeon places loot in list order, so the floors go in
        // materialised (sorted by number) to keep every item in its room.
        final m = generator.build(p, floors: materialise(g));
        expect(lootText(m.loot), lootText(g.loot));
        final plain = generator.build(p);
        expect(plain.custom, isFalse);
        expect(lootText(plain.loot), lootText(g.loot));
      }
    });

    test('withParams keeps a custom dungeon\'s floors', () {
      const p = DungeonParams(floors: 2);
      final g = generator.generate(p);
      final custom = generator.build(p, floors: g.floors);
      final changed = generator.withParams(
          custom, p.copyWith(seed: 7, rooms: 3, cr: 2, gridWidth: 40));
      expect(changed.custom, isTrue);
      expect(identical(changed.floors[0], g.floors[0]), isTrue);
      expect(identical(changed.floors[1], g.floors[1]), isTrue);
      expect(changed.params.cr, 2);
      final rerolled = generator.rerollLoot(custom);
      expect(rerolled.custom, isTrue);
      expect(identical(rerolled.floors[1], g.floors[1]), isTrue);
      expect(rerolled.params.lootNonce, 1);
    });

    test('withParams keeps a custom dungeon\'s floor count in its params', () {
      const p = DungeonParams(floors: 2);
      final custom = generator.build(p, floors: generator.generate(p).floors);
      final changed =
          generator.withParams(custom, custom.params.copyWith(floors: 3));
      expect(changed.floors, hasLength(2));
      expect(changed.params.floors, 2);
      expect(changed.params, custom.params);
    });

    test('generate pulls floors into 1..maxFloors', () {
      final none = generator.generate(const DungeonParams(floors: 0));
      expect(none.floors, hasLength(1));
      expect(none.params.floors, 1);
      expect(layoutText(none.layout),
          layoutText(generator.generate(const DungeonParams()).layout));
      final many = generator.generate(const DungeonParams(floors: 9));
      expect(many.floors, hasLength(DungeonParams.maxFloors));
      expect(many.params.floors, DungeonParams.maxFloors);
    });

    test('withParams regenerates a generated dungeon when floors change', () {
      final g = generator.generate(const DungeonParams());
      final more = generator.withParams(g, g.params.copyWith(floors: 3));
      expect(more.floors, hasLength(3));
      final loot = generator.withParams(more, more.params.copyWith(cr: 9));
      expect(identical(loot.floors[2], more.floors[2]), isTrue);
    });

    test('rerollLoot keeps every floor', () {
      final g = generator.generate(const DungeonParams(floors: 3));
      final r = generator.rerollLoot(g);
      for (var k = 0; k < 3; k++) {
        expect(identical(r.floors[k], g.floors[k]), isTrue);
      }
    });

    test('floors are frozen and params carry floors', () {
      final g = generator.generate(const DungeonParams(floors: 2));
      expect(() => g.floors.add(g.layout), throwsUnsupportedError);
      const p = DungeonParams(floors: 2);
      expect(p, isNot(const DungeonParams()));
      expect(p.copyWith(floors: 1), const DungeonParams());
      expect(p.hashCode, isNot(const DungeonParams().hashCode));
      expect(DungeonParams.fromJson(p.toJson()), p);
      expect(DungeonParams.fromJson(const DungeonParams().toJson()).floors, 1);
      expect(DungeonParams.fromJson({...p.toJson(), 'floors': 9}).floors,
          DungeonParams.maxFloors);
      expect(DungeonParams.fromJson({...p.toJson(), 'floors': 0}).floors, 1);
    });

    test('room labels for the new kinds', () {
      final g = generator.generate(const DungeonParams(floors: 2));
      expect(g.roomLabel(g.floors[0].descentRoom!), 'Stairs down');
      expect(g.roomLabel(g.floors[1].entrance!), 'Landing');
      expect(RoomKind.descent.isStructural, isTrue);
      expect(RoomKind.landing.isStructural, isTrue);
      expect(RoomKind.combat.isStructural, isFalse);
      // New kinds sit at the end, so stored indices never shift.
      expect(RoomKind.values.indexOf(RoomKind.empty), 7);
      expect(RoomKind.values.sublist(8), [RoomKind.descent, RoomKind.landing]);
    });
  });
}
