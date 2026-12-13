import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'dungeon_store.dart';
import 'prefs.dart';
import 'saved_dungeon.dart';
import 'session.dart';
import 'share_actions.dart' show sameHouseRules;

/// Makes the timer [DungeonLibrary] waits on before an autosave. The
/// default is [Timer.new]; tests pass one they can fire by hand.
typedef DebounceTimerFactory = Timer Function(
    Duration duration, void Function() callback);

/// The saved dungeons (the landing screen's list) and the autosave of the
/// one being edited.
///
/// Each dungeon is one [SavedDungeon] entry. While an entry is open, the
/// library listens to the [DungeonSession] showing it and saves every
/// change that matters ([debounce] after the last one), like a document:
///
/// * only while editing (between [open], [startNew], [startBlank],
///   [openShared] or [adoptSession] and [close]), and only once the
///   dungeon is worth keeping: the session has [DungeonSession.started],
///   notes or purposes, or a custom map (a phone New form left alone saves
///   nothing; widening to the desktop editor and typing a note or editing
///   the map does);
/// * only when something kept in an entry changed since the last write:
///   params, rules (compared with `identical`, then [sameHouseRules]),
///   custom floors, notes, purposes, map style or title. Selection, zoom, view and tab
///   changes never write, and opening an entry does not bump its
///   [SavedDungeon.updated].
///
/// The first save of a new dungeon creates its entry and id. The debounce
/// timer captures the open entry's id when it is scheduled and does
/// nothing if another entry is open by the time it fires.
///
/// Switching entries ([close], [open], [startNew], [startBlank],
/// [openShared], [adoptSession]) always runs in this order, so an edit made
/// just before the switch lands in the entry it was made in:
///
/// 1. cancel the debounce timer;
/// 2. save the open entry synchronously into [entries] and queue its
///    store write;
/// 3. stop listening to the session;
/// 4. reset the session to the new dungeon, if there is one;
/// 5. set [openId] and the last-written snapshot;
/// 6. listen again.
///
/// [rename], [duplicate] and [delete] act only on entries that are not
/// open (they are reached from the landing), and keep display names unique
/// ([uniqueName]). Nothing here throws; store failures are logged.
class DungeonLibrary extends ChangeNotifier {
  /// A library over [store] (already loaded) holding [entries], in the
  /// order [SavedDungeonStore.load] gives them. Use [load] to make one from
  /// what is saved.
  ///
  /// [now] is the clock for [SavedDungeon.created] and
  /// [SavedDungeon.updated] (default: [DateTime.now]). [debounce] is how
  /// long after the last change an autosave runs; [timer] makes its timer
  /// (default: [Timer.new]).
  DungeonLibrary(
    this.store, {
    Iterable<SavedDungeon> entries = const [],
    DateTime Function()? now,
    this.debounce = defaultDebounce,
    DebounceTimerFactory? timer,
  })  : _entries = List.of(entries),
        _now = now ?? DateTime.now,
        _makeTimer = timer ?? Timer.new;

  /// The autosave delay after the last change.
  static const defaultDebounce = Duration(milliseconds: 500);

  /// Loads the saved dungeons from [store] (default: [SharedPrefsStore]).
  ///
  /// Never throws: if the store cannot be made or read, the library starts
  /// empty (over a [MemoryPrefsStore] when there is no store at all).
  static Future<DungeonLibrary> load({
    PrefsStore? store,
    DateTime Function()? now,
    Duration debounce = defaultDebounce,
    DebounceTimerFactory? timer,
  }) async {
    PrefsStore prefs;
    try {
      prefs = store ?? SharedPrefsStore();
    } catch (e) {
      debugPrint('DungeonLibrary: no preference store ($e); saving nothing');
      prefs = MemoryPrefsStore();
    }
    final saved = SavedDungeonStore(prefs);
    // SavedDungeonStore.load never throws.
    final entries = await saved.load();
    return DungeonLibrary(saved,
        entries: entries, now: now, debounce: debounce, timer: timer);
  }

  /// Where the entries are saved.
  final SavedDungeonStore store;

  /// How long after the last change an autosave runs.
  final Duration debounce;

  final List<SavedDungeon> _entries;
  final DateTime Function() _now;
  final DebounceTimerFactory _makeTimer;
  final Random _random = Random();
  final Map<String, Dungeon> _previews = {};

  DungeonSession? _session;
  String? _openId;
  _Snapshot? _written;
  Timer? _timer;

  /// The time on the library's clock (the `now` it was made with): what
  /// [SavedDungeon.created] and [SavedDungeon.updated] are stamped with,
  /// and what the landing measures "Edited 2 h ago" from, so tests that
  /// fix the clock get fixed text.
  DateTime get now => _now();

