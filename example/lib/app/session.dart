import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/widgets.dart';

/// Which inspector tab is showing (Main.dc.html right panel).
enum InspectorTab { loot, rooms }

/// What the latest bump of [DungeonSession.clearedCount] threw away, for
/// the cleared-work SnackBar's text.
@immutable
class ClearedWork {
  /// Describes cleared work.
  const ClearedWork(
      {this.notes = false,
      this.edits = false,
      this.floor,
      this.toFloor,
      this.room});

  /// DM notes or room purposes were dropped.
  final bool notes;

  /// Hand edits to the map were thrown away (a new generated map replaced
  /// a custom one, or a pasted map replaced it).
  final bool edits;

  /// The first floor removed, counted from 1, when floors were removed.
  final int? floor;

  /// The last floor removed, counted from 1, when several were ([floor]
  /// through [toFloor]); null for one floor.
  final int? toFloor;

  /// The room deleted with its notes (a single DeleteRoom).
  final int? room;

  @override
  bool operator ==(Object other) =>
      other is ClearedWork &&
      other.notes == notes &&
      other.edits == edits &&
      other.floor == floor &&
      other.toFloor == toFloor &&
      other.room == room;

  @override
  int get hashCode => Object.hash(notes, edits, floor, toFloor, room);

  @override
  String toString() => 'ClearedWork(notes: $notes, edits: $edits, '
      'floor: $floor, toFloor: $toFloor, room: $room)';
}

/// What a step made by an edit or a floors change did to room numbers, so
/// undo and redo can carry notes and purposes along with the rooms.
class _Trail {
  _Trail(
      {this.renumbered = const {},
      this.removedRooms = const {},
      this.addedRooms = const {},
      this.clearedPurposes = const {}});

  /// Old to new room numbers.
  final Map<int, int> renumbered;

  /// Room numbers the step removed.
  final Set<int> removedRooms;

  /// Room numbers the step added (rooms of added floors, a drawn room).
  final Set<int> addedRooms;

  /// Rooms (kept by the step) whose purpose override the step clears: a
  /// kind change replaces the purpose label. Their purposes go into
  /// [droppedPurposes] with the removed rooms'.
  final Set<int> clearedPurposes;

  /// The notes and purposes the step dropped with [removedRooms] (and the
  /// purposes of [clearedPurposes]); brought back by undo, refreshed by
  /// redo.
  Map<int, String> droppedNotes = {};
  Map<int, String> droppedPurposes = {};

  /// The notes and purposes on [addedRooms] when the step was undone (the
  /// rooms vanish with it); brought back by redo.
  Map<int, String> addedNotes = {};
  Map<int, String> addedPurposes = {};

  late final Map<int, int> inverse = {
    for (final e in renumbered.entries) e.value: e.key,
  };
}

/// One undo step: the parameters and custom floors, plus the notes and
/// purposes that went with them. [notes] and [purposes] are brought up to
/// date (from the live maps) whenever the session leaves this step, so a
/// step left by a map change keeps the notes it had.
class _Step {
  _Step(this.params, Map<int, String> notes, Map<int, String> purposes,
      {this.customFloors,
      this.blankOrigin = false,
      this.trail,
      this.newMap = false})
      : notes = Map.of(notes),
        purposes = Map.of(purposes);

  final DungeonParams params;
  Map<int, String> notes;
  Map<int, String> purposes;

  /// The hand-edited (or blank) floors, or null for a map generated from
  /// [params].
  final List<DungeonLayout>? customFloors;

  /// Whether this map started blank (Floors+ then adds blank floors).
  final bool blankOrigin;

  /// Set on steps made by an edit or a floors change.
  final _Trail? trail;

  /// Whether this step replaced the map with a new one (Generate, a seed,
  /// rooms, size or generated grid change, a paste), throwing the old
  /// map's notes away.
  final bool newMap;
}

/// Shared app state: the dungeon, its parameters, selection, view, zoom,
/// palette, tool, notes and undo history. Lifted out of the old generator
/// screen; state rules follow the script in Main.dc.html.
class DungeonSession extends ChangeNotifier {
  /// Creates a session and generates the first dungeon from [params].
  ///
  /// [started] marks the dungeon as one the user has already seen (tests,
  /// a restored session); the phone flow then opens on the map. [palette]
  /// is the starting map style (the saved one, at startup).
  DungeonSession(
      {HouseRules? rules,
      DungeonParams params = const DungeonParams(),
      bool started = false,
      MapPalette palette = MapPalette.classicBlue})
      : rules = rules ?? HouseRules.defaults(),
        _started = started,
        _palette = palette {
    generator = DungeonGenerator(rules: this.rules);
    dungeon = generator.build(params);
    _history.add(_Step(params, const {}, const {}));
  }

  /// Zoom factors, as the design's ZOOMS.
  static const zoomSteps = [0.75, 1.0, 1.25, 1.5];

  /// Most history snapshots kept.
  static const historyLimit = 50;

