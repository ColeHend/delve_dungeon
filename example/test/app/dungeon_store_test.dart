import 'dart:async';
import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

SavedDungeon _entry(String id, int day, {Map<int, String> notes = const {}}) =>
    SavedDungeon(
      id: id,
      created: DateTime(2026, 12, 1),
      updated: DateTime(2026, 12, day),
      params: DungeonParams(seed: day * 1000),
      rules: HouseRules.defaults(),
      notes: notes,
    );

List<String> _index(MemoryPrefsStore prefs) =>
    (jsonDecode(prefs.values[SavedDungeonStore.indexKey]!) as List)
        .cast<String>();

/// A store whose every call throws, like a missing plugin.
class _BrokenStore implements PrefsStore {
  @override
  Future<String?> getString(String key) => throw StateError('no plugin');

  @override
  Future<void> setString(String key, String value) =>
      throw StateError('no plugin');

  @override
  Future<void> remove(String key) => throw StateError('no plugin');

  @override
  Future<Set<String>> keys() => throw StateError('no plugin');
}

/// A store whose reads throw (a plugin that fails once at startup) but
/// whose writes work.
class _UnreadableStore extends MemoryPrefsStore {
  _UnreadableStore(super.values);

  @override
  Future<String?> getString(String key) => throw StateError('read failed');

  @override
  Future<Set<String>> keys() => throw StateError('read failed');
}

/// A store that logs each write when it starts and finishes, and holds
/// every write until the test releases it.
class _GatedStore extends MemoryPrefsStore {
  final log = <String>[];
  final gates = <Completer<void>>[];

  Future<void> _gated(String what, void Function() write) async {
    log.add('start $what');
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    write();
    log.add('end $what');
  }

  @override
  Future<void> setString(String key, String value) =>
      _gated('set $key', () => values[key] = value);

  @override
  Future<void> remove(String key) =>
      _gated('remove $key', () => values.remove(key));
}

