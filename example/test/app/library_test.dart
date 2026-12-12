import 'dart:async';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:flutter_test/flutter_test.dart';

/// A clock and timers the test moves by hand: [DungeonLibrary]'s debounce
/// timers (through its timer factory) and its `now`.
class _FakeTime {
  DateTime now = DateTime(2026, 12, 12, 10);
  final _timers = <_FakeTimer>[];

  Timer timer(Duration duration, void Function() callback) {
    final t = _FakeTimer(now.add(duration), callback);
    _timers.add(t);
    return t;
  }

  /// Timers scheduled and not yet fired or cancelled.
  int get pending => _timers.where((t) => t.isActive).length;

  /// Moves the clock on by [d], firing every timer that falls due, in
  /// order, with the clock at its due time.
  void elapse(Duration d) {
    final end = now.add(d);
    while (true) {
      final due = _timers.where((t) => t.isActive && !t.due.isAfter(end));
      if (due.isEmpty) break;
      final next = due.reduce((a, b) => b.due.isBefore(a.due) ? b : a);
      now = next.due;
      next.fire();
    }
    now = end;
  }

  void ms(int n) => elapse(Duration(milliseconds: n));
}

class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._callback);

  final DateTime due;
  final void Function() _callback;
  bool _active = true;

  void fire() {
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// House rules that differ from the defaults.
final _custom = HouseRules.defaults()
    .copyWith(goldPerCrPerRoom: 70, bossBonus: 4, topPrizes: 2);

void main() {
  late _FakeTime time;
  late MemoryPrefsStore prefs;
  late DungeonLibrary library;
  late DungeonSession session;

  Future<DungeonLibrary> load() =>
      DungeonLibrary.load(store: prefs, now: () => time.now, timer: time.timer);

  setUp(() async {
    time = _FakeTime();
    prefs = MemoryPrefsStore();
    library = await load();
    session = DungeonSession();
  });

  tearDown(() {
    library.dispose();
    session.dispose();
  });

  /// Starts a desktop-style new dungeon (saved at once) and returns it.
  Future<String> newEntry({int seed = 1001, HouseRules? rules}) async {
    library.startNew(session,
        params: DungeonParams(seed: seed), rules: rules ?? session.rules);
    await library.store.idle;
    return library.openId!;
  }

  String? record(String id) => prefs.values[SavedDungeonStore.keyFor(id)];

  test('a change saves 500 ms after the last one', () async {
    final id = await newEntry();
    final created = library.entry(id)!;
    expect(created.notes, isEmpty);
    final before = record(id);

    time.ms(1000);
    session.setNote(2, 'trap');
    time.ms(300);
    session.setNote(2, 'trap!');
    time.ms(499);
    expect(library.entry(id)!.notes, isEmpty);
    expect(library.hasPendingSave, isTrue);
    expect(time.pending, 1);
    time.ms(1);
    expect(library.hasPendingSave, isFalse);
    final saved = library.entry(id)!;
    expect(saved.notes, {2: 'trap!'});
    expect(
        saved.updated, created.created.add(const Duration(milliseconds: 1800)));
    expect(saved.created, created.created);
    await library.store.idle;
    expect(record(id), isNot(before));
    expect(record(id), saved.encode());

    // Nothing else is pending; time passing writes nothing more.
    time.ms(5000);
    expect(library.entry(id), saved);
  });

  test('selection, zoom, view, tab and equal rules never write', () async {
    final id = await newEntry();
    final saved = library.entry(id)!;
    final values = Map.of(prefs.values);
    var notified = 0;
    library.addListener(() => notified++);

    session.selectRoom(2, openRoomsTab: true);
    session.setInspectorTab(InspectorTab.loot);
    session.zoomIn();
    session.toggleView();
    session.setPhoneCoordinates(true);
    session.setRules(HouseRules.fromJson(session.rules.toJson()));
    expect(library.hasPendingSave, isFalse);
    time.ms(2000);
    await library.store.idle;
    expect(library.entry(id), same(saved));
    expect(prefs.values, values);
    expect(notified, 0);

    // A change that is undone before the debounce writes nothing either.
    session.rerollLoot();
    expect(library.hasPendingSave, isTrue);
    session.undo();
    expect(library.hasPendingSave, isFalse);
    time.ms(2000);
    expect(library.entry(id), same(saved));

    // Palette, rules and params do write.
    for (final change in <void Function()>[
      () => session.setPalette(MapPalette.parchment),
      () => session.setRules(_custom),
      () => session.apply(session.params.copyWith(cr: 12)),
      () => session.setPurpose(1, 'Shrine'),
    ]) {
      final last = library.entry(id)!;
      change();
      time.ms(500);
      expect(library.entry(id), isNot(last));
    }
    final last = library.entry(id)!;
    expect(last.palette, MapPalette.parchment);
    expect(last.rules, _custom);
    expect(last.params.cr, 12);
    expect(last.purposes, {1: 'Shrine'});
  });

  test('an edit 100 ms before close lands in the old entry', () async {
    final id = await newEntry();
    time.ms(1000);
    session.setNote(3, 'late note');
    time.ms(100);
    final closing = library.close();
    expect(library.hasPendingSave, isFalse);
    expect(library.isEditing, isFalse);
    expect(library.openId, isNull);
    expect(library.entry(id)!.notes, {3: 'late note'});
    await closing;
    expect(record(id), library.entry(id)!.encode());

    // The session is no longer watched.
    session.setNote(3, 'after close');
    time.ms(1000);
    expect(library.entry(id)!.notes, {3: 'late note'});
    expect(time.pending, 0);
  });

  test('an edit 100 ms before paste-as-new lands in the old entry', () async {
    final id = await newEntry();
    session.setNote(3, 'late note');
    time.ms(100);
    const shared = DungeonParams(seed: 4242, cr: 8, lootNonce: 2);
    library.openShared(session, params: shared, rules: _custom);
    final newId = library.openId!;
    expect(newId, isNot(id));
    expect(library.entry(id)!.notes, {3: 'late note'});
    expect(library.entry(id)!.params.seed, 1001);
    final pasted = library.entry(newId)!;
    expect(pasted.params, shared);
    expect(pasted.rules, _custom);
    expect(pasted.notes, isEmpty);
    expect(session.params, shared);
    expect(session.rules, same(_custom));
    expect(session.notes, isEmpty);
    expect(library.entries.map((e) => e.id), [newId, id]);
    time.ms(2000);
    expect(library.entry(id)!.notes, {3: 'late note'});
    await library.store.idle;
    final reloaded = await load();
    addTearDown(reloaded.dispose);
    expect(reloaded.entries.map((e) => e.id), [newId, id]);
  });

  test('close() never changes the entry', () async {
    final id = await newEntry();
    library.close();
    await library.store.idle;
    final entry = library.entry(id)!;
    final values = Map.of(prefs.values);

    time.ms(60000);
    library.open(entry, session);
    session.selectRoom(2);
    session.zoomOut();
    time.ms(1000);
    await library.close();
    expect(library.entry(id), same(entry));
    expect(prefs.values, values);
  });

  test('phone New creates nothing until Generate', () async {
    library.prepareSession(session,
        params: const DungeonParams(seed: 5), rules: HouseRules.defaults());
    library.adoptSession(session);
    expect(session.started, isFalse);
    expect(library.isEditing, isTrue);
    session.selectRoom(2);
    session.toggleView();
    session.zoomIn();
    expect(library.hasPendingSave, isFalse);
    time.ms(2000);
    await library.store.idle;
    expect(library.entries, isEmpty);
    expect(library.openId, isNull);
    expect(prefs.values, isEmpty);

    session.generate();
    expect(library.entries, isEmpty);
    time.ms(499);
    expect(library.entries, isEmpty);
    time.ms(1);
    expect(library.entries, hasLength(1));
    expect(library.openId, library.entries.single.id);
    expect(library.entries.single.params, session.params);
    await library.store.idle;
    expect(prefs.values[SavedDungeonStore.indexKey], isNotNull);
  });

  test('leaving the phone form without generating saves nothing', () async {
    library.prepareSession(session,
        params: const DungeonParams(seed: 5), rules: HouseRules.defaults());
    library.adoptSession(session);
    session.selectRoom(2);
    time.ms(100);
    await library.close();
    expect(library.entries, isEmpty);
    expect(prefs.values, isEmpty);
  });

  test('widening with notes but no Generate still saves', () async {
    library.prepareSession(session,
        params: const DungeonParams(seed: 5), rules: HouseRules.defaults());
    library.adoptSession(session);
    session.setNote(1, 'prepped');
    expect(session.started, isFalse);
    time.ms(500);
    expect(library.entries, hasLength(1));
    final e = library.entries.single;
    expect(e.notes, {1: 'prepped'});
    expect(e.params.seed, 5);
    expect(library.openId, e.id);
    await library.store.idle;
    expect(record(e.id), e.encode());
  });

  test('clearing the notes that made an unstarted entry still saves', () async {
    library.prepareSession(session,
        params: const DungeonParams(seed: 5), rules: HouseRules.defaults());
    library.adoptSession(session);
    session.setNote(1, 'prepped');
    time.ms(500);
    final id = library.entries.single.id;
    expect(library.entries.single.notes, {1: 'prepped'});

    session.setNote(1, '');
    expect(session.started, isFalse);
    expect(session.notes, isEmpty);
    expect(library.hasPendingSave, isTrue);
    time.ms(500);
    expect(library.entries.single.notes, isEmpty);

    session.setPalette(MapPalette.night);
    await library.flush();
    final e = library.entries.single;
    expect(e.id, id);
    expect(e.notes, isEmpty);
    expect(e.palette, session.palette);
    expect(record(id), e.encode());
  });

  test('open does not bump updated or reorder', () async {
    final a = await newEntry(seed: 1);
    time.ms(60000);
    final b = await newEntry(seed: 2);
    library.close();
    expect(library.entries.map((e) => e.id), [b, a]);
    final entryA = library.entry(a)!;

    time.ms(60000);
    library.open(entryA, session);
    expect(library.openId, a);
    expect(session.params, entryA.params);
    time.ms(5000);
    expect(library.entry(a), same(entryA));
    expect(library.entries.map((e) => e.id), [b, a]);

    // An edit does bump it and moves it to the top.
    session.setNote(1, 'edited');
    time.ms(500);
    expect(library.entry(a)!.updated, time.now);
    expect(library.entries.map((e) => e.id), [a, b]);
  });

  test('open restores the entry exactly; the session resets', () async {
    final id = await newEntry(seed: 77, rules: _custom);
    session.setNote(2, 'n');
    session.setPurpose(3, 'Vault');
    session.setPalette(MapPalette.night);
    library.close();
    library.prepareSession(session,
        params: const DungeonParams(), rules: HouseRules.defaults());
    expect(session.notes, isEmpty);
    expect(session.rules, HouseRules.defaults());

    final resets = session.resetCount;
    library.open(library.entry(id)!, session);
    expect(session.resetCount, resets + 1);
    expect(session.rules, _custom);
    expect(session.params.seed, 77);
    expect(session.notes, {2: 'n'});
    expect(session.purposeOverrides, {3: 'Vault'});
    expect(session.palette, MapPalette.night);
    expect(session.started, isTrue);
    expect(session.canUndo, isFalse);
  });

  test('duplicate, rename and delete keep names unique', () async {
    final a = await newEntry(seed: 10);
    final b = await newEntry(seed: 20);
    final c = await newEntry(seed: 30);
    library.close();
    final nameA = dungeonName(10);

    // The open entry is left alone.
    library.open(library.entry(c)!, session);
    expect(library.rename(c, 'X'), isFalse);
    expect(library.duplicate(c), isNull);
    expect(library.delete(c), isFalse);
    expect(library.entries, hasLength(3));
    library.close();

    final copy1 = library.duplicate(a)!;
    expect(copy1.displayName, '$nameA (copy)');
    expect(copy1.id, isNot(a));
    expect(copy1.params, library.entry(a)!.params);
    expect(copy1.updated, time.now);
    expect(library.entries.first, copy1);
    final copy2 = library.duplicate(a)!;
    expect(copy2.displayName, '$nameA (copy 2)');
    final copy3 = library.duplicate(copy1.id)!;
    expect(copy3.displayName, '$nameA (copy 3)');

    // Rename to a taken name gets " 2"; empty goes back to generated.
    expect(library.rename(b, nameA), isTrue);
    expect(library.entry(b)!.displayName, '$nameA 2');
    expect(library.rename(b, '  Friday  '), isTrue);
    expect(library.entry(b)!.title, 'Friday');
    final updated = library.entry(b)!.updated;
    expect(library.rename(c, 'Friday'), isTrue);
    expect(library.entry(c)!.title, 'Friday 2');
    expect(library.rename(b, ''), isTrue);
    expect(library.entry(b)!.title, isNull);
    expect(library.entry(b)!.displayName, dungeonName(20));
    expect(library.entry(b)!.updated, updated);
    expect(library.rename('nope', 'X'), isFalse);

    final names = library.entries.map((e) => e.displayName).toList();
    expect(names.toSet(), hasLength(names.length));

    expect(library.delete(copy2.id), isTrue);
    expect(library.entry(copy2.id), isNull);
    expect(library.delete(copy2.id), isFalse);
    await library.store.idle;
    expect(record(copy2.id), isNull);

    // The same code opened twice gives two entries with the generated
    // name and no stored title, so the name keeps following the seed
    // (a title made up here would stick to an unrelated map after
    // Generate).
    const shared = DungeonParams(seed: 30);
    library.openShared(session, params: shared, rules: session.rules);
    final firstShared = library.openId;
    library.openShared(session, params: shared, rules: session.rules);
    expect(library.openId, isNot(firstShared));
    expect(library.openEntry!.displayName, dungeonName(30));
    expect(library.openEntry!.title, isNull);
    expect(session.title, isNull);
    session.generate();
    expect(session.displayName, session.dungeon.name);

    await library.flush();
    final again = await load();
    addTearDown(again.dispose);
    // (Same-time entries may load in any order.)
    expect(again.entries.map((e) => e.displayName),
        unorderedEquals(library.entries.map((e) => e.displayName)));
  });

  test('after a restart everything is back; prefs are untouched', () async {
    final saved = await DelvePrefs.load(prefs);
    await saved.setRules(HouseRules.defaults().copyWith(goldPerCrPerRoom: 20));
    await saved.setPalette(MapPalette.parchment);
    final prefsRules = prefs.values[DelvePrefs.rulesKey];
    final prefsPalette = prefs.values[DelvePrefs.paletteKey];

    final id = await newEntry(seed: 3131, rules: _custom);
    session.setNote(2, 'Mimic in the chest');
    session.setPurpose(4, 'Shrine');
    session.setPalette(MapPalette.night);
    session.apply(session.params.copyWith(cr: 11));
    time.ms(100);
    library.close();
    expect(library.rename(id, 'Friday night'), isTrue);
    await library.flush();
    final before = library.entry(id)!;

    // A new library over the same store, as after an app restart.
    final restarted = await load();
    addTearDown(restarted.dispose);
    final back = restarted.entry(id)!;
    expect(back, before);
    expect(back.notes, {2: 'Mimic in the chest'});
    expect(back.purposes, {4: 'Shrine'});
    expect(back.palette, MapPalette.night);
    expect(back.title, 'Friday night');
    expect(back.rules, _custom);
    expect(back.params.cr, 11);

    final reopened = DungeonSession(
        rules: (await DelvePrefs.load(prefs)).rules,
        palette: MapPalette.parchment);
    addTearDown(reopened.dispose);
    restarted.open(back, reopened);
    expect(reopened.rules, _custom);
    expect(reopened.notes, {2: 'Mimic in the chest'});
    expect(reopened.purposeOverrides, {4: 'Shrine'});
    expect(reopened.palette, MapPalette.night);
    expect(reopened.displayName, 'Friday night');
    expect(reopened.params, back.params);
    await restarted.close();

    final prefsAgain = await DelvePrefs.load(prefs);
    expect(
        prefsAgain.rules, HouseRules.defaults().copyWith(goldPerCrPerRoom: 20));
    expect(prefsAgain.palette, MapPalette.parchment);
    expect(prefs.values[DelvePrefs.rulesKey], prefsRules);
    expect(prefs.values[DelvePrefs.paletteKey], prefsPalette);
  });

  test('flush cancels the timer synchronously and saves', () async {
    final id = await newEntry();
    session.setNote(1, 'x');
    expect(library.hasPendingSave, isTrue);
    final done = library.flush();
    expect(library.hasPendingSave, isFalse);
    expect(time.pending, 0);
    expect(library.entry(id)!.notes, {1: 'x'});
    await done;
    expect(record(id), library.entry(id)!.encode());
    expect(library.isEditing, isTrue);
  });

  test('preview is generated once per code', () async {
    final id = await newEntry(seed: 99, rules: _custom);
    library.close();
    final e = library.entry(id)!;
    final d = library.preview(e);
    expect(identical(library.preview(e), d), isTrue);
    expect(identical(library.preview(e.copyWith(title: 'T')), d), isTrue);
    expect(d.params, e.params);
    expect(d.name, DungeonGenerator(rules: _custom).generate(e.params).name);
  });

  test('now reads the injected clock', () {
    expect(library.now, time.now);
    time.ms(90 * 60 * 1000);
    expect(library.now, DateTime(2026, 12, 12, 11, 30));
  });

  test('load never throws', () async {
    final broken = await DungeonLibrary.load(store: _BrokenStore());
    addTearDown(broken.dispose);
    expect(broken.entries, isEmpty);
    final s = DungeonSession();
    addTearDown(s.dispose);
    broken.startNew(s, params: const DungeonParams(), rules: s.rules);
    expect(broken.entries, hasLength(1));
    await broken.flush();
    await broken.close();
  });

  testWidgets('the default timer debounces 500 ms', (tester) async {
    final lib = await DungeonLibrary.load(store: MemoryPrefsStore());
    final s = DungeonSession();
    lib.startNew(s, params: const DungeonParams(), rules: s.rules);
    final id = lib.openId!;
    s.setNote(1, 'a');
    await tester.pump(const Duration(milliseconds: 499));
    expect(lib.entry(id)!.notes, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(lib.entry(id)!.notes, {1: 'a'});
    s.setNote(1, 'b');
    await lib.flush();
    expect(lib.entry(id)!.notes, {1: 'b'});
    lib.dispose();
    s.dispose();
  });
}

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
