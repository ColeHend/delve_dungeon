import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';

List<Object> _fingerprint(Dungeon d) => [
      d.meta,
      d.summary,
      d.loot.score,
      d.loot.items.map((i) => i.name).toList().join('|'),
      d.layout.rooms
          .map((r) => '${r.number}:${r.x},${r.y},${r.width},${r.height}')
          .join(';'),
    ];

int _count(DungeonSession s, void Function() act) {
  var n = 0;
  void l() => n++;
  s.addListener(l);
  act();
  s.removeListener(l);
  return n;
}

void main() {
  setUpAll(loadBundledFonts);

  late DungeonSession s;
  setUp(() => s = DungeonSession());

  test('map changes clear selection, notes and purposes', () {
    final changes = <DungeonParams Function(DungeonParams)>[
      (p) => p.copyWith(seed: p.seed + 1),
      (p) => p.copyWith(rooms: p.rooms - 1),
      (p) => p.copyWith(gridWidth: p.gridWidth + 1),
      (p) => p.copyWith(gridHeight: p.gridHeight + 1),
      (p) => p.withSize(DungeonSize.medium, s.rules),
    ];
    for (final c in changes) {
      s = DungeonSession();
      s.selectRoom(2);
      s.setNote(2, 'x');
      s.setPurpose(2, 'Vault');
      s.apply(c(s.params));
      expect(s.selectedRoom, isNull);
      expect(s.notes, isEmpty);
      expect(s.purposeOverrides, isEmpty);
    }
  });

  test('CR, danger and modifiers keep selection and notes', () {
    s.selectRoom(2);
    s.setNote(2, 'x');
    s.apply(s.params.copyWith(danger: Danger.puzzle));
    s.apply(s.params.copyWith(cr: s.params.cr + 1));
    s.apply(s.params.copyWith(noCombat: !s.params.noCombat));
    s.apply(s.params.copyWith(lootNonce: 5));
    expect(s.selectedRoom, 2);
    expect(s.notes[2], 'x');
  });

  test('generate resets nonce and changes seed', () {
    s.rerollLoot();
    final old = s.params;
    s.selectRoom(2);
    s.generate();
    expect(s.params.seed, isNot(old.seed));
    expect(s.params.lootNonce, 0);
    expect(s.selectedRoom, isNull);
  });

  test('generate(from) uses from settings', () {
    final from = s.params.copyWith(cr: 12, danger: Danger.elite);
    s.generate(from);
    expect(s.params.cr, 12);
    expect(s.params.danger, Danger.elite);
    expect(s.params.seed, isNot(from.seed));
  });

  test('reroll keeps map, selection and notes', () {
    s.selectRoom(3);
    s.setNote(3, 'n');
    final rects = _fingerprint(s.dungeon)[4];
    s.rerollLoot();
    expect(_fingerprint(s.dungeon)[4], rects);
    expect(s.params.lootNonce, 1);
    expect(s.selectedRoom, 3);
    expect(s.notes[3], 'n');
  });

  test('undo then redo gives identical dungeons', () {
    s.apply(s.params.copyWith(rooms: s.params.rooms - 1));
    s.rerollLoot();
    s.apply(s.params.copyWith(cr: 9));
    final fps = [_fingerprint(s.dungeon)];
    s.undo();
    final mid = _fingerprint(s.dungeon);
    s.undo();
    s.redo();
    expect(_fingerprint(s.dungeon), mid);
    s.redo();
    expect(_fingerprint(s.dungeon), fps[0]);
    expect(s.canRedo, isFalse);
    expect(s.canUndo, isTrue);
  });

  test('undo of a map change clears selection; loot-only keeps it', () {
    s.apply(s.params.copyWith(rooms: s.params.rooms - 1));
    s.rerollLoot();
    s.selectRoom(2);
    s.undo();
    expect(s.selectedRoom, 2);
    s.undo();
    expect(s.selectedRoom, isNull);
  });

  test('redo tail dropped after a new action', () {
    s.rerollLoot();
    s.rerollLoot();
    s.undo();
    expect(s.canRedo, isTrue);
    s.apply(s.params.copyWith(cr: 3));
    expect(s.canRedo, isFalse);
  });

  test('history capped at 50', () {
    for (var i = 0; i < 80; i++) {
      s.rerollLoot();
    }
    var undos = 0;
    while (s.canUndo) {
      s.undo();
      undos++;
    }
    expect(undos, 49);
  });

  test('zoom bounds and labels', () {
    expect(s.zoomLabel, '100%');
    s.zoomIn();
    s.zoomIn();
    expect(s.zoomLabel, '150%');
    expect(s.canZoomIn, isFalse);
    expect(_count(s, s.zoomIn), 0);
    s.resetZoom();
    expect(s.zoom, 1.0);
    s.zoomOut();
    expect(s.zoomLabel, '75%');
    expect(s.canZoomOut, isFalse);
    expect(_count(s, s.zoomOut), 0);
  });

  test('setTool accepts every tool; drawing tools switch to the DM view',
      () {
    s.setView(MapView.players);
    s.setTool(DelveTool.erase);
    expect(s.tool, DelveTool.erase);
    expect(s.view, MapView.dm);
  });

  test('setRules re-clamps rooms and keeps the seed', () {
    final seed = s.params.seed;
    final r = HouseRules.defaults();
    s.setRules(r);
    expect(s.params.seed, seed);
    expect(s.params.rooms, r.band(s.params.size).clampRooms(s.params.rooms));
    expect(s.rules, same(r));
  });

  test('notes survive reroll, cleared by map change', () {
    s.setNote(1, 'a');
    s.rerollLoot();
    expect(s.notes[1], 'a');
    s.apply(s.params.copyWith(seed: 7));
    expect(s.notes, isEmpty);
    expect(() => s.notes[1] = 'x', throwsUnsupportedError);
  });

  test('listeners notified once per change, not on no-ops', () {
    expect(_count(s, () => s.apply(s.params)), 0);
    expect(_count(s, () => s.apply(s.params.copyWith(seed: 9))), 1);
    expect(_count(s, s.generate), 1);
    expect(_count(s, s.rerollLoot), 1);
    expect(_count(s, () => s.selectRoom(2, openRoomsTab: true)), 1);
    expect(_count(s, () => s.selectRoom(2, openRoomsTab: true)), 0);
    expect(s.inspectorTab, InspectorTab.rooms);
    expect(_count(s, () => s.setInspectorTab(InspectorTab.rooms)), 0);
    expect(_count(s, s.toggleView), 1);
    expect(s.view, MapView.players);
    expect(_count(s, () => s.setPalette(MapPalette.night)), 1);
    expect(_count(s, () => s.setPalette(MapPalette.night)), 0);
    expect(_count(s, () => s.setNote(2, 'z')), 1);
    expect(_count(s, () => s.setNote(2, 'z')), 0);
    expect(_count(s, () => s.setPurpose(2, 'V')), 1);
    expect(_count(s, () => s.setPurpose(2, null)), 1);
    expect(_count(s, s.undo), 1);
    expect(_count(s, s.redo), 1);
    expect(_count(s, () => s.setTool(DelveTool.drawRoom)), 1);
    expect(_count(s, () => s.setTool(DelveTool.drawRoom)), 0);
    expect(_count(s, () => s.setRules(HouseRules.defaults())), 1);
  });

  test('endingRoomNumber is the last room', () {
    expect(s.endingRoomNumber, s.dungeon.layout.rooms.length);
  });

  group('several floors', () {
    late DungeonSession deep;
    setUp(() => deep =
        DungeonSession(params: const DungeonParams(floors: 3), started: true));

    test('endingRoomNumber is the last floor\'s ending room', () {
      final last = deep.dungeon.floors.last;
      expect(deep.endingRoomNumber, last.endingRoom!.number);
      expect(deep.endingRoomNumber, deep.dungeon.totalRooms);
      expect(deep.dungeon.layout.roomByNumberOrNull(deep.endingRoomNumber!),
          isNull);
    });

    test('notes on deeper floors survive pruning', () {
      final second = deep.dungeon.floors[1].rooms.first.number;
      final third = deep.dungeon.floors[2].rooms.last.number;
      expect(second, greaterThan(deep.dungeon.layout.placedRooms));
      deep.setNote(second, 'Floor 2 shrine');
      deep.setPurpose(third, 'Vault');
      deep.setNote(999, 'No such room');
      deep.selectRoom(third);
      // Switching rules rebuilds the map and drops notes on missing rooms.
      deep.setRules(HouseRules.defaults());
      expect(deep.notes, {second: 'Floor 2 shrine'});
      expect(deep.purposeOverrides, {third: 'Vault'});
      expect(deep.selectedRoom, third);
    });
  });

  testWidgets('DungeonScope.of rebuilds dependents', (tester) async {
    var builds = 0;
    var reads = 0;
    await tester.pumpWidget(DungeonScope(
      session: s,
      child: Column(children: [
        Builder(builder: (c) {
          builds++;
          return Text(DungeonScope.of(c).zoomLabel,
              textDirection: TextDirection.ltr);
        }),
        Builder(builder: (c) {
          reads++;
          DungeonScope.read(c);
          return const SizedBox();
        }),
      ]),
    ));
    s.zoomIn();
    await tester.pump();
    expect(builds, 2);
    expect(reads, 1);
    expect(find.text('125%'), findsOneWidget);
  });

  test('started flips on the first change; phone coordinates toggle', () {
    expect(s.started, isFalse);
    expect(DungeonSession(started: true).started, isTrue);
    var calls = 0;
    s.addListener(() => calls++);
    s.setPhoneCoordinates(false);
    expect(calls, 0);
    s.setPhoneCoordinates(true);
    expect(s.phoneCoordinates, isTrue);
    expect(calls, 1);
    s.generate();
    expect(s.started, isTrue);
  });

  test('palette constructor parameter sets the starting map style', () {
    expect(s.palette, MapPalette.classicBlue);
    expect(DungeonSession(palette: MapPalette.night).palette, MapPalette.night);
  });

  test('loadShared applies params as one undo step and notifies once', () {
    final before = s.params;
    final fp = _fingerprint(s.dungeon);
    s.selectRoom(2);
    s.setNote(2, 'x');
    final next = before.copyWith(seed: before.seed + 7, cr: 11, lootNonce: 3);
    expect(_count(s, () => s.loadShared(next)), 1);
    expect(s.params, next);
    expect(s.started, isTrue);
    expect(s.selectedRoom, isNull);
    expect(s.notes, isEmpty);
    expect(_fingerprint(s.dungeon),
        _fingerprint(DungeonGenerator(rules: s.rules).generate(next)));
    expect(s.canUndo, isTrue);
    s.undo();
    expect(s.params, before);
    expect(_fingerprint(s.dungeon), fp);
    expect(s.canUndo, isFalse);
    s.redo();
    expect(s.params, next);
  });

  test('loadShared with rules switches rules and builds the same dungeon', () {
    final theirs = HouseRules.defaults()
        .copyWith(goldPerCrPerRoom: 100, topPrizes: 2, bossBonus: 6);
    final source = DungeonSession(rules: theirs)..generate();
    final next = source.params;
    expect(_count(s, () => s.loadShared(next, rules: theirs)), 1);
    expect(s.rules, same(theirs));
    expect(s.params, next);
    expect(_fingerprint(s.dungeon), _fingerprint(source.dungeon));
    // One history step: undo goes back to the old parameters (under the
    // new rules; rules are not history).
    s.undo();
    expect(s.canUndo, isFalse);
    expect(s.rules, same(theirs));
  });

  test('loadShared with the current params records nothing', () {
    s.loadShared(s.params);
    expect(s.canUndo, isFalse);
    expect(s.started, isTrue);
  });
  test('reset gives one history step, drops notes for missing rooms and '
      'notifies once', () {
    s.rerollLoot();
    s.apply(s.params.copyWith(cr: 9));
    s.selectRoom(2, openRoomsTab: true);
    s.zoomIn();
    final theirs = HouseRules.defaults().copyWith(goldPerCrPerRoom: 80);
    final params = s.params.copyWith(seed: 1234, rooms: 6, lootNonce: 2);
    final before = s.resetCount;
    final cleared = s.clearedCount;
    expect(
        _count(
            s,
            () => s.reset(
                  params: params,
                  rules: theirs,
                  notes: {1: 'entrance', 6: 'boss', 99: 'gone'},
                  purposes: {2: 'Vault', 42: 'gone'},
                  palette: MapPalette.night,
                  title: 'Friday',
                  started: false,
                )),
        1);
    expect(s.params, params);
    expect(s.rules, same(theirs));
    expect(_fingerprint(s.dungeon),
        _fingerprint(DungeonGenerator(rules: theirs).generate(params)));
    expect(s.canUndo, isFalse);
    expect(s.canRedo, isFalse);
    expect(s.selectedRoom, isNull);
    expect(s.inspectorTab, InspectorTab.loot);
    expect(s.zoomLabel, '100%');
    expect(s.notes, {1: 'entrance', 6: 'boss'});
    expect(s.purposeOverrides, {2: 'Vault'});
    expect(s.palette, MapPalette.night);
    expect(s.title, 'Friday');
    expect(s.displayName, 'Friday');
    expect(s.started, isFalse);
    expect(s.resetCount, before + 1);
    expect(s.clearedCount, cleared);

    // Defaults: current rules and palette, no notes, no title, started.
    s.reset(params: const DungeonParams());
    expect(s.rules, same(theirs));
    expect(s.palette, MapPalette.night);
    expect(s.notes, isEmpty);
    expect(s.purposeOverrides, isEmpty);
    expect(s.title, isNull);
    expect(s.started, isTrue);
    expect(s.resetCount, before + 2);
  });

  test('reset builds params exactly as given, without clamping', () {
    final tight = HouseRules.defaults();
    final band = tight.band(DungeonSize.small);
    final params = const DungeonParams(size: DungeonSize.small)
        .copyWith(rooms: band.maxRooms + 3);
    s.reset(params: params, rules: tight);
    expect(s.params.rooms, band.maxRooms + 3);
  });

  test('undo across a map change restores notes and redo clears them again',
      () {
    s.setNote(2, 'trap');
    s.setPurpose(3, 'Vault');
    s.apply(s.params.copyWith(seed: s.params.seed + 1));
    expect(s.notes, isEmpty);
    expect(s.purposeOverrides, isEmpty);
    s.undo();
    expect(s.notes, {2: 'trap'});
    expect(s.purposeOverrides, {3: 'Vault'});
    expect(s.selectedRoom, isNull);
    s.redo();
    expect(s.notes, isEmpty);
    expect(s.purposeOverrides, isEmpty);

    // Notes typed on the new map come back on redo after an undo.
    s.setNote(1, 'new map');
    s.undo();
    expect(s.notes, {2: 'trap'});
    s.redo();
    expect(s.notes, {1: 'new map'});

    // Generate too.
    s.generate();
    expect(s.notes, isEmpty);
    s.undo();
    expect(s.notes, {1: 'new map'});
  });

  test('undo of a loot-only change keeps notes typed since', () {
    s.rerollLoot();
    s.setNote(2, 'after reroll');
    s.undo();
    expect(s.notes, {2: 'after reroll'});
    s.redo();
    expect(s.notes, {2: 'after reroll'});
  });

  test('clearedCount moves only when notes or purposes were non-empty',
      () {
    expect(s.clearedCount, 0);
    s.generate();
    s.apply(s.params.copyWith(rooms: s.params.rooms - 1));
    expect(s.clearedCount, 0);
    s.setNote(2, 'x');
    s.rerollLoot();
    s.apply(s.params.copyWith(cr: s.params.cr + 1));
    expect(s.clearedCount, 0);
    s.generate();
    expect(s.clearedCount, 1);
    s.setPurpose(1, 'Shrine');
    s.loadShared(s.params.copyWith(seed: s.params.seed + 1));
    expect(s.clearedCount, 2);
    // Undo brings them back and redo clears them again; neither counts.
    s.undo();
    expect(s.purposeOverrides, {1: 'Shrine'});
    s.redo();
    expect(s.purposeOverrides, isEmpty);
    expect(s.clearedCount, 2);
    // Neither does reset.
    s.setNote(1, 'y');
    s.reset(params: s.params.copyWith(seed: 5));
    expect(s.clearedCount, 2);
  });

  test('displayName is the title, else the generated name', () {
    expect(s.title, isNull);
    expect(s.displayName, s.dungeon.name);
    expect(s.displayName, dungeonName(s.params.seed));
    s.reset(params: s.params, title: 'The Sunken Vault');
    expect(s.displayName, 'The Sunken Vault');
    // A new map keeps the title; reset without one drops it.
    s.generate();
    expect(s.displayName, 'The Sunken Vault');
    s.reset(params: s.params);
    expect(s.displayName, s.dungeon.name);
  });
}