  /// [params]'s floors, blank: what [startBlank] draws on.
  static List<DungeonLayout> blankFloors(DungeonParams params) => [
        for (var i = 0; i < params.floors; i++)
          DungeonLayout.blank(params.gridWidth, params.gridHeight),
      ];

  /// The active house rules (see [setRules]).
  HouseRules rules;

  /// Generator built from [rules].
  late DungeonGenerator generator;

  /// The current dungeon.
  late Dungeon dungeon;

  /// Current parameters (same object as `dungeon.params`).
  DungeonParams get params => dungeon.params;

  MapView _view = MapView.dm;
  MapSelection? _selection;
  int _floorIndex = 0;
  InspectorTab _inspectorTab = InspectorTab.loot;
  int _zoomIndex = 1;
  MapPalette _palette;
  bool _started;
  bool _phoneCoordinates = false;
  DelveTool _tool = DelveTool.select;
  final Map<int, String> _notes = {};
  final Map<int, String> _purposeOverrides = {};

  String? _title;
  int _resetCount = 0;
  int _newMapCount = 0;
  int _clearedCount = 0;
  ClearedWork? _lastCleared;

  Dungeon? _issuesFor;
  List<MapIssue> _issues = const [];

  // History of snapshots with their notes and purposes; the cursor marks
  // the current one. setRules does not record history: undo restores
  // params under the rules active at that time, so it is a settings
  // change, not a dungeon edit.
  final List<_Step> _history = [];
  int _cursor = 0;

  _Step get _step => _history[_cursor];

  /// The current history step, as an opaque token: the same object until
  /// a change records a new step or undo or redo moves away. The
  /// cleared-work SnackBar holds it so its Undo can never pop a later step.
  Object get historyStep => _step;

  /// The name the user gave this dungeon, or null for the generated one
  /// (set by [reset]; a saved entry's title).
  String? get title => _title;

  /// What to call the dungeon: [title], or the generated `dungeon.name`.
  String get displayName => _title ?? dungeon.name;

  /// How many times [reset] has run. Listeners that mirror session state
  /// elsewhere (the saved map style) compare it to tell a whole new
  /// dungeon from an edit.
  int get resetCount => _resetCount;

  /// How many times the map on screen has been replaced by a different
  /// one: a new map step recorded (Generate, a seed, rooms or size change,
  /// a pasted map) or crossed by [undo] or [redo], and every [reset]. An
  /// edit, a floors change or a loot change leaves it alone. The phone map
  /// compares it to put the zoom back to 1x for a new map only.
  int get newMapCount => _newMapCount;

  /// How many times a change has thrown away work: notes or purposes that
  /// were not empty (a new map, a deleted room, removed floors), hand
  /// edits (a new generated or pasted map over a custom one) or a floor
  /// with rooms. The app shows the cleared-work SnackBar ([lastCleared]
  /// says what) when it goes up; [undo] brings the work back. Undo and
  /// redo never move it.
  int get clearedCount => _clearedCount;

  /// What the latest bump of [clearedCount] threw away, or null before
  /// the first.
  ClearedWork? get lastCleared => _lastCleared;

  /// DM or players map view.
  MapView get view => _view;

  /// What is selected on the map, or null.
  MapSelection? get selection => _selection;

  /// Selected room number, or null (also when something other than a room
  /// is selected).
  int? get selectedRoom => switch (_selection) {
        RoomSelection(:final number) => number,
        _ => null,
      };

  /// The floor on screen, 0 for the top. View state, not history.
  int get floorIndex => _floorIndex;

  /// Whether the map is hand-edited or started blank.
  bool get custom => dungeon.custom;

  /// The custom floors of the current step, or null for a generated map.
  /// The same list object until the map itself changes.
  List<DungeonLayout>? get customFloors => _step.customFloors;

  /// Whether the map started blank ([startBlank]): Floors+ then adds blank
  /// floors.
  bool get blankOrigin => _step.blankOrigin;

  /// The smallest grid the generator panel may ask for: the drawn bounds
  /// of a custom map ([minGridFor]), else [DungeonParams.minGrid].
  GridSize get minGrid => custom
      ? minGridFor(dungeon.floors)
      : const GridSize(DungeonParams.minGrid, DungeonParams.minGrid);

  /// The map check's warnings for the current dungeon ([checkMap]).
  List<MapIssue> get issues {
    if (!identical(_issuesFor, dungeon)) {
      _issuesFor = dungeon;
      _issues = List.unmodifiable(checkMap(dungeon));
    }
    return _issues;
  }

  /// Active inspector tab.
  InspectorTab get inspectorTab => _inspectorTab;

  /// Index into [zoomSteps].
  int get zoomIndex => _zoomIndex;

  /// Current zoom factor.
  double get zoom => zoomSteps[_zoomIndex];

  /// Zoom as a percentage label, e.g. "100%".
  String get zoomLabel => '${(zoom * 100).round()}%';

  /// Whether [zoomIn] would change anything.
  bool get canZoomIn => _zoomIndex < zoomSteps.length - 1;

