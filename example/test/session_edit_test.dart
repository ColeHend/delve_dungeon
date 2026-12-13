import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:flutter_test/flutter_test.dart';

// Phase 3 of floors and editing: the session's floors, selection, edits,
// undo and redo across edits, and the apply table for generated and
// custom maps.

/// Rules whose gold differs from the defaults.
final _rich = HouseRules.defaults().copyWith(goldPerCrPerRoom: 90);

int _count(DungeonSession s, void Function() act) {
  var n = 0;
  void l() => n++;
  s.addListener(l);
  act();
  s.removeListener(l);
  return n;
}

/// [r] as applied, failing the test if it was refused.
EditApplied _ok(EditResult r) {
  if (r is EditRefused) fail('refused: ${r.reason}');
  return r as EditApplied;
}

/// A free [w]×[h] rect on [layout] (no room overlaps it, one square of
/// margin from other rooms), scanning from the top left.
GridRect _free(DungeonLayout layout, {int w = 2, int h = 2}) {
  for (var y = 1; y + h < layout.height; y++) {
    for (var x = 1; x + w < layout.width; x++) {
      final grown = GridRect(x - 1, y - 1, w + 2, h + 2);
      if (layout.rooms.every((r) => !r.rect.overlaps(grown))) {
        return GridRect(x, y, w, h);
      }
    }
  }
  throw StateError('no free rect');
}

/// A one-square move of room [n] that the editor accepts.
MoveRoom _legalMove(DungeonSession s, int n) {
  for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
    final op = MoveRoom(n, dx, dy);
    if (applyEdit(s.dungeon, s.floorIndex, op) is EditApplied) return op;
  }
  throw StateError('room $n cannot move');
}

bool _sameFloors(List<DungeonLayout> a, List<DungeonLayout> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i].sameAs(b[i])].every((x) => x);

/// Where room [n] is, as note text: notes written with it follow the room.
String _where(DungeonSession s, int n) {
  final r = s.dungeon.roomByNumber(n)!.room;
  return '${r.x},${r.y}';
}