  /// The saved dungeons, newest [SavedDungeon.updated] first.
  List<SavedDungeon> get entries => UnmodifiableListView(_entries);

  /// The entry with [id], or null.
  SavedDungeon? entry(String id) {
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The id of the entry being edited, or null when none is open or the
  /// open dungeon has not been saved yet.
  String? get openId => _openId;

  /// The entry being edited, or null.
  SavedDungeon? get openEntry => _openId == null ? null : entry(_openId!);

  /// Whether a session is being autosaved (an entry is open, saved or not).
  bool get isEditing => _session != null;

  /// Whether an autosave is waiting for its debounce.
  bool get hasPendingSave => _timer != null;

  /// Opens [entry] in [session]: the session is reset to the entry exactly
  /// as it was saved (its own rules snapshot, custom floors, notes,
  /// purposes, map style and title) and is autosaved into it from now on.
  /// Saves the entry that was open first. Does not bump
  /// [SavedDungeon.updated].
  void open(SavedDungeon entry, DungeonSession session) => _switchTo(
        session,
        openId: entry.id,
        reset: () => session.reset(
          params: entry.params,
          rules: entry.rules,
          notes: entry.notes,
          purposes: entry.purposes,
          palette: entry.palette,
          title: entry.title,
          started: true,
          floors: entry.floors,
          blankOrigin: entry.blankOrigin,
        ),
      );

  /// Starts a new dungeon in [session]: resets it to [params] built with
  /// [rules] (exactly as given; clamp first, see [DungeonSession.reset]),
  /// in [palette] (default: the session's) and autosaves it as a new entry.
  /// With [started] (desktop New) the entry is created at once; without
  /// (the phone form) it is created by the first save after Generate or a
  /// note. Saves the entry that was open first.
  ///
  /// [floors] is a custom map to start from (one layout per
  /// [DungeonParams.floors]) and [blankOrigin] whether it is a blank one.
  void startNew(
    DungeonSession session, {
    required DungeonParams params,
    required HouseRules rules,
    MapPalette? palette,
    bool started = true,
    List<DungeonLayout>? floors,
    bool blankOrigin = false,
  }) =>
      _switchTo(
        session,
        reset: () => session.reset(
          params: params,
          rules: rules,
          palette: palette,
          started: started,
          floors: floors,
          blankOrigin: blankOrigin,
        ),
      );

  /// Starts a new dungeon from a blank map in [session]
  /// ([DungeonSession.startBlank]: [params]'s floors and grid, no rooms)
  /// built with [rules], in [palette] (default: the session's), and
  /// autosaves it as a new entry, created at once. Saves the entry that
  /// was open first.
  void startBlank(
    DungeonSession session, {
    required DungeonParams params,
    required HouseRules rules,
    MapPalette? palette,
  }) =>
      startNew(
        session,
        params: params,
        rules: rules,
        palette: palette,
        floors: DungeonSession.blankFloors(params),
        blankOrigin: true,
      );

  /// Opens a shared dungeon ([params] with the [rules] it was built with,
  /// over the pasted map [floors] if it carried one, from a pasted share
  /// code or "Generate with these rules") in [session] as a new entry,
  /// created at once. The entry that was open is saved first and never
  /// overwritten. [palette] defaults to the session's; [blankOrigin] says
  /// the pasted map started blank ([ShareCodeContent.blank]).
  void openShared(
    DungeonSession session, {
    required DungeonParams params,
    required HouseRules rules,
    MapPalette? palette,
    List<DungeonLayout>? floors,
    bool blankOrigin = false,
  }) =>
      startNew(session,
          params: params,
          rules: rules,
          palette: palette,
          floors: floors,
          blankOrigin: floors != null && blankOrigin);

  /// Autosaves [session] as it is into a new entry, without resetting it.
  /// The entry is created at once if the session is already worth keeping
  /// (started, with notes or purposes, or with a custom map), else by its
  /// first save. Saves the entry that was open first.
  void adoptSession(DungeonSession session) => _switchTo(session);

  /// Stops editing: saves the open entry synchronously into [entries] if
  /// anything changed (an unchanged entry is left exactly as it was),
  /// queues its write and stops listening. The session is left as it is;
  /// [prepareSession] resets it later. Call it without awaiting anything
  /// first; the future completes when the queued writes are done.
  Future<void> close() {
    _switchTo(null);
    return store.idle;
  }

  /// Resets [session] for the landing's next New, Open or House rules
  /// action ([DungeonSession.reset] with these arguments, so pass params
  /// already clamped to [rules]) without saving or opening anything. If an
  /// entry is still open it is closed first.
  void prepareSession(
    DungeonSession session, {
    required DungeonParams params,
    required HouseRules rules,
    MapPalette? palette,
    bool started = false,
  }) {
    if (_session != null) close();
    session.reset(
        params: params, rules: rules, palette: palette, started: started);
  }

  /// Renames the entry with [id] to [title], trimmed. An empty or null
  /// title goes back to the generated name. The name is made unique among
  /// the other entries ([uniqueName]). Does not bump
  /// [SavedDungeon.updated]. Returns false (and changes nothing) for an
  /// unknown id or the open entry. The write is queued.
  bool rename(String id, String? title) {
    final old = _closedEntry(id, 'rename');
    if (old == null) return false;
    final generated = dungeonName(old.params.seed);
    final trimmed = title?.trim() ?? '';
    final name =
        uniqueName(trimmed.isEmpty ? generated : trimmed, exceptId: id);
    final renamed = old.copyWith(
        title: name == generated ? null : name, clearTitle: name == generated);
    if (renamed == old) return true;
    _replace(renamed);
    store.save(renamed);
    notifyListeners();
    return true;
  }

  /// Copies the entry with [id] as a new entry named "<name> (copy)" (or
  /// "(copy 2)", ... see [uniqueName]), created now, listed first. Returns
  /// the copy, or null (nothing changes) for an unknown id or the open
  /// entry. The write is queued.
  SavedDungeon? duplicate(String id) {
    final old = _closedEntry(id, 'duplicate');
    if (old == null) return null;
    final now = _now();
    final copy = old.copyWith(
      id: _newId(),
      title: uniqueName(old.displayName, copy: true),
      created: now,
      updated: now,
    );
    _entries.insert(0, copy);
    store.save(copy);
    notifyListeners();
    return copy;
  }

  /// Deletes the entry with [id]. Returns false (nothing changes) for an
  /// unknown id or the open entry. The write is queued.
  bool delete(String id) {
    final old = _closedEntry(id, 'delete');
    if (old == null) return false;
    _entries.removeWhere((e) => e.id == id);
    _prunePreviews();
    store.delete(id);
    notifyListeners();
    return true;
  }

  /// [name] if no other entry (other than [exceptId]) is called that,
  /// else the first free "[name] 2", "[name] 3", ... With [copy], the
  /// first free "[name] (copy)", "[name] (copy 2)", ..., where a copy of a
  /// copy counts on from the original name ("A (copy)" gives
  /// "A (copy 2)").
  String uniqueName(String name, {bool copy = false, String? exceptId}) {
    final taken = {
      for (final e in _entries)
        if (e.id != exceptId) e.displayName,
    };
    if (copy) {
      final base = name.replaceFirst(_copySuffix, '');
      for (var n = 1;; n++) {
        final candidate = n == 1 ? '$base (copy)' : '$base (copy $n)';
        if (!taken.contains(candidate)) return candidate;
      }
    }
    if (!taken.contains(name)) return name;
    for (var n = 2;; n++) {
      final candidate = '$name $n';
      if (!taken.contains(candidate)) return candidate;
    }
  }

  static final _copySuffix = RegExp(r' \(copy(?: \d+)?\)$');

  /// The dungeon [entry] builds (over its custom floors, if any), for its
  /// thumbnail. Built once per share code and kept while an entry has that
  /// code.
  Dungeon preview(SavedDungeon entry) => _previews.putIfAbsent(
      entry.code,
      () => DungeonGenerator(rules: entry.rules)
          .build(entry.params, floors: entry.floors));

  /// Saves a pending change now and completes when every queued write is
  /// done. The debounce timer is cancelled synchronously, before anything
  /// is awaited, so a widget test that calls this leaves no timer pending.
  /// The app calls it when it is paused, hidden or closed.
  Future<void> flush() {
    _cancelTimer();
    _save();
    return store.idle;
  }

  /// Stops listening and drops a pending autosave; call [flush] first to
  /// keep it.
  @override
  void dispose() {
    _cancelTimer();
    _session?.removeListener(_onSessionChanged);
    _session = null;
    super.dispose();
  }

  // ---- Autosave ----

  void _switchTo(DungeonSession? next, {String? openId, VoidCallback? reset}) {
    _cancelTimer(); // 1
    _save(); // 2
    _session?.removeListener(_onSessionChanged); // 3
    _session = null;
    reset?.call(); // 4
    _session = next; // 5
    _openId = openId;
    _written = next != null && openId != null ? _Snapshot.of(next) : null;
    next?.addListener(_onSessionChanged); // 6
    // A new dungeon that is already worth keeping becomes an entry now.
    if (next != null && openId == null) _save();
    notifyListeners();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  // Whether [snap] holds something the open entry does not have yet.
  // worthSaving only gates creating a new entry: once the entry exists,
  // every change is written, even one that empties it again.
  bool _isDirty(_Snapshot snap) {
    final written = _written;
    return (_openId != null || snap.worthSaving) &&
        (written == null || !written.same(snap));
  }

  void _onSessionChanged() {
    final session = _session;
    if (session == null) return;
    _cancelTimer();
    if (!_isDirty(_Snapshot.of(session))) return;
    final id = _openId;
    _timer = _makeTimer(debounce, () {
      _timer = null;
      if (_openId != id || _session != session) return;
      _save();
    });
  }

  // Saves the open session into its entry (creating the entry on the
  // first save) if anything changed: updates [entries] and the snapshot
  // at once and queues the store write.
  void _save() {
    final session = _session;
    if (session == null) return;
    final snap = _Snapshot.of(session);
    if (!_isDirty(snap)) return;
    final now = _now();
    final old = _openId == null ? null : entry(_openId!);
    final saved = old == null
        ? SavedDungeon(
            id: _openId ?? _newId(),
            title: snap.title,
            created: now,
            updated: now,
            params: snap.params,
            rules: snap.rules,
            notes: snap.notes,
            purposes: snap.purposes,
            palette: snap.palette,
            floors: snap.floors,
            blankOrigin: snap.blankOrigin,
          )
        : old.copyWith(
            title: snap.title,
            clearTitle: snap.title == null,
            updated: now,
            params: snap.params,
            rules: snap.rules,
            notes: snap.notes,
            purposes: snap.purposes,
            palette: snap.palette,
            floors: snap.floors,
            clearFloors: snap.floors == null,
            blankOrigin: snap.blankOrigin,
          );
    _entries
      ..removeWhere((e) => e.id == saved.id)
      ..insert(0, saved);
    _openId = saved.id;
    _written = snap;
    _prunePreviews();
    store.save(saved);
    notifyListeners();
  }

  // ---- Helpers ----

  SavedDungeon? _closedEntry(String id, String what) {
    if (id == _openId) {
      debugPrint('DungeonLibrary: cannot $what the open dungeon');
      return null;
    }
    return entry(id);
  }

  void _replace(SavedDungeon e) {
    final i = _entries.indexWhere((x) => x.id == e.id);
    if (i >= 0) _entries[i] = e;
  }

  String _newId() {
    final taken = {...store.ids, for (final e in _entries) e.id};
    while (true) {
      final id = '${_now().microsecondsSinceEpoch.toRadixString(36)}'
          '${_random.nextInt(1 << 32).toRadixString(36)}';
      if (!taken.contains(id)) return id;
    }
  }

  void _prunePreviews() {
    if (_previews.isEmpty) return;
    final codes = {for (final e in _entries) e.code};
    _previews.removeWhere((code, _) => !codes.contains(code));
  }
}

/// What an entry keeps of a session, to tell whether it changed since the
/// last write.
class _Snapshot {
  _Snapshot.of(DungeonSession s)
      : params = s.params,
        rules = s.rules,
        notes = s.notes,
        purposes = s.purposeOverrides,
        palette = s.palette,
        title = s.title,
        started = s.started,
        floors = s.customFloors,
        blankOrigin = s.blankOrigin;

  final DungeonParams params;
  final HouseRules rules;

  /// The session's custom floors, or null for a generated map.
  final List<DungeonLayout>? floors;
  final bool blankOrigin;
  final Map<int, String> notes;
  final Map<int, String> purposes;
  final MapPalette palette;
  final String? title;

  final bool started;

  /// Whether the session is worth saving at all.
  bool get worthSaving =>
      started || notes.isNotEmpty || purposes.isNotEmpty || floors != null;

  static bool _sameFloors(List<DungeonLayout>? a, List<DungeonLayout>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].sameAs(b[i])) return false;
    }
    return true;
  }

  bool same(_Snapshot o) =>
      params == o.params &&
      _sameFloors(floors, o.floors) &&
      blankOrigin == o.blankOrigin &&
      (identical(rules, o.rules) || sameHouseRules(rules, o.rules)) &&
      mapEquals(notes, o.notes) &&
      mapEquals(purposes, o.purposes) &&
      palette == o.palette &&
      title == o.title;
}

/// Provides the app's [DungeonLibrary] to the tree, rebuilding dependents
/// when its entries or open entry change.
class DungeonLibraryScope extends InheritedNotifier<DungeonLibrary> {
  /// Makes [library] available below; null means nothing is saved.
  const DungeonLibraryScope(
      {super.key, required DungeonLibrary? library, required super.child})
      : super(notifier: library);

  /// The nearest library, or null, rebuilding the caller when it changes.
  static DungeonLibrary? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DungeonLibraryScope>()
      ?.notifier;

  /// The nearest library, or null, without subscribing.
  static DungeonLibrary? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DungeonLibraryScope>()?.notifier;
}