  /// Whether [zoomOut] would change anything.
  bool get canZoomOut => _zoomIndex > 0;

  /// Map colour scheme.
  MapPalette get palette => _palette;

  /// Active editing tool.
  DelveTool get tool => _tool;

  /// Room notes by room number (read-only view).
  Map<int, String> get notes => Map.unmodifiable(_notes);

  /// Purpose label overrides by room number (read-only view).
  Map<int, String> get purposeOverrides => Map.unmodifiable(_purposeOverrides);

  /// Number of the dungeon's final room (the ending room on the deepest
  /// floor; see [Dungeon.finalRoom]), or null if it has no rooms.
  int? get endingRoomNumber => dungeon.finalRoom?.number;

  /// Whether [undo] has anything to restore.
  bool get canUndo => _cursor > 0;

  /// Whether [redo] has anything to restore.
  bool get canRedo => _cursor < _history.length - 1;

  // Whether going from [a] to [b] is a new map. The grid counts only
  // between generated maps: a custom map's grid is resized in place.
  static bool _mapChanged(DungeonParams a, DungeonParams b,
          {bool grid = true}) =>
      a.seed != b.seed ||
      a.rooms != b.rooms ||
      a.size != b.size ||
      (grid && (a.gridWidth != b.gridWidth || a.gridHeight != b.gridHeight));
  // Danger is left out on purpose: it re-rolls room kinds and traps but
  // leaves every room where it is, and the design (Main.dc.html, the danger
  // pick sets only `danger`) keeps the selection and notes. Floors are left
  // out too: a floors change keeps the floors above (see apply).

  void _bump(ClearedWork what) {
    _clearedCount++;
    _lastCleared = what;
  }

  void _clearMapState() {
    _selection = null;
    if (_notes.isNotEmpty || _purposeOverrides.isNotEmpty) {
      _bump(const ClearedWork(notes: true));
    }
    _notes.clear();
    _purposeOverrides.clear();
  }

  // Writes the live notes and purposes into the current step. Runs before
  // anything that leaves the step (a new step, undo, redo), so the step
  // keeps the notes it had when it was left.
  void _stashNotes() {
    final step = _step;
    step.notes = Map.of(_notes);
    step.purposes = Map.of(_purposeOverrides);
  }

  // Records [p] as a new step after the current one, with the notes and
  // purposes as they are now (after any clearing). Callers stash the old
  // step's notes first, before they change anything.
  void _record(DungeonParams p,
      {List<DungeonLayout>? customFloors,
      bool blankOrigin = false,
      _Trail? trail,
      bool newMap = false}) {
    if (_cursor < _history.length - 1) {
      _history.removeRange(_cursor + 1, _history.length);
    }
    _history.add(_Step(p, _notes, _purposeOverrides,
        customFloors: customFloors,
        blankOrigin: blankOrigin,
        trail: trail,
        newMap: newMap));
    if (_history.length > historyLimit) {
      _history.removeRange(0, _history.length - historyLimit);
    }
    _cursor = _history.length - 1;
    if (newMap) _newMapCount++;
  }

  // Records the current dungeon as a step on the same map lineage as the
  // current one (loot, danger, CR, modifiers): same custom floors and
  // blank origin.
  void _recordSameMap() => _record(dungeon.params,
      customFloors:
          dungeon.custom ? _step.customFloors ?? dungeon.floors : null,
      blankOrigin: blankOrigin);

  static void _remap(Map<int, String> m, Map<int, int> by) {
    if (by.isEmpty || m.isEmpty) return;
    final moved = <int, String>{};
    m.removeWhere((n, text) {
      final to = by[n];
      if (to == null) return false;
      moved[to] = text;
      return true;
    });
    m.addAll(moved);
  }

  // Moves the live notes and purposes of [trail]'s removed rooms into the
  // trail (replacing what it held).
  void _dropInto(_Trail trail) {
    trail.droppedNotes = {
      for (final n in trail.removedRooms)
        if (_notes.containsKey(n)) n: _notes.remove(n)!,
    };
    trail.droppedPurposes = {
      for (final n in {...trail.removedRooms, ...trail.clearedPurposes})
        if (_purposeOverrides.containsKey(n)) n: _purposeOverrides.remove(n)!,
    };
  }

  // Rooms in [after] that no room of [before] became: not a renumbered or
  // kept room. Their notes leave with them on undo ([_Trail.addedNotes]).
  static Set<int> _addedRooms(Dungeon before, Dungeon after,
      {Map<int, int> renumbered = const {}, Set<int> removed = const {}}) {
    final kept = {
      for (final f in before.floors)
        for (final r in f.rooms)
          if (!removed.contains(r.number)) renumbered[r.number] ?? r.number,
    };
    return {
      for (final f in after.floors)
        for (final r in f.rooms)
          if (!kept.contains(r.number)) r.number,
    };
  }

  void _clampFloor() {
    final last = dungeon.floors.length - 1;
    if (_floorIndex > last) _floorIndex = last;
    if (_floorIndex < 0) _floorIndex = 0;
  }