void main() {
  late DungeonSession s;
  setUp(() => s = DungeonSession(started: true));

  group('selection and floors', () {
    test('selectedRoom reads a room selection only', () {
      s.selectRoom(2);
      expect(s.selection, const RoomSelection(2));
      expect(s.selectedRoom, 2);
      final edge = GridEdge.tryParse(s.dungeon.layout.openings.keys.first)!;
      s.select(OpeningSelection(0, edge));
      expect(s.selectedRoom, isNull);
      expect(s.selection, OpeningSelection(0, edge));
      expect(_count(s, () => s.select(OpeningSelection(0, edge))), 0);
    });

    test('selecting a room on another floor shows that floor', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      expect(deep.floorIndex, 0);
      deep.selectRoom(20);
      expect(deep.floorIndex, deep.dungeon.floorOf(20));
      deep.setFloor(0);
      expect(deep.floorIndex, 0);
      deep.setFloor(9);
      expect(deep.floorIndex, 2);
      deep.reset(params: deep.params);
      expect(deep.floorIndex, 0);
    });

    test('selecting the selected room again goes back to its floor', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      final floor = deep.dungeon.floorOf(20)!;
      deep.selectRoom(20, openRoomsTab: true);
      deep.setFloor(0);
      expect(_count(deep, () => deep.selectRoom(20, openRoomsTab: true)), 1);
      expect(deep.floorIndex, floor);
      expect(_count(deep, () => deep.selectRoom(20, openRoomsTab: true)), 0);
      deep.setFloor(0);
      expect(_count(deep, () => deep.select(const RoomSelection(20))), 1);
      expect(deep.floorIndex, floor);
    });

    test('floorIndex is clamped when floors go', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      deep.setFloor(2);
      deep.apply(deep.params.copyWith(floors: 1));
      expect(deep.floorIndex, 0);
    });

    test(
        'setTool(drawCorridor) is accepted and shows the DM view; the '
        'players view resets the tool to Select', () {
      s.setView(MapView.players);
      s.selectRoom(3);
      expect(_count(s, () => s.setTool(DelveTool.drawCorridor)), 1);
      expect(s.tool, DelveTool.drawCorridor);
      expect(s.view, MapView.dm);
      expect(s.selectedRoom, 3, reason: 'a room selection stays');
      final edge = GridEdge.tryParse(s.dungeon.layout.openings.keys.first)!;
      s.select(OpeningSelection(0, edge));
      s.setTool(DelveTool.erase);
      expect(s.selection, isNull, reason: 'other selections clear');
      s.setView(MapView.players);
      expect(s.tool, DelveTool.select);
    });

    test('custom, minGrid and issues', () {
      expect(s.custom, isFalse);
      expect(s.minGrid,
          const GridSize(DungeonParams.minGrid, DungeonParams.minGrid));
      expect(s.issues, same(s.issues));
      s.edit(const SetRoomKind(2, RoomKind.treasure));
      expect(s.custom, isTrue);
      expect(s.minGrid, minGridFor(s.dungeon.floors));
      expect(s.issues.map((i) => i.message),
          checkMap(s.dungeon).map((i) => i.message));
    });
  });

  group('edit', () {
    test('a refused edit changes nothing and does not notify', () {
      final d = s.dungeon;
      late EditResult r;
      expect(_count(s, () => r = s.edit(const DeleteRoom(999))), 0);
      expect(r, isA<EditRefused>());
      expect(s.dungeon, same(d));
      expect(s.canUndo, isFalse);
    });

    test(
        'an applied edit is one step with custom floors, notifies once and '
        'starts the session', () {
      final fresh = DungeonSession();
      expect(fresh.started, isFalse);
      late EditResult r;
      expect(_count(fresh, () => r = fresh.edit(_legalMove(fresh, 2))), 1);
      expect(r, isA<EditApplied>());
      expect(fresh.started, isTrue);
      expect(fresh.custom, isTrue);
      expect(fresh.customFloors, isNotNull);
      expect(fresh.canUndo, isTrue);
      fresh.undo();
      expect(fresh.custom, isFalse);
    });

    test('AddRoom selects the new room', () {
      final rect = _free(s.dungeon.layout);
      final r = _ok(s.edit(AddRoom(rect)));
      expect(s.selection, RoomSelection(r.addedRoom!));
    });

    test(
        'undoing DeleteRoom brings its note back; redo removes it again; a '
        'note typed meanwhile survives both', () {
      s.setNote(3, 'gone');
      s.setPurpose(3, 'Vault');
      s.setNote(5, 'stays');
      s.selectRoom(3);
      final cleared = s.clearedCount;
      s.edit(const DeleteRoom(3));
      expect(s.notes, {5: 'stays'});
      expect(s.purposeOverrides, isEmpty);
      expect(s.selection, isNull);
      expect(s.clearedCount, cleared + 1);
      expect(s.lastCleared, const ClearedWork(notes: true, room: 3));
      s.setNote(6, 'meanwhile');
      s.undo();
      expect(s.notes, {3: 'gone', 5: 'stays', 6: 'meanwhile'});
      expect(s.purposeOverrides, {3: 'Vault'});
      s.redo();
      expect(s.notes, {5: 'stays', 6: 'meanwhile'});
      expect(s.purposeOverrides, isEmpty);
      expect(s.clearedCount, cleared + 1, reason: 'undo/redo never bump it');
    });

    test(
        'a note typed on the room while the delete is undone is dropped '
        'again by redo and back on the next undo', () {
      s.edit(const DeleteRoom(3));
      s.undo();
      s.setNote(3, 'typed later');
      s.redo();
      expect(s.notes.containsKey(3), isFalse);
      s.undo();
      expect(s.notes[3], 'typed later');
    });

    test('SetRoomKind drops the purpose in its own step; undo restores', () {
      final room = s.dungeon.layout.roomsByNumber
          .firstWhere((r) => r.kind == RoomKind.combat);
      final n = room.number;
      s.setPurpose(n, 'Boss lair');
      s.setNote(n, 'keep me');
      final cleared = s.clearedCount;
      _ok(s.edit(SetRoomKind(n, RoomKind.puzzle)));
      expect(s.purposeOverrides[n], isNull);
      expect(s.notes[n], 'keep me');
      expect(s.clearedCount, cleared, reason: 'a kind change is not a loss');
      s.undo();
      expect(s.dungeon.roomByNumber(n)!.room.kind, RoomKind.combat);
      expect(s.purposeOverrides[n], 'Boss lair');
      s.redo();
      expect(s.dungeon.roomByNumber(n)!.room.kind, RoomKind.puzzle);
      expect(s.purposeOverrides[n], isNull);
      s.undo();
      expect(s.purposeOverrides[n], 'Boss lair');
    });

    test('deleting a room without notes clears nothing', () {
      final cleared = s.clearedCount;
      s.edit(const DeleteRoom(3));
      expect(s.clearedCount, cleared);
    });

    test('Renumber: notes and purposes follow the numbers both ways', () {
      s.edit(const DeleteRoom(2));
      final numbers = [for (final r in s.dungeon.layout.rooms) r.number];
      for (final n in numbers) {
        s.setNote(n, _where(s, n));
        s.setPurpose(n, 'P${_where(s, n)}');
      }
      s.selectRoom(numbers.last);
      final selectedAt = _where(s, numbers.last);
      final r = _ok(s.edit(const Renumber()));
      expect(r.renumbered, isNotEmpty);
      void check(String when) {
        expect(s.notes.length, numbers.length, reason: when);
        for (final MapEntry(:key, :value) in s.notes.entries) {
          expect(value, _where(s, key), reason: '$when: note $key');
          expect(s.purposeOverrides[key], 'P$value', reason: when);
        }
        expect(_where(s, s.selectedRoom!), selectedAt, reason: when);
      }

      check('after renumber');
      s.undo();
      check('after undo');
      s.redo();
      check('after redo');
    });

    test(
        'MoveRoom with the room selected keeps the selection through undo '
        'and redo', () {
      s.selectRoom(2);
      s.edit(_legalMove(s, 2));
      expect(s.selectedRoom, 2);
      s.undo();
      expect(s.selectedRoom, 2);
      s.redo();
      expect(s.selectedRoom, 2);
    });

    test('a note typed after a door placement survives undoing it', () {
      final edge = GridEdge.tryParse(s.dungeon.layout.openings.keys.first)!;
      s.edit(SetOpening(edge, DoorType.locked));
      s.setNote(2, 'after');
      s.undo();
      expect(s.notes, {2: 'after'});
      s.redo();
      expect(s.notes, {2: 'after'});
    });

    test('an opening selection clears when its opening goes', () {
      final edge = GridEdge.tryParse(s.dungeon.layout.openings.keys.first)!;
      s.select(OpeningSelection(0, edge));
      s.edit(SetOpening(edge, DoorType.secret));
      expect(s.selection, OpeningSelection(0, edge));
      s.edit(SetOpening(edge, null));
      expect(s.selection, isNull);
    });

    test(
        'RemoveFloor with rooms says "Floor 3" and undo brings its notes '
        'back', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      deep.setNote(20, 'deep');
      deep.setNote(1, 'top');
      deep.setFloor(2);
      deep.edit(const RemoveFloor());
      expect(deep.dungeon.floors, hasLength(2));
      expect(deep.floorIndex, 1);
      expect(deep.notes, {1: 'top'});
      expect(deep.lastCleared, const ClearedWork(notes: true, floor: 3));
      deep.undo();
      expect(deep.notes, {1: 'top', 20: 'deep'});
      expect(deep.dungeon.floors, hasLength(3));
    });
  });

  group('a note on room 20 (floor 3 of 3)', () {
    late DungeonSession deep;
    setUp(() {
      deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      expect(deep.dungeon.floorOf(20), 2);
      deep.setNote(20, 'deep');
    });

    test('survives undo and redo of an unrelated edit', () {
      final room = deep.dungeon.roomByNumber(2)!.room;
      deep.edit(ToggleTrap(GridPoint(room.x, room.y)));
      expect(deep.notes, {20: 'deep'});
      deep.undo();
      expect(deep.notes, {20: 'deep'});
      deep.redo();
      expect(deep.notes, {20: 'deep'});
    });

    test('survives setRules, generated or edited', () {
      deep.setRules(_rich);
      expect(deep.notes, {20: 'deep'});
      deep.edit(const SetRoomKind(2, RoomKind.treasure));
      deep.setRules(HouseRules.defaults());
      expect(deep.notes, {20: 'deep'});
    });
  });

  group('setRules on an edited map', () {
    test('keeps the map and rebuilds loot under the new rules', () {
      final big =
          DungeonSession(params: const DungeonParams(rooms: 10), started: true);
      big.edit(const DeleteRoom(4));
      final floors = big.dungeon.floors;
      final params = big.params;
      final gold = big.dungeon.loot.gold;
      // Rules whose Large band stops below 10 rooms would clamp a
      // generated map; an edited one keeps its params.
      final narrow = _rich.copyWith(sizes: {
        ..._rich.sizes,
        DungeonSize.large: _rich
            .band(DungeonSize.large)
            .copyWith(minRooms: 4, maxRooms: 6, stepperMaxRooms: 6),
      });
      expect(narrow.band(DungeonSize.large).clampRooms(10), lessThan(10));
      big.setRules(narrow);
      expect(big.custom, isTrue);
      expect(_sameFloors(big.dungeon.floors, floors), isTrue);
      expect(big.params, params);
      expect(big.dungeon.loot.gold, isNot(gold));
      expect(
          big.dungeon.loot.gold,
          DungeonGenerator(rules: narrow)
              .build(params, floors: floors)
              .loot
              .gold);
    });
  });

  group('apply on a generated map', () {
    test('Floors+ keeps the floors above and the notes', () {
      s.setNote(2, 'kept');
      final top = s.dungeon.layout;
      s.apply(s.params.copyWith(floors: 2));
      expect(s.dungeon.floors, hasLength(2));
      expect(s.custom, isFalse);
      expect(s.notes, {2: 'kept'});
      expect(s.dungeon.layout.rooms.map((r) => r.rect),
          top.rooms.map((r) => r.rect));
    });

    test(
        'Floors− prunes notes on removed rooms with the trail; the '
        'SnackBar names the floors and undo restores them', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 3), started: true);
      deep.setNote(1, 'top');
      deep.setNote(12, 'middle');
      deep.setNote(20, 'deep');
      final cleared = deep.clearedCount;
      deep.apply(deep.params.copyWith(floors: 1));
      expect(deep.notes, {1: 'top'});
      expect(deep.clearedCount, cleared + 1);
      expect(deep.lastCleared,
          const ClearedWork(notes: true, floor: 2, toFloor: 3));
      deep.setNote(1, 'top, edited');
      deep.undo();
      expect(deep.notes, {1: 'top, edited', 12: 'middle', 20: 'deep'});
      deep.redo();
      expect(deep.notes, {1: 'top, edited'});
    });

    test('Floors− without notes on the removed floors clears nothing', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 2), started: true);
      deep.setNote(1, 'top');
      final cleared = deep.clearedCount;
      deep.apply(deep.params.copyWith(floors: 1));
      expect(deep.clearedCount, cleared);
      expect(deep.notes, {1: 'top'});
    });
  });

  group('apply on a custom map', () {
    setUp(() => s.edit(const SetRoomKind(2, RoomKind.treasure)));

    test(
        'a seed change makes a new generated map: "Map edits cleared", '
        'undo restores the edits and the notes', () {
      final floors = s.dungeon.floors;
      s.setNote(2, 'mine');
      final cleared = s.clearedCount;
      s.apply(s.params.copyWith(seed: s.params.seed + 1));
      expect(s.custom, isFalse);
      expect(s.blankOrigin, isFalse);
      expect(s.notes, isEmpty);
      expect(s.selection, isNull);
      expect(s.clearedCount, cleared + 1);
      expect(s.lastCleared, const ClearedWork(edits: true, notes: true));
      s.undo();
      expect(s.custom, isTrue);
      expect(_sameFloors(s.dungeon.floors, floors), isTrue);
      expect(s.notes, {2: 'mine'});
    });

    test('a seed change without notes still counts the edits', () {
      s.apply(s.params.copyWith(seed: s.params.seed + 1));
      expect(s.lastCleared, const ClearedWork(edits: true));
    });

    test('generate() on a custom map clears the edits too', () {
      final cleared = s.clearedCount;
      s.generate();
      expect(s.custom, isFalse);
      expect(s.clearedCount, cleared + 1);
      expect(s.lastCleared!.edits, isTrue);
      s.undo();
      expect(s.custom, isTrue);
    });

    test('Grid grows the canvas and keeps the work', () {
      final rooms = [for (final r in s.dungeon.layout.rooms) r.rect];
      s.setNote(2, 'kept');
      s.apply(s.params.copyWith(gridWidth: s.params.gridWidth + 3));
      expect(s.custom, isTrue);
      expect(s.dungeon.layout.width, s.params.gridWidth);
      expect([for (final r in s.dungeon.layout.rooms) r.rect], rooms);
      expect(s.notes, {2: 'kept'});
    });

    test('a Grid that would crop is refused and keeps the grid', () {
      final p = s.params;
      final step = s.historyStep;
      expect(
          _count(
              s, () => s.apply(p.copyWith(gridWidth: DungeonParams.minGrid))),
          0);
      expect(s.params, p);
      expect(s.historyStep, same(step));
      // With another change, that change goes through and the grid stays.
      s.apply(p.copyWith(gridWidth: DungeonParams.minGrid, cr: p.cr + 1));
      expect(s.params, p.copyWith(cr: p.cr + 1));
    });

    test('Danger keeps the map', () {
      final floors = s.dungeon.floors;
      s.setNote(2, 'kept');
      final next = s.params.danger == Danger.values.first
          ? Danger.values.last
          : Danger.values.first;
      s.apply(s.params.copyWith(danger: next));
      expect(s.params.danger, next);
      expect(_sameFloors(s.dungeon.floors, floors), isTrue);
      expect(s.notes, {2: 'kept'});
    });

    test('CR keeps the map and the custom floors list', () {
      final floors = s.customFloors;
      s.apply(s.params.copyWith(cr: s.params.cr + 2));
      expect(s.customFloors, same(floors));
      expect(s.custom, isTrue);
      s.rerollLoot();
      expect(s.customFloors, same(floors));
    });

    test(
        'Floors+ adds a generated floor; Floors− removes it with "Floor 2 '
        'removed"', () {
      s.apply(s.params.copyWith(floors: 2));
      expect(s.dungeon.floors, hasLength(2));
      expect(s.dungeon.floors[1].rooms, isNotEmpty);
      final deepNote = s.dungeon.floors[1].rooms.first.number;
      s.setNote(deepNote, 'below');
      final cleared = s.clearedCount;
      s.apply(s.params.copyWith(floors: 1));
      expect(s.dungeon.floors, hasLength(1));
      expect(s.clearedCount, cleared + 1);
      expect(s.lastCleared, const ClearedWork(notes: true, floor: 2));
      s.undo();
      expect(s.notes[deepNote], 'below');
    });

    test('Floors− by several says "Floors 2–3"', () {
      s.apply(s.params.copyWith(floors: 3));
      s.apply(s.params.copyWith(floors: 1));
      expect(s.lastCleared, const ClearedWork(floor: 2, toFloor: 3));
    });
  });

  group('startBlank', () {
    test(
        'blank floors, no rooms, no loot; the first room is the entrance; '
        'Floors+ adds a blank floor', () {
      s.setNote(1, 'old');
      s.startBlank(const DungeonParams(gridWidth: 20, gridHeight: 18));
      expect(s.custom, isTrue);
      expect(s.blankOrigin, isTrue);
      expect(s.started, isTrue);
      expect(s.notes, isEmpty);
      expect(s.canUndo, isFalse);
      expect(s.dungeon.floors, hasLength(1));
      expect(s.dungeon.layout.rooms, isEmpty);
      expect(s.dungeon.layout.width, 20);
      expect(s.dungeon.layout.height, 18);
      expect(s.dungeon.loot.items, isEmpty);
      final r = _ok(s.edit(AddRoom(_free(s.dungeon.layout, w: 3, h: 3))));
      expect(
          s.dungeon.roomByNumber(r.addedRoom!)!.room.kind, RoomKind.entrance);
      s.apply(s.params.copyWith(floors: 2));
      expect(s.dungeon.floors, hasLength(2));
      expect(s.dungeon.floors[1].rooms, isEmpty);
      expect(s.blankOrigin, isTrue);
    });
  });

  group('loadShared', () {
    test('a pasted map is a new map, one undo step', () {
      final source = DungeonSession(started: true)..edit(const DeleteRoom(4));
      final floors = source.dungeon.floors;
      s.setNote(1, 'mine');
      s.loadShared(source.params, floors: floors);
      expect(s.custom, isTrue);
      expect(_sameFloors(s.dungeon.floors, floors), isTrue);
      expect(s.notes, isEmpty);
      expect(s.lastCleared, const ClearedWork(notes: true));
      expect(s.blankOrigin, isFalse);
      // The same map again records nothing.
      final step = s.historyStep;
      final cleared = s.clearedCount;
      s.loadShared(source.params, floors: floors);
      expect(s.historyStep, same(step));
      expect(s.clearedCount, cleared);
      s.undo();
      expect(s.custom, isFalse);
      expect(s.notes, {1: 'mine'});
    });

    test('a generated code over a custom map clears the edits', () {
      s.edit(const DeleteRoom(4));
      s.loadShared(s.params);
      expect(s.custom, isFalse);
      expect(s.lastCleared, const ClearedWork(edits: true));
    });

    test('a pasted map with rules builds it under those rules', () {
      final source = DungeonSession(rules: _rich, started: true)
        ..edit(const DeleteRoom(4));
      s.loadShared(source.params, rules: _rich, floors: source.dungeon.floors);
      expect(s.rules, same(_rich));
      expect(s.dungeon.loot.gold, source.dungeon.loot.gold);
    });
  });

  test('reset with floors and blankOrigin', () {
    final source = DungeonSession(started: true)..edit(const DeleteRoom(4));
    s.reset(
        params: source.params,
        floors: source.dungeon.floors,
        notes: const {4: 'gone', 5: 'kept'},
        blankOrigin: true);
    expect(s.custom, isTrue);
    expect(s.blankOrigin, isTrue);
    expect(s.notes, {5: 'kept'});
    expect(s.customFloors, isNotNull);
  });

  group('notes on rooms a step added', () {
    test('a generated Floors+ keeps them through undo and redo', () {
      s.apply(s.params.copyWith(floors: 2));
      final added = s.dungeon.floors[1].rooms.first.number;
      s.setNote(added, 'boss lair');
      s.setPurpose(added, 'Lair');
      final cleared = s.clearedCount;
      s.undo();
      expect(s.notes, isEmpty);
      s.redo();
      expect(s.notes, {added: 'boss lair'});
      expect(s.purposeOverrides, {added: 'Lair'});
      expect(s.clearedCount, cleared);
    });

    test('AddRoom keeps them through undo and redo', () {
      final r = _ok(s.edit(AddRoom(_free(s.dungeon.layout))));
      s.setNote(r.addedRoom!, 'x');
      s.setNote(1, 'one');
      s.undo();
      expect(s.notes, {1: 'one'});
      s.redo();
      expect(s.notes, {1: 'one', r.addedRoom!: 'x'});
    });

    test('a custom Floors+ keeps them through undo and redo', () {
      s.edit(const SetRoomKind(2, RoomKind.treasure));
      s.apply(s.params.copyWith(floors: 2));
      final added = s.dungeon.floors[1].rooms.first.number;
      s.setNote(added, 'deep');
      s.undo();
      expect(s.notes, isEmpty);
      s.redo();
      expect(s.notes, {added: 'deep'});
    });
  });

  group('loadShared on a generated map, floors only', () {
    test('drops notes on removed floors with a trail; undo restores', () {
      final deep =
          DungeonSession(params: const DungeonParams(floors: 2), started: true);
      deep.setNote(1, 'top');
      deep.setNote(14, 'trap!');
      final cleared = deep.clearedCount;
      deep.loadShared(deep.params.copyWith(floors: 1));
      expect(deep.dungeon.floors, hasLength(1));
      expect(deep.notes, {1: 'top'});
      expect(deep.clearedCount, cleared + 1);
      expect(deep.lastCleared, const ClearedWork(notes: true, floor: 2));
      // A room drawn later with that number starts without the note.
      for (var i = 0; i < 6; i++) {
        _ok(deep.edit(AddRoom(_free(deep.dungeon.layout))));
      }
      expect(deep.dungeon.roomByNumber(14), isNotNull);
      expect(deep.notes, {1: 'top'});
      for (var i = 0; i < 7; i++) {
        deep.undo();
      }
      expect(deep.dungeon.floors, hasLength(2));
      expect(deep.notes, {1: 'top', 14: 'trap!'});
    });
  });

  group('setRules re-clamping a generated map', () {
    test('a note typed after a later edit survives undoing the edit', () {
      final big =
          DungeonSession(params: const DungeonParams(rooms: 10), started: true);
      final narrow = HouseRules.defaults().copyWith(sizes: {
        ...HouseRules.defaults().sizes,
        DungeonSize.large: HouseRules.defaults()
            .band(DungeonSize.large)
            .copyWith(minRooms: 4, maxRooms: 8, stepperMaxRooms: 8),
      });
      big.setRules(narrow);
      expect(big.params.rooms, 8);
      final shown = big.dungeon.floors;
      final room = big.dungeon.roomByNumber(2)!.room;
      big.edit(ToggleTrap(GridPoint(room.x, room.y)));
      big.setNote(3, 'goblin');
      big.selectRoom(3);
      big.undo();
      expect(big.notes, {3: 'goblin'});
      expect(big.selectedRoom, 3);
      expect(big.params.rooms, 8);
      expect(_sameFloors(big.dungeon.floors, shown), isTrue);
    });
  });

  test('a custom Floors+ with a danger change builds the floor in it', () {
    s.edit(const SetRoomKind(2, RoomKind.treasure));
    final other = DungeonSession(started: true)
      ..edit(const SetRoomKind(2, RoomKind.treasure));
    s.apply(s.params.copyWith(floors: 2, danger: Danger.traps));
    other.apply(other.params.copyWith(danger: Danger.traps));
    other.apply(other.params.copyWith(floors: 2));
    expect(s.params, other.params);
    expect(_sameFloors(s.dungeon.floors, other.dungeon.floors), isTrue);
  });

  group('review fixes', () {
    test('an edit that changes nothing records nothing and stays generated',
        () {
      final s = DungeonSession(started: true);
      final before = s.dungeon;
      final corridor = before.layout.corridorCells.first;
      expect(s.edit(PaintCorridor([corridor])), isA<EditApplied>());
      expect(identical(s.dungeon, before), isTrue);
      expect(s.custom, isFalse);
      expect(s.canUndo, isFalse);
      final up = before.layout.stairs!;
      expect(s.edit(SetStairs(up, StairsDirection.up)), isA<EditApplied>());
      expect(s.custom, isFalse);
      expect(s.canUndo, isFalse);
      // A real change still counts.
      _ok(s.edit(const DeleteRoom(3)));
      expect(s.custom, isTrue);
      expect(s.canUndo, isTrue);
    });

    test('the players view lets go of a trap or secret door, not a room', () {
      final s = DungeonSession(started: true);
      final blank = s.params.copyWith(gridWidth: 20, gridHeight: 20);
      s.startBlank(blank);
      _ok(s.edit(const AddRoom(GridRect(2, 2, 4, 4))));
      _ok(s.edit(const AddRoom(GridRect(10, 2, 4, 4))));
      _ok(s.edit(const ToggleTrap(GridPoint(3, 3))));
      s.select(const TrapSelection(0, GridPoint(3, 3)));
      s.setView(MapView.players);
      expect(s.selection, isNull);

      s.setView(MapView.dm);
      _ok(s.edit(const PaintCorridor([
        GridPoint(6, 3),
        GridPoint(7, 3),
        GridPoint(8, 3),
        GridPoint(9, 3)
      ])));
      const wall = GridEdge(6, 3, true);
      _ok(s.edit(const SetOpening(wall, DoorType.secret)));
      s.select(const OpeningSelection(0, wall));
      s.setView(MapView.players);
      expect(s.selection, isNull);

      s.setView(MapView.dm);
      _ok(s.edit(const SetOpening(wall, DoorType.door)));
      s.select(const OpeningSelection(0, wall));
      s.setView(MapView.players);
      expect(s.selection, const OpeningSelection(0, wall));

      s.setView(MapView.dm);
      s.selectRoom(1);
      s.setView(MapView.players);
      expect(s.selection, const RoomSelection(1));
    });

    test('a new map opens on its top floor', () {
      final s = DungeonSession(started: true);
      s.apply(s.params.copyWith(floors: 3));
      s.setFloor(2);
      s.generate();
      expect(s.floorIndex, 0);
      s.setFloor(2);
      s.apply(s.params.copyWith(seed: s.params.seed + 1));
      expect(s.floorIndex, 0);
    });
  });
}
