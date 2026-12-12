import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/widgets.dart';

/// Which inspector tab is showing (Main.dc.html right panel).
enum InspectorTab { loot, rooms }

/// One undo step: the parameters, plus the notes and purposes that went
/// with them. [notes] and [purposes] are brought up to date (from the live
/// maps) whenever the session leaves this step, so a step left by a map
/// change keeps the notes it had.
class _Step {
  _Step(this.params, Map<int, String> notes, Map<int, String> purposes)
      : notes = Map.of(notes),
        purposes = Map.of(purposes);

  final DungeonParams params;
  Map<int, String> notes;
  Map<int, String> purposes;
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
    dungeon = generator.generate(params);
    _history.add(_Step(params, const {}, const {}));
  }

  /// Zoom factors, as the design's ZOOMS.
  static const zoomSteps = [0.75, 1.0, 1.25, 1.5];

  /// Most history snapshots kept.
  static const historyLimit = 50;

  /// The active house rules (see [setRules]).
  HouseRules rules;

  /// Generator built from [rules].
  late DungeonGenerator generator;

  /// The current dungeon.
  late Dungeon dungeon;

  /// Current parameters (same object as `dungeon.params`).
  DungeonParams get params => dungeon.params;

  MapView _view = MapView.dm;
  int? _selectedRoom;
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
  int _notesClearedCount = 0;

  // History of parameter snapshots with their notes and purposes; the
  // cursor marks the current one. setRules does not record history: undo
  // restores params under the rules active at that time, so it is a
  // settings change, not a dungeon edit.
  final List<_Step> _history = [];
  int _cursor = 0;

  /// The name the user gave this dungeon, or null for the generated one
  /// (set by [reset]; a saved entry's title).
  String? get title => _title;

  /// What to call the dungeon: [title], or the generated `dungeon.name`.
  String get displayName => _title ?? dungeon.name;

  /// How many times [reset] has run. Listeners that mirror session state
  /// elsewhere (the saved map style) compare it to tell a whole new
  /// dungeon from an edit.
  int get resetCount => _resetCount;

  /// How many times a new map (Generate, or a seed, rooms, size or grid
  /// change, a pasted dungeon) has thrown away notes or purposes that were
  /// not empty. The app shows "DM notes cleared · Undo" when it goes up;
  /// [undo] brings the notes back. Undo and redo never move it.
  int get notesClearedCount => _notesClearedCount;

  /// DM or players map view.
  MapView get view => _view;

  /// Selected room number, or null.
  int? get selectedRoom => _selectedRoom;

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

  static bool _mapChanged(DungeonParams a, DungeonParams b) =>
      a.seed != b.seed ||
      a.rooms != b.rooms ||
      a.gridWidth != b.gridWidth ||
      a.gridHeight != b.gridHeight ||
      a.size != b.size;
  // Danger is left out on purpose: it re-rolls room kinds and traps but
  // leaves every room where it is, and the design (Main.dc.html, the danger
  // pick sets only `danger`) keeps the selection and notes.

  void _clearMapState() {
    _selectedRoom = null;
    if (_notes.isNotEmpty || _purposeOverrides.isNotEmpty) {
      _notesClearedCount++;
    }
    _notes.clear();
    _purposeOverrides.clear();
  }

  // Writes the live notes and purposes into the current step. Runs before
  // anything that leaves the step (a new step, undo, redo), so the step
  // keeps the notes it had when it was left.
  void _stashNotes() {
    final step = _history[_cursor];
    step.notes = Map.of(_notes);
    step.purposes = Map.of(_purposeOverrides);
  }

  // Records [p] as a new step after the current one, with the notes and
  // purposes as they are now (after any clearing). Callers stash the old
  // step's notes first, before they change anything.
  void _record(DungeonParams p) {
    if (_cursor < _history.length - 1) {
      _history.removeRange(_cursor + 1, _history.length);
    }
    _history.add(_Step(p, _notes, _purposeOverrides));
    if (_history.length > historyLimit) {
      _history.removeRange(0, _history.length - historyLimit);
    }
    _cursor = _history.length - 1;
  }

  /// Applies changed parameters. Map changes (seed, rooms, grid, danger,
  /// size) clear selection, notes and purposes; CR and modifiers keep them.
  void apply(DungeonParams next) {
    if (next == params) return;
    _stashNotes();
    final mapChanged = _mapChanged(params, next);
    dungeon = generator.withParams(dungeon, next);
    if (mapChanged) _clearMapState();
    _started = true;
    _record(next);
    notifyListeners();
  }

  /// Rolls a new seed (loot nonce 0), using [from]'s settings if given,
  /// else the current ones. Clears selection, notes and purposes.
  void generate([DungeonParams? from]) {
    final next = (from ?? params)
        .copyWith(seed: DungeonGenerator.randomSeed(), lootNonce: 0);
    _stashNotes();
    dungeon = generator.generate(next);
    _clearMapState();
    _started = true;
    _record(next);
    notifyListeners();
  }

  /// New loot on the same map; keeps selection and notes.
  void rerollLoot() {
    _stashNotes();
    dungeon = generator.rerollLoot(dungeon);
    _started = true;
    _record(dungeon.params);
    notifyListeners();
  }

  // Moves to the step at [cursor]. Across a map change the selection
  // clears and the notes and purposes become the ones that step had;
  // otherwise (loot, CR, danger, modifiers) they stay as they are, so a
  // note typed after a reroll survives undoing the reroll.
  void _moveTo(int cursor) {
    _stashNotes();
    _cursor = cursor;
    final step = _history[cursor];
    final mapChanged = _mapChanged(params, step.params);
    dungeon = generator.generate(step.params);
    if (mapChanged) {
      _selectedRoom = null;
      _notes
        ..clear()
        ..addAll(step.notes);
      _purposeOverrides
        ..clear()
        ..addAll(step.purposes);
      _dropNotesForMissingRooms();
    }
    notifyListeners();
  }

  /// Steps back in history; does not add history. Undoing a map change
  /// brings back the notes and purposes the earlier map had.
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

  /// Switches house rules: rebuilds the generator, re-clamps rooms to the
  /// current size's band and regenerates the same seed. Selection survives
  /// if the room still exists. Records no history.
  void setRules(HouseRules r) {
    _switchRules(r);
    notifyListeners();
  }

  void _switchRules(HouseRules r) {
    rules = r;
    generator = DungeonGenerator(rules: r);
    final next = params.withSize(params.size, r);
    dungeon = generator.generate(next);
    if (_selectedRoom != null && !_hasRoom(_selectedRoom!)) {
      _selectedRoom = null;
    }
    _dropNotesForMissingRooms();
  }

  /// Loads a shared dungeon (a pasted share code or seed): switches to
  /// [rules] first when given (as [setRules], which records no history),
  /// then builds [next] exactly as the generator would from scratch and
  /// records it as one history step, so a single [undo] returns to the
  /// previous parameters. Map changes clear selection, notes and purposes
  /// as in [apply]. Notifies once.
  void loadShared(DungeonParams next, {HouseRules? rules}) {
    _stashNotes();
    if (rules != null) _switchRules(rules);
    if (next != params) {
      final mapChanged = _mapChanged(params, next);
      dungeon = generator.generate(next);
      if (mapChanged) _clearMapState();
      _record(next);
    }
    _started = true;
    notifyListeners();
  }

  /// Replaces the whole dungeon, as when a saved entry is opened or a new
  /// one is started: builds [params] with [rules] (default: the current
  /// rules) exactly as given, with no clamping, so a saved entry rebuilds
  /// as it was. Callers that pair old settings with other rules pass
  /// `params.withSize(params.size, rules)` to keep the rooms in the band.
  ///
  /// History starts over with this dungeon as its only step. The selection
  /// clears, the inspector shows Loot and the zoom goes back to 100%. The
  /// notes and purposes become [notes] and [purposes], keeping only rooms
  /// the dungeon has. [palette] (default: the current one) is the map
  /// style, [title] the user's name for the dungeon (null for the
  /// generated one) and [started] whether the phone flow opens on the map.
  /// The view, tool and coordinate gutter are kept. [notesClearedCount] does
  /// not move. Bumps [resetCount] and notifies once.
  void reset({
    required DungeonParams params,
    HouseRules? rules,
    Map<int, String> notes = const {},
    Map<int, String> purposes = const {},
    MapPalette? palette,
    String? title,
    bool started = true,
  }) {
    if (rules != null) {
      this.rules = rules;
      generator = DungeonGenerator(rules: rules);
    }
    dungeon = generator.generate(params);
    _notes
      ..clear()
      ..addAll(notes);
    _purposeOverrides
      ..clear()
      ..addAll(purposes);
    _dropNotesForMissingRooms();
    _history
      ..clear()
      ..add(_Step(params, _notes, _purposeOverrides));
    _cursor = 0;
    _selectedRoom = null;
    _inspectorTab = InspectorTab.loot;
    _zoomIndex = 1;
    if (palette != null) _palette = palette;
    _title = title;
    _started = started;
    _resetCount++;
    notifyListeners();
  }

  /// Selects a room (null clears); optionally opens the Rooms tab.
  void selectRoom(int? n, {bool openRoomsTab = false}) {
    final tab = openRoomsTab && n != null ? InspectorTab.rooms : _inspectorTab;
    if (n == _selectedRoom && tab == _inspectorTab) return;
    _selectedRoom = n;
    _inspectorTab = tab;
    notifyListeners();
  }

  /// Switches the inspector tab.
  void setInspectorTab(InspectorTab tab) {
    if (tab == _inspectorTab) return;
    _inspectorTab = tab;
    notifyListeners();
  }

  /// Sets the map view.
  void setView(MapView v) {
    if (v == _view) return;
    _view = v;
    notifyListeners();
  }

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

  /// Sets the tool; ignores tools that are not enabled yet.
  void setTool(DelveTool t) {
    if (!t.enabled || t == _tool) return;
    _tool = t;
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