  // Whether what [s] points at is on the current map.
  bool _exists(MapSelection s) {
    final floors = dungeon.floors;
    return switch (s) {
      RoomSelection(:final number) => _hasRoom(number),
      OpeningSelection(:final floor, :final edge) => floor >= 0 &&
          floor < floors.length &&
          floors[floor].openings.containsKey(edge.key),
      TrapSelection(:final floor, :final cell) => floor >= 0 &&
          floor < floors.length &&
          floors[floor].traps.contains(cell),
      StairsSelection(:final floor, :final dir) => floor >= 0 &&
          floor < floors.length &&
          (dir == StairsDirection.up
                  ? floors[floor].stairs
                  : floors[floor].stairsDown) !=
              null,
    };
  }

  // Remaps a selected room through [by] and clears a selection whose
  // target is gone.
  void _fixSelection([Map<int, int> by = const {}]) {
    final s = _selection;
    if (s is RoomSelection && by.containsKey(s.number)) {
      _selection = RoomSelection(by[s.number]!);
    }
    if (_selection != null && !_exists(_selection!)) _selection = null;
  }

  // Replaces the map with [next], a new map (generated, or pasted with
  // [floors]): the selection, notes and purposes clear, and the old work
  // counts as cleared when there was any. One step.
  void _newMap(Dungeon next,
      {List<DungeonLayout>? floors, bool blankOrigin = false}) {
    final hadEdits = dungeon.custom;
    final hadNotes = _notes.isNotEmpty || _purposeOverrides.isNotEmpty;
    dungeon = next;
    _selection = null;
    _notes.clear();
    _purposeOverrides.clear();
    if (hadEdits || hadNotes) {
      _bump(ClearedWork(notes: hadNotes, edits: hadEdits));
    }
    // A new map opens on its top floor, as an opened entry does.
    _floorIndex = 0;
    _record(next.params,
        customFloors: floors,
        blankOrigin: floors != null && blankOrigin,
        newMap: true);
  }

  /// Applies changed parameters, following "What each change does to a
  /// map":
  ///
  /// * a generated map: seed, rooms, size or grid make a new map (the
  ///   selection, notes and purposes clear, [clearedCount] goes up if
  ///   there were any); floors regenerate the dungeon, which keeps the
  ///   floors above, so notes stay and only those on removed rooms go
  ///   (undo brings them back); danger, CR and modifiers keep notes;
  /// * a custom map: seed, rooms or size make a new generated map ("Map
  ///   edits cleared"); grid resizes the canvas and keeps the work, but
  ///   never crops (a refused grid keeps the old one, see [minGrid]);
  ///   floors add (blank when [blankOrigin]) or remove floors at the
  ///   bottom; danger, CR and modifiers rebuild loot on the same map.
  ///
  /// One history step, one notification.
  void apply(DungeonParams next) {
    if (next == params) return;
    if (dungeon.custom) {
      _applyCustom(next);
      return;
    }
    _stashNotes();
    _applyGenerated(next, generator.withParams(dungeon, next));
    _started = true;
    notifyListeners();
  }

  // Moves a generated map to [nextDungeon], built from [next] (notes
  // already stashed): a new map, a floors change (trail, snackbar) or a
  // loot/danger change, as [apply] describes. Records one step.
  void _applyGenerated(DungeonParams next, Dungeon nextDungeon) {
    if (_mapChanged(params, next)) {
      dungeon = nextDungeon;
      _clearMapState();
      _floorIndex = 0;
      _record(dungeon.params, newMap: true);
    } else if (next.floors != params.floors) {
      final before = dungeon;
      dungeon = nextDungeon;
      final trail = _Trail(removedRooms: {
        for (final f in before.floors)
          for (final r in f.rooms)
            if (!_hasRoom(r.number)) r.number,
      }, addedRooms: _addedRooms(before, dungeon));
      _dropInto(trail);
      if (trail.droppedNotes.isNotEmpty || trail.droppedPurposes.isNotEmpty) {
        _bump(ClearedWork(
            notes: true,
            floor: next.floors + 1,
            toFloor: before.floors.length > next.floors + 1
                ? before.floors.length
                : null));
      }
      _fixSelection();
      _clampFloor();
      _record(dungeon.params, trail: trail);
    } else {
      dungeon = nextDungeon;
      _fixSelection();
      _clampFloor();
      _record(dungeon.params);
    }
  }

