import 'dart:async';
import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:flutter_test/flutter_test.dart';

// Phase 3 of floors and editing: custom maps in saved entries and the
// library (autosave, reopen, preview, duplicate, blank start).

/// A timer that never fires; the tests save with [DungeonLibrary.flush].
class _Idle implements Timer {
  bool _active = true;
  @override
  void cancel() => _active = false;
  @override
  bool get isActive => _active;
  @override
  int get tick => 0;
}

bool _sameFloors(List<DungeonLayout>? a, List<DungeonLayout>? b) =>
    a != null &&
    b != null &&
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i].sameAs(b[i])].every((x) => x);

List<String> _items(Dungeon d) => [for (final i in d.loot.items) '$i'];

void main() {
  late MemoryPrefsStore prefs;
  late DungeonLibrary library;
  late DungeonSession session;

  Future<DungeonLibrary> load() =>
      DungeonLibrary.load(store: prefs, timer: (_, __) => _Idle());

  setUp(() async {
    prefs = MemoryPrefsStore();
    library = await load();
    session = DungeonSession();
  });

  tearDown(() => library.dispose());

  test(
      'an edit in an unstarted session creates an entry with a DELVE2 map '
      'code; reopening rebuilds the same floors and loot', () async {
    library.startNew(session,
        params: const DungeonParams(seed: 4242),
        rules: HouseRules.defaults(),
        started: false);
    await library.flush();
    expect(library.entries, isEmpty);

    session.edit(const DeleteRoom(3));
    await library.flush();
    expect(library.entries, hasLength(1));
    final entry = library.entries.single;
    expect(entry.code, startsWith(ShareCode.prefix2));
    final parsed = ShareCode.parse(entry.code)! as ShareCodeContent;
    expect(_sameFloors(parsed.floors, session.dungeon.floors), isTrue);

    final again = await load();
    addTearDown(again.dispose);
    final stored = again.entries.single;
    expect(_sameFloors(stored.floors, session.dungeon.floors), isTrue);
    final other = DungeonSession();
    again.open(stored, other);
    expect(other.custom, isTrue);
    expect(_sameFloors(other.dungeon.floors, session.dungeon.floors), isTrue);
    expect(_items(other.dungeon), _items(session.dungeon));
    expect(other.dungeon.loot.gold, session.dungeon.loot.gold);
  });

  test('a note on room 20 survives a reload from the library', () async {
    library.startNew(session,
        params: const DungeonParams(floors: 3), rules: HouseRules.defaults());
    expect(session.dungeon.floorOf(20), 2);
    session.setNote(20, 'deep');
    await library.flush();
    final again = await load();
    addTearDown(again.dispose);
    final other = DungeonSession();
    again.open(again.entries.single, other);
    expect(other.notes, {20: 'deep'});
    expect(other.dungeon.floors, hasLength(3));
  });

  test(
      'edit, Generate, reload gives a generated map; undo after Generate '
      'restores the edits and the notes', () async {
    library.startNew(session,
        params: const DungeonParams(), rules: HouseRules.defaults());
    session.edit(const DeleteRoom(3));
    session.setNote(2, 'mine');
    final edited = session.dungeon.floors;
    session.generate();
    await library.flush();
    expect(library.entries.single.floors, isNull);
    expect(library.entries.single.code, startsWith(ShareCode.prefix));
    final again = await load();
    addTearDown(again.dispose);
    final other = DungeonSession();
    again.open(again.entries.single, other);
    expect(other.custom, isFalse);

    session.undo();
    expect(_sameFloors(session.dungeon.floors, edited), isTrue);
    expect(session.notes, {2: 'mine'});
    await library.flush();
    expect(_sameFloors(library.entries.single.floors, edited), isTrue);
    expect(library.entries.single.notes, {2: 'mine'});
  });

  test('the preview of an edited entry is built over its floors', () async {
    library.startNew(session,
        params: const DungeonParams(), rules: HouseRules.defaults());
    session.edit(const DeleteRoom(3));
    await library.flush();
    final preview = library.preview(library.entries.single);
    expect(preview.custom, isTrue);
    expect(_sameFloors(preview.floors, session.dungeon.floors), isTrue);
  });

  test('duplicate keeps the floors and the blank origin', () async {
    library.startBlank(session,
        params: const DungeonParams(gridWidth: 20, gridHeight: 20),
        rules: HouseRules.defaults());
    expect(session.blankOrigin, isTrue);
    expect(library.entries, hasLength(1), reason: 'created at once');
    session.edit(const AddRoom(GridRect(2, 2, 3, 3)));
    await library.close();
    final original = library.entries.single;
    expect(original.blankOrigin, isTrue);
    final copy = library.duplicate(original.id)!;
    expect(copy.blankOrigin, isTrue);
    expect(_sameFloors(copy.floors, original.floors), isTrue);
    expect(copy.code, original.code);
  });

  test('a blank start saves "blank": true and reopens blank', () async {
    library.startBlank(session,
        params: const DungeonParams(floors: 2), rules: HouseRules.defaults());
    await library.flush();
    final raw = jsonDecode(
            (await prefs.getString(SavedDungeonStore.keyFor(library.openId!)))!)
        as Map<String, Object?>;
    expect(raw['blank'], isTrue);
    final again = await load();
    addTearDown(again.dispose);
    final other = DungeonSession();
    again.open(again.entries.single, other);
    expect(other.blankOrigin, isTrue);
    expect(other.dungeon.floors, hasLength(2));
    expect(other.dungeon.floors.every((f) => f.rooms.isEmpty), isTrue);
  });

  test('openShared with floors opens the pasted map as a new entry', () async {
    final source = DungeonSession(started: true)..edit(const DeleteRoom(4));
    library.openShared(session,
        params: source.params,
        rules: source.rules,
        floors: source.dungeon.floors);
    expect(session.custom, isTrue);
    expect(library.entries, hasLength(1));
    expect(_sameFloors(library.entries.single.floors, source.dungeon.floors),
        isTrue);
  });

  test(
      'a blank map\'s share code opens blank elsewhere: Floors + adds an '
      'empty floor', () async {
    final source = DungeonSession(started: true)
      ..startBlank(const DungeonParams(gridWidth: 20, gridHeight: 20));
    source.edit(const AddRoom(GridRect(2, 2, 3, 3)));
    final code = ShareCode.encode(source.params, source.rules,
        floors: source.dungeon.floors, blank: source.blankOrigin);
    final shared = ShareCode.parse(code)! as ShareCodeContent;
    expect(shared.blank, isTrue);
    library.openShared(session,
        params: shared.params,
        rules: shared.rules,
        floors: shared.floors,
        blankOrigin: shared.blank);
    expect(session.blankOrigin, isTrue);
    session.apply(session.params.copyWith(floors: 2));
    expect(session.dungeon.floors, hasLength(2));
    expect(session.dungeon.floors[1].rooms, isEmpty);
    await library.flush();
    expect(library.entries.single.blankOrigin, isTrue);

    // In the app without a library, a paste loads into the session.
    final other = DungeonSession(started: true)
      ..loadShared(shared.params,
          floors: shared.floors, blankOrigin: shared.blank);
    expect(other.blankOrigin, isTrue);
    other.undo();
    expect(other.blankOrigin, isFalse);
  });

  group('SavedDungeon', () {
    final now = DateTime(2026, 12, 12, 10);
    SavedDungeon entry({List<DungeonLayout>? floors, bool blank = false}) =>
        SavedDungeon(
          id: 'a',
          created: now,
          updated: now,
          params: DungeonParams(floors: floors?.length ?? 1),
          rules: HouseRules.defaults(),
          floors: floors,
          blankOrigin: blank,
        );

    test('a v1 record (DELVE1 code, no "blank") still loads', () {
      final code =
          ShareCode.encode(const DungeonParams(), HouseRules.defaults());
      expect(code, startsWith(ShareCode.prefix));
      final back = SavedDungeon.decode(jsonEncode({
        'v': 1,
        'id': 'old',
        'created': now.toUtc().toIso8601String(),
        'updated': now.toUtc().toIso8601String(),
        'code': code,
        'notes': {'1': 'n'},
        'purposes': <String, String>{},
        'palette': 'classicBlue',
      }));
      expect(back, isNotNull);
      expect(back!.floors, isNull);
      expect(back.blankOrigin, isFalse);
      expect(back.code, code);
    });

    test('a record with a DELVE2 map code loads with floors', () {
      final d = DungeonSession(started: true)..edit(const DeleteRoom(4));
      final saved = SavedDungeon(
          id: 'a',
          created: now,
          updated: now,
          params: d.params,
          rules: d.rules,
          floors: d.dungeon.floors);
      expect(saved.code, startsWith(ShareCode.prefix2));
      final back = SavedDungeon.decode(saved.encode())!;
      expect(_sameFloors(back.floors, d.dungeon.floors), isTrue);
      expect(back, saved);
      expect(back.toJson().containsKey('blank'), isFalse);
    });

    test('"blank" is written only when true and counts for ==', () {
      final blank = entry(floors: [DungeonLayout.blank(25, 25)], blank: true);
      expect(blank.toJson()['blank'], isTrue);
      final back = SavedDungeon.decode(blank.encode())!;
      expect(back.blankOrigin, isTrue);
      expect(back, blank);
      expect(back.hashCode, blank.hashCode);
      expect(blank.copyWith(blankOrigin: false), isNot(blank));
    });

    test('copyWith keeps floors unless clearFloors', () {
      final custom = entry(floors: [DungeonLayout.blank(25, 25)]);
      expect(custom.copyWith(title: 'x').floors, isNotNull);
      final cleared = custom.copyWith(clearFloors: true);
      expect(cleared.floors, isNull);
      expect(cleared.code, startsWith(ShareCode.prefix));
    });
  });
}