void main() {
  test('an entry with 3 floors round-trips through a DELVE2 code', () async {
    final prefs = MemoryPrefsStore();
    final store = SavedDungeonStore(prefs);
    await store.load();
    final deep = SavedDungeon(
      id: 'deep',
      created: DateTime(2026, 12, 1),
      updated: DateTime(2026, 12, 12),
      params: const DungeonParams(floors: 3, seed: 4242),
      rules: HouseRules.defaults().copyWith(goldPerCrPerRoom: 40),
      notes: const {1: 'Way in', 14: 'Floor 2 shrine', 20: 'Lair'},
      purposes: const {12: 'Vault'},
    );
    expect(deep.code, startsWith(ShareCode.prefix2));
    await store.save(deep);
    final back = await SavedDungeonStore(prefs).load();
    expect(back, [deep]);
    expect(back.single.params.floors, 3);
    expect(back.single.notes, deep.notes);
    expect(back.single.purposes, deep.purposes);
    expect(SavedDungeon.fromJson(jsonDecode(deep.encode())), deep);
  });

  test('CRUD and ordering over MemoryPrefsStore', () async {
    final prefs = MemoryPrefsStore();
    final store = SavedDungeonStore(prefs);
    expect(await store.load(), isEmpty);
    expect(prefs.values, isEmpty);

    final a = _entry('a', 3);
    final b = _entry('b', 9);
    final c = _entry('c', 5);
    for (final e in [a, b, c]) {
      await store.save(e);
    }
    expect(store.ids, ['a', 'b', 'c']);
    expect(_index(prefs), ['a', 'b', 'c']);
    expect(prefs.values[SavedDungeonStore.keyFor('b')], b.encode());
    expect(SavedDungeonStore.keyFor('b'), 'delve.dungeon.b');

    // Newest updated first.
    final again = SavedDungeonStore(prefs);
    expect(await again.load(), [b, c, a]);

    // Update: the record changes, the index does not.
    final a2 = a.copyWith(updated: DateTime(2026, 12, 11), notes: {1: 'n'});
    await again.save(a2);
    expect(_index(prefs), ['a', 'b', 'c']);
    expect(await SavedDungeonStore(prefs).load(), [a2, b, c]);

    // Delete: gone from the index and the store.
    await again.delete('b');
    expect(again.ids, ['a', 'c']);
    expect(_index(prefs), ['a', 'c']);
    expect(prefs.values.containsKey(SavedDungeonStore.keyFor('b')), isFalse);
    expect(await SavedDungeonStore(prefs).load(), [a2, c]);
  });

  test('a corrupt record is ignored and its id survives creates and deletes',
      () async {
    final prefs = MemoryPrefsStore();
    final first = SavedDungeonStore(prefs);
    await first.load();
    await first.save(_entry('good', 2));
    await first.save(_entry('bad', 3));
    await first.save(_entry('missing', 4));
    prefs.values[SavedDungeonStore.keyFor('bad')] =
        _entry('bad', 3).encode().replaceFirst('"v":1', '"v":7');
    prefs.values.remove(SavedDungeonStore.keyFor('missing'));
    final badRecord = prefs.values[SavedDungeonStore.keyFor('bad')];

    final store = SavedDungeonStore(prefs);
    expect((await store.load()).map((e) => e.id), ['good']);
    expect(store.ids, ['good', 'bad', 'missing']);

    await store.save(_entry('new', 5));
    expect(_index(prefs), ['good', 'bad', 'missing', 'new']);
    await store.delete('good');
    expect(_index(prefs), ['bad', 'missing', 'new']);
    expect(prefs.values[SavedDungeonStore.keyFor('bad')], badRecord);
    expect((await SavedDungeonStore(prefs).load()).map((e) => e.id), ['new']);
  });

  test('a record filed under another id, or an unreadable index, is skipped',
      () async {
    final prefs = MemoryPrefsStore({
      SavedDungeonStore.indexKey: '["x"]',
      SavedDungeonStore.keyFor('x'): _entry('y', 2).encode(),
    });
    expect(await SavedDungeonStore(prefs).load(), isEmpty);
    expect(
        await SavedDungeonStore(
            MemoryPrefsStore({SavedDungeonStore.indexKey: '{"a": 1}'})).load(),
        isEmpty);
    // Duplicates and non-strings in the index are dropped.
    final dupes = MemoryPrefsStore({
      SavedDungeonStore.indexKey: '["a", "a", 3, ""]',
      SavedDungeonStore.keyFor('a'): _entry('a', 2).encode(),
    });
    final store = SavedDungeonStore(dupes);
    expect((await store.load()).map((e) => e.id), ['a']);
    expect(store.ids, ['a']);
  });

  test('an unreadable or missing index is rebuilt from the record keys',
      () async {
    final records = {
      SavedDungeonStore.keyFor('a'): _entry('a', 2).encode(),
      SavedDungeonStore.keyFor('b'): _entry('b', 3).encode(),
      DelvePrefs.rulesKey: '{}',
    };
    for (final index in ['["a"', '{"a": 1}', null]) {
      final prefs = MemoryPrefsStore({
        ...records,
        if (index != null) SavedDungeonStore.indexKey: index,
      });
      final store = SavedDungeonStore(prefs);
      expect((await store.load()).map((e) => e.id), ['b', 'a'],
          reason: 'index $index');
      await store.idle;
      expect(_index(prefs), ['a', 'b'], reason: 'index $index');
      // A new entry keeps the recovered ones listed.
      await store.save(_entry('c', 4));
      expect(_index(prefs), ['a', 'b', 'c'], reason: 'index $index');
    }
  });

  test('an index that cannot be read or rebuilt is never overwritten',
      () async {
    final prefs = _UnreadableStore({
      SavedDungeonStore.indexKey: '["a"]',
      SavedDungeonStore.keyFor('a'): _entry('a', 2).encode(),
    });
    final store = SavedDungeonStore(prefs);
    expect(await store.load(), isEmpty);
    await store.save(_entry('b', 3));
    await store.delete('b');
    await store.idle;
    expect(prefs.values[SavedDungeonStore.indexKey], '["a"]');
    expect(prefs.values[SavedDungeonStore.keyFor('a')], isNotNull);
  });

  test('overlapping writes stay ordered', () async {
    final prefs = _GatedStore();
    final store = SavedDungeonStore(prefs);
    await store.load();
    final a1 = _entry('a', 2);
    final a2 = a1.copyWith(notes: {1: 'second'});
    var done = 0;
    store.save(a1).then((_) => done++);
    store.save(a2).then((_) => done++);
    store.save(_entry('b', 3)).then((_) => done++);
    store.delete('b').then((_) => done++);

    // Each write starts only after the one before it has finished.
    while (done < 4) {
      await pumpEventQueue();
      final waiting = prefs.gates.where((g) => !g.isCompleted).toList();
      expect(waiting, hasLength(1));
      waiting.single.complete();
      await pumpEventQueue();
    }
    await store.idle;
    expect(done, 4);
    final a = SavedDungeonStore.keyFor('a');
    final b = SavedDungeonStore.keyFor('b');
    const index = SavedDungeonStore.indexKey;
    expect(prefs.log, [
      'start set $a', 'end set $a', //
      'start set $index', 'end set $index',
      'start set $a', 'end set $a',
      'start set $b', 'end set $b',
      'start set $index', 'end set $index',
      'start set $index', 'end set $index',
      'start remove $b', 'end remove $b',
    ]);
    expect(prefs.log, hasLength(14));
    expect(_index(prefs), ['a']);
    expect(prefs.values[a], a2.encode());
    expect(prefs.values.containsKey(b), isFalse);
  });

  test('a broken store never throws', () async {
    final store = SavedDungeonStore(_BrokenStore());
    expect(await store.load(), isEmpty);
    await store.save(_entry('a', 2));
    await store.delete('a');
    await store.idle;
    expect(store.ids, isEmpty);
  });
}