  void _applyCustom(DungeonParams next) {
    if (_mapChanged(params, next, grid: false)) {
      _stashNotes();
      _newMap(generator.generate(next));
      _started = true;
      notifyListeners();
      return;
    }
    var cur = dungeon;
    var floorsChanged = false;
    // Grid: resize the canvas; a crop is refused and the old grid stays.
    if (next.gridWidth != params.gridWidth ||
        next.gridHeight != params.gridHeight) {
      final r = applyEdit(
          cur, _floorIndex, ResizeGrid(next.gridWidth, next.gridHeight));
      if (r is EditApplied) {
        cur = generator.build(r.params, floors: r.floors);
        floorsChanged = true;
      }
    }
    // Floors: add or remove at the bottom, one at a time. Added floors
    // follow the new danger.
    final removed = <int>{};
    final oldCount = cur.floors.length;
    final want = next.floors.clamp(1, DungeonParams.maxFloors);
    if (want > oldCount && next.danger != cur.params.danger) {
      cur = generator.build(cur.params.copyWith(danger: next.danger),
          floors: cur.floors);
    }
    while (cur.floors.length != want) {
      final op = cur.floors.length < want
          ? AddFloor(blank: blankOrigin)
          : const RemoveFloor();
      final r = applyEdit(cur, _floorIndex.clamp(0, cur.floors.length - 1), op);
      if (r is! EditApplied) break;
      removed.addAll(r.removedRooms);
      cur = generator.build(r.params, floors: r.floors);
      floorsChanged = true;
    }
    final p = next.copyWith(
      gridWidth: cur.params.gridWidth,
      gridHeight: cur.params.gridHeight,
      floors: cur.floors.length,
    );
    if (p == params && !floorsChanged) return;
    _stashNotes();
    final floors =
        floorsChanged ? cur.floors : _step.customFloors ?? cur.floors;
    final before = dungeon;
    dungeon = generator.build(p, floors: floors);
    final trail = _Trail(
        removedRooms: removed,
        addedRooms: _addedRooms(before, dungeon, removed: removed));
    _dropInto(trail);
    if (cur.floors.length < oldCount) {
      final hadNotes =
          trail.droppedNotes.isNotEmpty || trail.droppedPurposes.isNotEmpty;
      if (removed.isNotEmpty || hadNotes) {
        final first = cur.floors.length + 1;
        _bump(ClearedWork(
            notes: hadNotes,
            floor: first,
            toFloor: oldCount > first ? oldCount : null));
      }
    }
    _fixSelection();
    _clampFloor();
    _record(p,
        customFloors: floors,
        blankOrigin: blankOrigin,
        trail: floorsChanged ? trail : null);
    _started = true;
    notifyListeners();
  }

  /// Applies a hand edit to the floor on screen ([floorIndex]) with
  /// [applyEdit]. A refusal is returned and changes nothing. An applied
  /// edit becomes one history step: notes and purposes follow renumbered
  /// rooms, those of removed rooms are dropped (undo brings them back and
  /// [clearedCount] goes up), a [SetRoomKind] drops that room's purpose
  /// override in the same step (undo brings it back), the selection follows its room (an added
  /// room is selected) and the session counts as [started]. Notifies once.
  ///
  /// An edit that changes nothing (a corridor over corridor, stairs put
  /// where they are, Renumber on numbers already in order) is returned as
  /// applied but records nothing: no undo step, and a generated map stays
  /// generated. [dungeon] is then the same object as before.
  EditResult edit(EditOp op) {
    final result = applyEdit(dungeon, _floorIndex, op);
    if (result is! EditApplied) return result;
    if (_changesNothing(op, result)) return result;
    final oldCount = dungeon.floors.length;
    _stashNotes();
    final before = dungeon;
    dungeon = generator.build(result.params, floors: result.floors);
    final trail = _Trail(
        renumbered: result.renumbered,
        removedRooms: result.removedRooms,
        addedRooms: _addedRooms(before, dungeon,
            renumbered: result.renumbered, removed: result.removedRooms),
        clearedPurposes: op is SetRoomKind ? {op.number} : const {});
    _remap(_notes, trail.renumbered);
    _remap(_purposeOverrides, trail.renumbered);
    _dropInto(trail);
    _record(result.params,
        customFloors: result.floors, blankOrigin: blankOrigin, trail: trail);
    _clampFloor();
    _fixSelection(trail.renumbered);
    final added = result.addedRoom;
    if (added != null) {
      _selection = RoomSelection(added);
      _floorIndex = dungeon.floorOf(added) ?? _floorIndex;
    }
    // A purpose a kind change replaced is not cleared work.
    final hadNotes = trail.droppedNotes.isNotEmpty ||
        trail.droppedPurposes.keys.any(trail.removedRooms.contains);
    if (op is RemoveFloor) {
      if (result.removedRooms.isNotEmpty || hadNotes) {
        _bump(ClearedWork(notes: hadNotes, floor: oldCount));
      }
    } else if (hadNotes) {
      _bump(
          ClearedWork(notes: true, room: op is DeleteRoom ? op.number : null));
    }
    _started = true;
    notifyListeners();
    return result;
  }

  /// Rolls a new seed (loot nonce 0), using [from]'s settings if given,
  /// else the current ones: always a new generated map. Clears selection,
  /// notes and purposes, and hand edits on a custom map.
  void generate([DungeonParams? from]) {
    final next = (from ?? params)
        .copyWith(seed: DungeonGenerator.randomSeed(), lootNonce: 0);
    _stashNotes();
    _newMap(generator.generate(next));
    _started = true;
    notifyListeners();
  }

  /// New loot on the same map; keeps selection and notes.
  void rerollLoot() {
    _stashNotes();
    dungeon = generator.rerollLoot(dungeon);
    _started = true;
    _recordSameMap();
    notifyListeners();
  }

  // Moves one step to [cursor]. Across a new map the selection clears and
  // the notes and purposes become the ones that step had. Across an edit
  // or a floors change the notes follow the rooms (the step's trail), so
  // a note typed since survives. Otherwise (loot, CR, danger, modifiers)
  // they stay as they are, so a note typed after a reroll survives undoing
  // the reroll.
  void _moveTo(int cursor) {
    _stashNotes();
    final from = _step;
    final forward = cursor > _cursor;
    final crossed = forward ? _history[cursor] : from;
    final target = _history[cursor];
    final bothGenerated =
        from.customFloors == null && target.customFloors == null;
    final mapChanged = crossed.newMap ||
        _mapChanged(params, target.params, grid: bothGenerated);
    _cursor = cursor;
    dungeon = generator.build(target.params, floors: target.customFloors);
    final trail = crossed.trail;
    if (mapChanged) {
      _newMapCount++;
      _selection = null;
      _notes
        ..clear()
        ..addAll(target.notes);
      _purposeOverrides
        ..clear()
        ..addAll(target.purposes);
    } else if (trail != null) {
      if (forward) {
        _remap(_notes, trail.renumbered);
        _remap(_purposeOverrides, trail.renumbered);
        _dropInto(trail);
        _notes.addAll(trail.addedNotes);
        _purposeOverrides.addAll(trail.addedPurposes);
        _fixSelection(trail.renumbered);
      } else {
        trail.addedNotes = {
          for (final n in trail.addedRooms)
            if (_notes.containsKey(n)) n: _notes.remove(n)!,
        };
        trail.addedPurposes = {
          for (final n in trail.addedRooms)
            if (_purposeOverrides.containsKey(n))
              n: _purposeOverrides.remove(n)!,
        };
        _remap(_notes, trail.inverse);
        _remap(_purposeOverrides, trail.inverse);
        _notes.addAll(trail.droppedNotes);
        _purposeOverrides.addAll(trail.droppedPurposes);
        _fixSelection(trail.inverse);
      }
    }
    _dropNotesForMissingRooms();
    _fixSelection();
    _clampFloor();
    notifyListeners();
  }

  /// Steps back in history; does not add history. Undoing a map change
  /// brings back the notes and purposes the earlier map had; undoing an
  /// edit brings back the notes of the rooms it removed.
  void undo() {
    if (!canUndo) return;
    _moveTo(_cursor - 1);
  }

  /// Steps forward in history; does not add history. Redoing a map change
  /// restores that map's notes (none, if it never had any).
  void redo() {
    if (!canRedo) return;
    _moveTo(_cursor + 1);
  }

  bool _hasRoom(int n) => dungeon.roomByNumber(n) != null;

  // Rules can change between steps (setRules is not history), so a step's
  // notes may name rooms the rebuilt map no longer has.
  void _dropNotesForMissingRooms() {
    _notes.removeWhere((n, _) => !_hasRoom(n));
    _purposeOverrides.removeWhere((n, _) => !_hasRoom(n));
  }

  /// Switches house rules: rebuilds the generator. A generated map
  /// re-clamps rooms to the current size's band and regenerates the same
  /// seed; a custom map keeps its floors and params and rebuilds only its
  /// loot. Selection survives if its target still exists. Records no
  /// history.
  void setRules(HouseRules r) {
    _switchRules(r);
    notifyListeners();
  }

  void _switchRules(HouseRules r) {
    rules = r;
    generator = DungeonGenerator(rules: r);
    if (dungeon.custom) {
      dungeon = generator.build(params, floors: dungeon.floors);
    } else {
      dungeon = generator.generate(params.withSize(params.size, r));
      final step = _step;
      if (step.customFloors == null && step.params != dungeon.params) {
        // The step now stands for the re-clamped map, so undo and redo
        // compare against what is on screen.
        _history[_cursor] = _Step(dungeon.params, step.notes, step.purposes,
            blankOrigin: step.blankOrigin,
            trail: step.trail,
            newMap: step.newMap);
      }
    }
    _fixSelection();
    _dropNotesForMissingRooms();
    _clampFloor();
  }

  bool _changesNothing(EditOp op, EditApplied result) =>
      result.params == dungeon.params &&
      result.renumbered.isEmpty &&
      result.removedRooms.isEmpty &&
      result.addedRoom == null &&
      // A kind change also drops the room's purpose override.
      !(op is SetRoomKind && _purposeOverrides.containsKey(op.number)) &&
      // A generated map is compared as applyEdit saw it (materialised:
      // rooms in number order).
      _sameFloors(materialise(dungeon), result.floors);

  static bool _sameFloors(List<DungeonLayout> a, List<DungeonLayout> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].sameAs(b[i])) return false;
    }
    return true;
  }

  /// Loads a shared dungeon (a pasted share code or seed): switches to
  /// [rules] first when given (as [setRules], which records no history),
  /// then builds [next] (over [floors], a pasted map, when given) exactly
  /// as the generator would from scratch and records it as one history
  /// step, so a single [undo] returns to the previous dungeon. A pasted
  /// map, or a generated one replacing a custom map, is a new map: the
  /// selection, notes and purposes clear (and the edits, counted in
  /// [clearedCount]). Between generated maps, map changes clear them as
  /// in [apply]. Nothing is recorded when the dungeon is already the same.
  /// Notifies once.
  void loadShared(DungeonParams next,
      {HouseRules? rules,
      List<DungeonLayout>? floors,
      bool blankOrigin = false}) {
    _stashNotes();
    if (rules != null) _switchRules(rules);
    if (floors == null && !dungeon.custom) {
      if (next != params) _applyGenerated(next, generator.generate(next));
    } else {
      final same = floors != null &&
          dungeon.custom &&
          next == params &&
          blankOrigin == this.blankOrigin &&
          _sameFloors(dungeon.floors, floors);
      if (!same) {
        _newMap(generator.build(next, floors: floors),
            floors: floors, blankOrigin: blankOrigin);
      }
    }
    _started = true;
    notifyListeners();
  }

  /// Replaces the whole dungeon, as when a saved entry is opened or a new
  /// one is started: builds [params] (over [floors], a saved custom map,
  /// when given) with [rules] (default: the current rules) exactly as
  /// given, with no clamping, so a saved entry rebuilds as it was. Callers
  /// that pair old settings with other rules pass
  /// `params.withSize(params.size, rules)` to keep the rooms in the band.
  ///
  /// History starts over with this dungeon as its only step. The selection
  /// clears, the inspector shows Loot, the top floor shows and the zoom
  /// goes back to 100%. The notes and purposes become [notes] and
  /// [purposes], keeping only rooms the dungeon has. [palette] (default:
  /// the current one) is the map style, [title] the user's name for the
  /// dungeon (null for the generated one), [started] whether the phone
  /// flow opens on the map and [blankOrigin] whether the map started blank.
  /// The view, tool and coordinate gutter are kept. [clearedCount] does
  /// not move. Bumps [resetCount] and notifies once.
  void reset({
    required DungeonParams params,
    HouseRules? rules,
    Map<int, String> notes = const {},
    Map<int, String> purposes = const {},
    MapPalette? palette,
    String? title,
    bool started = true,
    List<DungeonLayout>? floors,
    bool blankOrigin = false,
  }) {
    if (rules != null) {
      this.rules = rules;
      generator = DungeonGenerator(rules: rules);
    }
    dungeon = generator.build(params, floors: floors);
    _notes
      ..clear()
      ..addAll(notes);
    _purposeOverrides
      ..clear()
      ..addAll(purposes);
    _dropNotesForMissingRooms();
    _history
      ..clear()
      ..add(_Step(params, _notes, _purposeOverrides,
          customFloors: floors, blankOrigin: blankOrigin));
    _cursor = 0;
    _selection = null;
    _floorIndex = 0;
    _inspectorTab = InspectorTab.loot;
    _zoomIndex = 1;
    if (palette != null) _palette = palette;
    _title = title;
    _started = started;
    _resetCount++;
    _newMapCount++;
    notifyListeners();
  }

  /// Starts over from a blank map: [params]'s floors, each an empty
  /// `gridWidth × gridHeight` canvas ([blankFloors]), as [reset] does with
  /// [rules] and [palette]. The dungeon counts as started and
  /// [blankOrigin], so Floors+ adds blank floors.
  void startBlank(DungeonParams params,
          {HouseRules? rules, MapPalette? palette}) =>
      reset(
        params: params,
        rules: rules,
        palette: palette,
        floors: blankFloors(params),
        blankOrigin: true,
        started: true,
      );

  /// Shows floor [index] (clamped to the dungeon's floors).
  void setFloor(int index) {
    final i = index.clamp(0, dungeon.floors.length - 1);
    if (i == _floorIndex) return;
    _floorIndex = i;
    notifyListeners();
  }

  /// Selects [s] (null clears) and shows its floor.
  void select(MapSelection? s) {
    var floor = switch (s) {
      RoomSelection(:final number) => dungeon.floorOf(number),
      OpeningSelection(:final floor) => floor,
      TrapSelection(:final floor) => floor,
      StairsSelection(:final floor) => floor,
      null => null,
    };
    if (floor == null || floor < 0 || floor >= dungeon.floors.length) {
      floor = _floorIndex;
    }
    if (s == _selection && floor == _floorIndex) return;
    _selection = s;
    _floorIndex = floor;
    notifyListeners();
  }

  /// Selects a room (null clears), showing its floor; optionally opens the
  /// Rooms tab.
  void selectRoom(int? n, {bool openRoomsTab = false}) {
    final tab = openRoomsTab && n != null ? InspectorTab.rooms : _inspectorTab;
    final next = n == null ? null : RoomSelection(n);
    final floor = n == null ? null : dungeon.floorOf(n);
    final shown = floor ?? _floorIndex;
    if (next == _selection && tab == _inspectorTab && shown == _floorIndex) {
      return;
    }
    _selection = next;
    _inspectorTab = tab;
    _floorIndex = shown;
    notifyListeners();
  }

  /// Switches the inspector tab.
  void setInspectorTab(InspectorTab tab) {
    if (tab == _inspectorTab) return;
    _inspectorTab = tab;
    notifyListeners();
  }

  /// Sets the map view. The players view goes back to the Select tool and
  /// lets go of a selected trap or secret door, which it does not show.
  void setView(MapView v) {
    if (v == _view) return;
    _view = v;
    if (v == MapView.players) {
      _setToolQuietly(DelveTool.select);
      if (_hiddenFromPlayers(_selection)) _selection = null;
    }
    notifyListeners();
  }

  bool _hiddenFromPlayers(MapSelection? s) => switch (s) {
        TrapSelection() => true,
        OpeningSelection(:final floor, :final edge) => floor >= 0 &&
            floor < dungeon.floors.length &&
            dungeon.floors[floor].openings[edge.key]?.type == DoorType.secret,
        _ => false,
      };

  /// Flips between DM and players view.
  void toggleView() =>
      setView(_view == MapView.dm ? MapView.players : MapView.dm);

  void _setZoom(int i) {
    if (i == _zoomIndex) return;
    _zoomIndex = i;
    notifyListeners();
  }

  /// Next zoom step, if any.
  void zoomIn() => _setZoom((_zoomIndex + 1).clamp(0, zoomSteps.length - 1));

  /// Previous zoom step, if any.
  void zoomOut() => _setZoom((_zoomIndex - 1).clamp(0, zoomSteps.length - 1));

  /// Back to 100%.
  void resetZoom() => _setZoom(1);

  /// Whether the user has generated, changed or rerolled anything yet. The
  /// phone flow opens on the New dungeon form until this is true, and only
  /// then offers Close there.
  bool get started => _started;

  /// Whether the phone map shows its A–Y / 1–25 gutter (off by default, as
  /// in Phone-Map; the More menu turns it on).
  bool get phoneCoordinates => _phoneCoordinates;

  /// Shows or hides the phone map's coordinate gutter.
  void setPhoneCoordinates(bool on) {
    if (on == _phoneCoordinates) return;
    _phoneCoordinates = on;
    notifyListeners();
  }

  /// Sets the map palette.
  void setPalette(MapPalette p) {
    if (p == _palette) return;
    _palette = p;
    notifyListeners();
  }

  // Changes the tool without notifying; a change clears a selection that
  // is not a room.
  void _setToolQuietly(DelveTool t) {
    if (t == _tool) return;
    _tool = t;
    if (_selection != null && _selection is! RoomSelection) _selection = null;
  }

  /// Sets the tool. Any tool but Select also switches to the DM view, where
  /// editing happens.
  void setTool(DelveTool t) {
    if (t == _tool) return;
    _setToolQuietly(t);
    if (t != DelveTool.select) _view = MapView.dm;
    notifyListeners();
  }

  /// Sets a room's note (empty text removes it).
  void setNote(int n, String text) {
    if ((_notes[n] ?? '') == text) return;
    if (text.isEmpty) {
      _notes.remove(n);
    } else {
      _notes[n] = text;
    }
    notifyListeners();
  }

  /// Overrides a room's purpose label; null clears.
  void setPurpose(int n, String? label) {
    if (_purposeOverrides[n] == label) return;
    if (label == null) {
      _purposeOverrides.remove(n);
    } else {
      _purposeOverrides[n] = label;
    }
    notifyListeners();
  }
}

/// Provides a [DungeonSession] to the tree.
class DungeonScope extends InheritedNotifier<DungeonSession> {
  /// Wraps [child] with [session] as the notifier.
  const DungeonScope(
      {super.key, required DungeonSession session, required super.child})
      : super(notifier: session);

  /// The session, rebuilding the caller when it changes.
  static DungeonSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DungeonScope>()!.notifier!;

  /// The session without subscribing.
  static DungeonSession read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DungeonScope>()!.notifier!;
}

/// The size caption ("Large · 6–10 rooms · 5–7 items") as a screen reader
/// should say it: "Large, 6 to 10 rooms, 5 to 7 items" ("15 to 20 or more
/// rooms" for Gargantuan). A dash is read as "minus" and a dot as "dot".
String sizeCaptionSpoken(DungeonSize size, SizeBand band) {
  final more = band.stepperMaxRooms > band.maxRooms ? ' or more' : '';
  return '${size.label}, ${band.minRooms} to ${band.maxRooms}$more rooms, '
      '${band.minItems} to ${band.maxItems} items';
}
