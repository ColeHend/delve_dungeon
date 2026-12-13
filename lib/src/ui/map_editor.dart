import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../core/layout_edit.dart';
import '../core/loot_calculator.dart';
import '../core/map_selection.dart';
import '../core/models.dart';
import 'controls/tool.dart';
import 'delve_theme.dart';
import 'dungeon_map.dart';
import 'map_glyphs.dart';
import 'map_hit_test.dart';

/// The dungeon map with hand editing on top (Main-Draw.dc.html,
/// Main-Edit-Details.dc.html, Phone-Edit.dc.html).
///
/// Draws a [DungeonMap] and, over it, an [EditOverlayPainter] for the live
/// preview: the hover square or wall, the Draw room ghost with its size
/// tag, the corridor path, Erase's red outline, the selected room's resize
/// handles and the outline of a selected door, trap or stairs. The overlay
/// sits in its own [RepaintBoundary] and repaints from a [ValueNotifier],
/// so hovering and dragging never rebuild the map.
///
/// Each gesture commits at most one [EditOp] through [onEdit], when it
/// ends; a cancelled pointer commits nothing. Edits the editor can tell
/// will be refused (a ghost over another room, a door off a wall, a trap
/// on rock) go to [onRefused] instead. The host applies the op (and may
/// still refuse it) and passes the new [layout] back.
///
/// Mouse and pen ([touch] false): Select clicks to select, drags the
/// selected room to move it and drags a handle to resize it; drawing tools
/// drag or click. The editor sets the mouse cursor.
///
/// Touch ([touch] true): with Select, keep the host's [PhoneMapViewport]
/// pan and zoom on; a tap selects, a long press on the selected room then
/// a drag moves it, and a handle drags at once. With a drawing tool, build
/// the viewport with `panEnabled: false, scaleEnabled: false` around a
/// [TransformationController] and pass it as [viewerController]: one
/// finger draws, and a second finger cancels the stroke (nothing is
/// committed) and pans and zooms that controller until every finger lifts.
///
/// The map's semantics are kept: its label, one node per room, and
/// activating a room (keyboard or screen reader) always selects it,
/// whatever the [tool]. The overlay adds no semantics.
class DungeonMapEditor extends StatefulWidget {
  /// Creates the editor for floor [floorIndex] of [floorCount] showing
  /// [layout].
  const DungeonMapEditor({
    super.key,
    required this.layout,
    required this.tool,
    this.selection,
    this.floorIndex = 0,
    this.floorCount = 1,
    this.view = MapView.dm,
    this.cellSize = 24,
    this.showCoordinates = false,
    this.palette = MapPalette.classicBlue,
    this.touch = false,
    this.stairsDirection = StairsDirection.up,
    this.bossRoomNumber,
    this.showBossMarker = false,
    this.loot = const [],
    this.roomLabel,
    this.elevated = false,
    this.semanticLabel,
    this.viewerController,
    this.viewerMaxScale = 3,
    this.mapKey,
    required this.onEdit,
    required this.onSelect,
    this.onRefused,
  });

  final DungeonLayout layout;

  /// The active tool.
  final DelveTool tool;

  /// What is selected. A [RoomSelection] highlights the room and, with
  /// Select, shows its resize handles; a door, trap or stairs selection on
  /// this floor gets a brass outline.
  final MapSelection? selection;

  /// Which floor [layout] is (0 is the top).
  final int floorIndex;

  /// How many floors the dungeon has.
  final int floorCount;
  final MapView view;

  /// Pixels per 5 ft square.
  final double cellSize;
  final bool showCoordinates;
  final MapPalette palette;

  /// Phone gestures (see the class comment).
  final bool touch;

  /// Which stairs Place stairs puts down.
  final StairsDirection stairsDirection;

  /// See [DungeonMap.bossRoomNumber].
  final int? bossRoomNumber;

  /// See [DungeonMap.showBossMarker].
  final bool showBossMarker;

  /// See [DungeonMap.loot].
  final List<LootItem> loot;

  /// See [DungeonMap.roomLabel].
  final String Function(Room room)? roomLabel;

  /// See [DungeonMap.elevated].
  final bool elevated;

  /// See [DungeonMap.semanticLabel].
  final String? semanticLabel;

  /// The phone viewport's controller. Hit tolerances (in screen pixels) are
  /// divided by its scale, and with [touch] and a drawing tool two fingers
  /// pan and zoom it.
  final TransformationController? viewerController;

  /// Largest zoom two-finger zooming reaches (the viewport's `maxScale`).
  final double viewerMaxScale;

  /// Key given to the [DungeonMap] the editor draws, so a host's tests can
  /// find it.
  final Key? mapKey;

  /// Called with the one edit a finished gesture makes.
  final ValueChanged<EditOp> onEdit;

  /// Called when a Select tap picks something (null for empty space), and
  /// when a room is activated from the keyboard or a screen reader.
  final ValueChanged<MapSelection?> onSelect;

  /// Called with a short reason when a gesture's edit would be refused.
  final ValueChanged<String>? onRefused;

  @override
  State<DungeonMapEditor> createState() => _DungeonMapEditorState();
}

/// What a finished press does.
enum _Gesture { tap, drawRoom, corridor, erase, move, resize }

class _DungeonMapEditorState extends State<DungeonMapEditor> {
  final _overlay = ValueNotifier<EditOverlayState>(EditOverlayState.empty);
  final _cursor = ValueNotifier<MouseCursor>(SystemMouseCursors.basic);

  // The press being tracked (mouse, or one finger with a drawing tool).
  int? _pointer;
  _Gesture? _gesture;
  Offset _downPos = Offset.zero;
  Offset _lastPos = Offset.zero;
  bool _dragging = false;
  // Whether the drag has left where it started: another square, or (for a
  // move or resize) at least half a square. A drag that never did is a tap.
  bool _leftStart = false;
  // Touch Select on a handle: the drag follows the finger at once.
  bool _immediate = false;
  int? _roomNumber;
  ResizeHandle? _handle;
  final List<GridPoint> _path = [];

  // Where the mouse last hovered (local), so the cursor and hover outline
  // follow a tool, selection or layout change without a mouse move.
  Offset? _lastHover;

  // Touch: fingers down, and whether a second finger has landed since the
  // first one went down (no drawing until every finger lifts).
  int _fingers = 0;
  bool _multi = false;

  // Two-finger pan and zoom.
  Matrix4? _zoomStart;
  Offset _zoomFocal = Offset.zero;
  Offset _zoomPivot = Offset.zero;
  Size _zoomViewport = Size.zero;

  DungeonLayout get _layout => widget.layout;
  double get _cell => widget.cellSize;
  bool get _drawingTool => widget.tool != DelveTool.select;

  Offset get _gutter => widget.showCoordinates
      ? const Offset(DungeonMap.gutterLeft, DungeonMap.gutterTop)
      : Offset.zero;

  /// The viewer's zoom, so screen-pixel tolerances shrink as it grows.
  double get _scale {
    final s = widget.viewerController?.value.getMaxScaleOnAxis() ?? 1;
    return s > 0 ? s : 1;
  }

  double get _handleSlop => defaultHandleSlop / _scale;

  Offset _toMap(Offset local) => local - _gutter;

  int? get _selectedRoom => switch (widget.selection) {
        RoomSelection(:final number) => number,
        _ => null,
      };

  @override
  void didUpdateWidget(DungeonMapEditor old) {
    super.didUpdateWidget(old);
    if (old.tool != widget.tool || old.touch != widget.touch) {
      _reset();
      _cursor.value = SystemMouseCursors.basic;
      _rehover();
    } else if (_pointer == null &&
        (old.layout != widget.layout ||
            old.selection != widget.selection ||
            old.view != widget.view)) {
      _overlay.value = EditOverlayState.empty;
      _rehover();
    }
  }

  /// Recomputes the cursor and hover outline where the mouse rests.
  void _rehover() {
    if (_lastHover case final h?) _hover(h);
  }

  @override
  void dispose() {
    _overlay.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _reset() {
    _pointer = null;
    _gesture = null;
    _dragging = false;
    _leftStart = false;
    _immediate = false;
    _roomNumber = null;
    _handle = null;
    _path.clear();
    _overlay.value = EditOverlayState.empty;
  }

  void _refuse(String reason) => widget.onRefused?.call(reason);

  // ---------------------------------------------------------------- press

  /// Starts tracking a press at map position [p] for the current tool.
  void _begin(Offset p) {
    _downPos = p;
    _lastPos = p;
    _dragging = false;
    _leftStart = false;
    _path.clear();
    switch (widget.tool) {
      case DelveTool.select:
        final hit = hitAt(p, _cell, _layout,
            view: widget.view,
            selection: widget.selection,
            handleSlop: _handleSlop);
        // The Players view only selects: no moves or resizes.
        final edits = widget.view == MapView.dm;
        if (hit case HandleHit(:final roomNumber, :final handle) when edits) {
          _gesture = _Gesture.resize;
          _roomNumber = roomNumber;
          _handle = handle;
        } else if (hit case RoomHit(:final number)
            when edits && number == _selectedRoom) {
          _gesture = _Gesture.move;
          _roomNumber = number;
        } else {
          _gesture = _Gesture.tap;
        }
      case DelveTool.drawRoom:
        _gesture = _Gesture.drawRoom;
      case DelveTool.drawCorridor:
        _gesture = _Gesture.corridor;
      case DelveTool.erase:
        _gesture = _Gesture.erase;
      case DelveTool.placeDoor:
      case DelveTool.placeTrap:
      case DelveTool.placeStairs:
        _gesture = _Gesture.tap;
    }
  }

  /// Follows the press to [p]; a drag starts past [slop] pixels.
  void _move(Offset p, double slop) {
    _lastPos = p;
    if (!_dragging) {
      if (_gesture == _Gesture.tap || (p - _downPos).distance <= slop) return;
      _dragging = true;
      if (_gesture == _Gesture.corridor || _gesture == _Gesture.erase) {
        _path.add(clampedCellAt(_downPos, _cell, _layout));
      }
    }
    _leftStart = _leftStart || _leftStartAt(p);
    _preview(p);
  }

  /// Whether [p] is somewhere else than the press started, as far as the
  /// gesture is concerned: another square, or a move or resize of at least
  /// one square.
  bool _leftStartAt(Offset p) => switch (_gesture) {
        _Gesture.move ||
        _Gesture.resize =>
          _cellDelta(p) != const GridPoint(0, 0),
        _ => clampedCellAt(p, _cell, _layout) !=
            clampedCellAt(_downPos, _cell, _layout),
      };

  /// Ends the press at [p]: a drag commits its edit; a press that never
  /// moved, or wobbled without leaving where it started, is a tap.
  void _end(Offset p) {
    _lastPos = p;
    if (_dragging && (_leftStart || _leftStartAt(p))) {
      _commit(p);
    } else if (_gesture != null) {
      _tap(_downPos);
    }
    _reset();
  }

  // ------------------------------------------------------------- dragging

  /// How many whole squares the pointer has moved since the press, rounded
  /// on each axis: a moved room follows the pointer and a dragged edge
  /// snaps to the nearest grid line, wherever on the room or handle the
  /// press began.
  GridPoint _cellDelta(Offset p) {
    final d = (p - _downPos) / _cell;
    return GridPoint(d.dx.round(), d.dy.round());
  }

  /// The room [_roomNumber] moved or resized to follow [p], and why that
  /// would be refused (null when it is fine).
  (GridRect, String?)? _roomGhost(Offset p) {
    final n = _roomNumber;
    final room = n == null ? null : _layout.roomByNumberOrNull(n);
    if (room == null) return null;
    final d = _cellDelta(p);
    if (_gesture == _Gesture.move) {
      final rect =
          GridRect(room.x + d.x, room.y + d.y, room.width, room.height);
      return (
        rect,
        roomRectRefusal(_layout, rect, ignoreNumber: n, checkSize: false),
      );
    }
    final rect = _handle!.resize(room.rect, d.x, d.y);
    return (rect, roomRectRefusal(_layout, rect, ignoreNumber: n));
  }

  GridRect _drawnRect(Offset p) => rectBetween(
      clampedCellAt(_downPos, _cell, _layout),
      clampedCellAt(p, _cell, _layout));

  void _extendPath(Offset p) {
    final c = clampedCellAt(p, _cell, _layout);
    if (_path.isEmpty) {
      _path.add(c);
    } else if (_path.last != c) {
      _path.addAll(stepsBetween(_path.last, c));
    }
  }

  /// Squares of [_path] Erase would change: corridor squares and traps
  /// (only traps it draws: not in the Players view).
  List<GridPoint> _erasable() {
    final seen = <GridPoint>{};
    final traps = widget.view == MapView.dm;
    return [
      for (final c in _path)
        if (seen.add(c) &&
            (_layout.cellAt(c.x, c.y) == DungeonLayout.corridorCell ||
                (traps && _layout.traps.contains(c))))
          c,
    ];
  }

  void _preview(Offset p) {
    switch (_gesture) {
      case _Gesture.drawRoom:
        final rect = _drawnRect(p);
        final refusal = roomRectRefusal(_layout, rect);
        _overlay.value = EditOverlayState(
          ghost: rect,
          ghostValid: refusal == null,
          ghostTag: refusal == null
              ? '${rect.width} × ${rect.height}'
              : ghostTagFor(refusal),
        );
        _setCursor(refusal == null
            ? SystemMouseCursors.precise
            : SystemMouseCursors.forbidden);
      case _Gesture.corridor:
        _extendPath(p);
        _overlay.value = EditOverlayState(path: List.of(_path));
      case _Gesture.erase:
        _extendPath(p);
        _overlay.value = EditOverlayState(eraseCells: _erasable());
      case _Gesture.move:
      case _Gesture.resize:
        final g = _roomGhost(p);
        if (g == null) return;
        final (rect, refusal) = g;
        _overlay.value = EditOverlayState(
          ghost: rect,
          ghostValid: refusal == null,
          ghostTag: refusal != null
              ? ghostTagFor(refusal)
              : _gesture == _Gesture.resize
                  ? '${rect.width} × ${rect.height}'
                  : null,
        );
        _setCursor(refusal != null
            ? SystemMouseCursors.forbidden
            : _gesture == _Gesture.move
                ? SystemMouseCursors.move
                : resizeCursorFor(_handle!));
      case _Gesture.tap:
      case null:
        break;
    }
  }

  void _commit(Offset p) {
    switch (_gesture) {
      case _Gesture.drawRoom:
        final rect = _drawnRect(p);
        final refusal = roomRectRefusal(_layout, rect);
        if (refusal == null) {
          widget.onEdit(AddRoom(rect));
        } else {
          _refuse(refusal);
        }
      case _Gesture.corridor:
        _extendPath(p);
        widget.onEdit(PaintCorridor(List.of(_path)));
      case _Gesture.erase:
        _extendPath(p);
        final cells = _erasable();
        if (cells.isEmpty) {
          _refuse(nothingToEraseRefusal);
        } else {
          widget.onEdit(EraseCells(cells));
        }
      case _Gesture.move:
      case _Gesture.resize:
        final g = _roomGhost(p);
        if (g == null) return;
        final (rect, refusal) = g;
        final room = _layout.roomByNumberOrNull(_roomNumber!)!;
        if (rect == room.rect) return;
        if (refusal != null) {
          _refuse(refusal);
        } else if (_gesture == _Gesture.move) {
          widget
              .onEdit(MoveRoom(room.number, rect.x - room.x, rect.y - room.y));
        } else {
          widget.onEdit(ResizeRoom(room.number, rect));
        }
      case _Gesture.tap:
      case null:
        break;
    }
  }

  // ----------------------------------------------------------------- taps

  void _tap(Offset p) {
    switch (widget.tool) {
      case DelveTool.select:
        widget.onSelect(selectionFor(
            hitAt(p, _cell, _layout,
                view: widget.view,
                selection: widget.selection,
                handleSlop: _handleSlop),
            widget.floorIndex));
      case DelveTool.drawRoom:
        break;
      case DelveTool.drawCorridor:
        final c = cellAt(p, _cell, _layout);
        if (c != null) widget.onEdit(PaintCorridor([c]));
      case DelveTool.placeDoor:
        final e = edgeAt(p, _cell, _layout);
        if (e == null) {
          if (nearestEdgeAt(p, _cell, _layout) != null) {
            _refuse(doorEdgeRefusal);
          }
          return;
        }
        widget.onEdit(SetOpening(e, nextDoorType(_shownDoor(e))));
      case DelveTool.placeTrap:
        final c = cellAt(p, _cell, _layout);
        if (c == null) return;
        if (_layout.isFloor(c.x, c.y)) {
          widget.onEdit(ToggleTrap(c));
        } else {
          _refuse(trapCellRefusal);
        }
      case DelveTool.placeStairs:
        final c = cellAt(p, _cell, _layout);
        if (c == null) return;
        if (_layout.isFloor(c.x, c.y)) {
          widget.onEdit(SetStairs(c, widget.stairsDirection));
        } else {
          _refuse(stairsCellRefusal);
        }
      case DelveTool.erase:
        final op = eraseOpAt(p, _cell, _layout, view: widget.view);
        if (op == null) {
          if (cellAt(p, _cell, _layout) != null) _refuse(nothingToEraseRefusal);
        } else {
          widget.onEdit(op);
        }
    }
  }

  /// The opening on [e] as the map draws it: the Players view does not
  /// draw secret doors, so there the wall looks bare.
  DoorType? _shownDoor(GridEdge e) {
    final t = _layout.openings[e.key]?.type;
    return widget.view == MapView.players && t == DoorType.secret ? null : t;
  }

  // ---------------------------------------------------------------- hover

  void _setCursor(MouseCursor c) {
    if (!widget.touch) _cursor.value = c;
  }

  void _hover(Offset local) {
    if (widget.touch) return;
    _lastHover = local;
    if (_pointer != null) return;
    final p = _toMap(local);
    switch (widget.tool) {
      case DelveTool.select:
        final hit = hitAt(p, _cell, _layout,
            view: widget.view,
            selection: widget.selection,
            handleSlop: _handleSlop);
        _setCursor(switch (hit) {
          HandleHit(:final handle) => resizeCursorFor(handle),
          RoomHit(:final number) when number == _selectedRoom =>
            SystemMouseCursors.move,
          null => SystemMouseCursors.basic,
          _ => SystemMouseCursors.click,
        });
        _overlay.value = EditOverlayState.empty;
      case DelveTool.drawRoom:
      case DelveTool.drawCorridor:
        _setCursor(SystemMouseCursors.precise);
        _overlay.value = EditOverlayState(hoverCell: cellAt(p, _cell, _layout));
      case DelveTool.placeTrap:
      case DelveTool.placeStairs:
        _setCursor(SystemMouseCursors.precise);
        final c = cellAt(p, _cell, _layout);
        _overlay.value = EditOverlayState(
            hoverCell: c != null && _layout.isFloor(c.x, c.y) ? c : null);
      case DelveTool.placeDoor:
        _setCursor(SystemMouseCursors.precise);
        final e = edgeAt(p, _cell, _layout);
        _overlay.value = EditOverlayState(
            hoverEdge: e, tag: e == null ? null : doorHintFor(_shownDoor(e)));
      case DelveTool.erase:
        _setCursor(SystemMouseCursors.precise);
        _overlay.value = eraseOutlineFor(
            eraseOpAt(p, _cell, _layout, view: widget.view), _layout);
    }
  }

  void _exit() {
    _lastHover = null;
    if (_pointer != null) return;
    _overlay.value = EditOverlayState.empty;
    _cursor.value = SystemMouseCursors.basic;
  }

  // ------------------------------------------------------ pointer routing

  /// How far (in map pixels) a press moves before it is a drag: screen
  /// pixels over the viewer's scale.
  double _slopFor(PointerDeviceKind kind) =>
      (kind == PointerDeviceKind.mouse ? 4 : 8) / _scale;

  void _onPointerDown(PointerDownEvent e) {
    if (widget.touch) {
      _fingers++;
      if (_fingers == 1) {
        _multi = false;
      } else {
        // A second finger: drop the stroke, uncommitted, and pan/zoom.
        _multi = true;
        if (_pointer != null) _reset();
        return;
      }
    }
    if (_pointer != null) return;
    if (widget.touch && !_drawingTool) {
      // Touch Select: a handle drags at once (the gated eager recognizer
      // claims the pointer); taps and long presses go to recognizers.
      if (!_onHandle(e.localPosition)) return;
      _immediate = true;
    } else if (e.kind == PointerDeviceKind.mouse &&
        e.buttons != kPrimaryButton) {
      return;
    }
    _pointer = e.pointer;
    _begin(_toMap(e.localPosition));
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _multi) return;
    _move(_toMap(e.localPosition), _immediate ? 0 : _slopFor(e.kind));
  }

  void _onPointerUp(PointerUpEvent e) {
    if (widget.touch) _fingers = math.max(0, _fingers - 1);
    if (e.pointer != _pointer) return;
    if (_multi) {
      _reset();
      return;
    }
    _end(_toMap(e.localPosition));
    if (e.kind == PointerDeviceKind.mouse) _hover(e.localPosition);
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (widget.touch) _fingers = math.max(0, _fingers - 1);
    if (e.pointer == _pointer) _reset();
  }

  // ------------------------------------------------- touch Select gestures

  bool _onSelectedRoomBody(Offset local) {
    final n = _selectedRoom;
    if (n == null ||
        widget.tool != DelveTool.select ||
        widget.view != MapView.dm) {
      return false;
    }
    final hit = hitAt(_toMap(local), _cell, _layout,
        view: widget.view,
        selection: widget.selection,
        handleSlop: _handleSlop);
    return hit == RoomHit(n);
  }

  bool _onHandle(Offset local) =>
      widget.tool == DelveTool.select &&
      widget.view == MapView.dm &&
      hitAt(_toMap(local), _cell, _layout,
          view: widget.view,
          selection: widget.selection,
          handleSlop: _handleSlop) is HandleHit;

  void _startTouchDrag(Offset local) {
    _begin(_toMap(local));
    if (_gesture != _Gesture.move && _gesture != _Gesture.resize) {
      _reset();
      return;
    }
    _dragging = true;
    _preview(_downPos);
  }

  void _updateTouchDrag(Offset local) {
    if (!_dragging) return;
    _lastPos = _toMap(local);
    _preview(_lastPos);
  }

  void _endTouchDrag() {
    if (_dragging) _commit(_lastPos);
    _reset();
  }

  // ------------------------------------------------- two-finger pan/zoom

  void _onScaleStart(ScaleStartDetails d) {
    _zoomStart = null;
    final c = widget.viewerController;
    if (c == null || d.pointerCount < 2) return;
    final viewer = context.findAncestorRenderObjectOfType<RenderTransform>();
    if (viewer == null || !viewer.hasSize) return;
    _zoomStart = c.value.clone();
    _zoomFocal = d.focalPoint;
    // In the viewport's own coordinates: the transform applies to the
    // viewer's child, not to the viewer itself.
    _zoomPivot = viewer.globalToLocal(d.focalPoint);
    _zoomViewport = viewer.size;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final start = _zoomStart;
    final c = widget.viewerController;
    if (start == null || c == null || d.pointerCount < 2) return;
    final s0 = start.getMaxScaleOnAxis();
    final target = (s0 * d.scale).clamp(1.0, widget.viewerMaxScale);
    final rel = target / s0;
    final move = d.focalPoint - _zoomFocal;
    // Scale about the starting focal point, then follow the fingers: the
    // spot that was under them stays under them.
    final v = _zoomPivot;
    final m = Matrix4.translationValues(move.dx + v.dx, move.dy + v.dy, 0)
      ..multiply(Matrix4.diagonal3Values(rel, rel, 1))
      ..multiply(Matrix4.translationValues(-v.dx, -v.dy, 0))
      ..multiply(start);
    // Keep the content covering the viewport (it is the viewport's size).
    final w = _zoomViewport.width;
    final h = _zoomViewport.height;
    m.storage[12] = m.storage[12].clamp(w - target * w, 0.0);
    m.storage[13] = m.storage[13].clamp(h - target * h, 0.0);
    c.value = m;
  }

  void _onScaleEnd(ScaleEndDetails d) => _zoomStart = null;

  Map<Type, GestureRecognizerFactory> _gestures() {
    if (!widget.touch) {
      // Claim every press at once so no scroll view or ancestor detector
      // takes a drag that is drawing.
      return {
        EagerGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
      };
    }
    if (_drawingTool) {
      // Claims every finger at once, so no scroll view or ancestor drag
      // takes a stroke; one finger draws (the Listener), two pan and zoom.
      return {
        _ClaimingScaleRecognizer:
            GestureRecognizerFactoryWithHandlers<_ClaimingScaleRecognizer>(
          _ClaimingScaleRecognizer.new,
          (r) => r
            ..onStart = _onScaleStart
            ..onUpdate = _onScaleUpdate
            ..onEnd = _onScaleEnd,
        ),
      };
    }
    return {
      TapGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
        TapGestureRecognizer.new,
        (r) => r.onTapUp = (d) {
          if (!_multi && _pointer == null) _tap(_toMap(d.localPosition));
        },
      ),
      // A press on a handle is claimed at once and tracked by the
      // Listener, so the resize follows the finger with no slop.
      _GatedEagerRecognizer:
          GestureRecognizerFactoryWithHandlers<_GatedEagerRecognizer>(
        () => _GatedEagerRecognizer(_onHandle),
        (r) => r.gate = _onHandle,
      ),
      _GatedLongPressRecognizer:
          GestureRecognizerFactoryWithHandlers<_GatedLongPressRecognizer>(
        () => _GatedLongPressRecognizer(_onSelectedRoomBody),
        (r) => r
          ..gate = _onSelectedRoomBody
          ..onLongPressStart = ((d) => _startTouchDrag(d.localPosition))
          ..onLongPressMoveUpdate = ((d) => _updateTouchDrag(d.localPosition))
          ..onLongPressEnd = ((_) => _endTouchDrag())
          ..onLongPressCancel = _reset,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final gutter = _gutter;
    final size = Size(
        gutter.dx + _layout.width * _cell, gutter.dy + _layout.height * _cell);
    final map = DungeonMap(
      key: w.mapKey,
      layout: w.layout,
      cellSize: w.cellSize,
      palette: w.palette,
      view: w.view,
      selectedRoom: _selectedRoom,
      loot: w.loot,
      showBossMarker: w.showBossMarker,
      bossRoomNumber: w.bossRoomNumber,
      showCoordinates: w.showCoordinates,
      elevated: w.elevated,
      roomLabel: w.roomLabel,
      semanticLabel: w.semanticLabel,
      floorIndex: w.floorIndex,
      floorCount: w.floorCount,
      tapSelects: false,
      onRoomTap: _selectRoom,
    );
    final overlay = IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: size,
            painter: EditOverlayPainter(
              state: _overlay,
              layout: w.layout,
              cellSize: w.cellSize,
              offset: gutter,
              selection: w.selection,
              floorIndex: w.floorIndex,
              showHandles: w.tool == DelveTool.select && w.view == MapView.dm,
            ),
          ),
        ),
      ),
    );
    final content = Stack(
      clipBehavior: Clip.none,
      children: [map, Positioned.fill(child: overlay)],
    );
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        gestures: _gestures(),
        child: ValueListenableBuilder<MouseCursor>(
          valueListenable: _cursor,
          builder: (context, cursor, child) => MouseRegion(
            cursor: cursor,
            onEnter: (e) => _hover(e.localPosition),
            onHover: (e) => _hover(e.localPosition),
            onExit: (_) => _exit(),
            child: child,
          ),
          child: content,
        ),
      ),
    );
  }

  void _selectRoom(Room room) => widget.onSelect(RoomSelection(room.number));
}

/// Wins the gesture arena at once, but only for a pointer that goes down
/// where [gate] accepts (a resize handle), so other drags still pan the
/// viewer.
class _GatedEagerRecognizer extends EagerGestureRecognizer {
  _GatedEagerRecognizer(this.gate);

  bool Function(Offset local) gate;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      gate(event.localPosition) && super.isPointerAllowed(event);
}

/// A scale recognizer that wins every pointer's arena as it goes down
/// rather than after the pan slop, so an ancestor scroll view cannot take
/// a drawing stroke.
class _ClaimingScaleRecognizer extends ScaleGestureRecognizer {
  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    if (event is PointerDownEvent) {
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }
}

/// A long press that only joins the gesture arena when [gate] accepts where
/// the pointer went down (the selected room's body).
class _GatedLongPressRecognizer extends LongPressGestureRecognizer {
  _GatedLongPressRecognizer(this.gate);

  bool Function(Offset local) gate;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      gate(event.localPosition) && super.isPointerAllowed(event);
}

/// Why Erase did nothing.
const String nothingToEraseRefusal = 'Nothing to erase here';

/// The opening type a Place door tap puts on an edge holding [current]:
/// a door on a bare wall, then arch → door → locked → secret → arch.
DoorType nextDoorType(DoorType? current) => switch (current) {
      null => DoorType.door,
      DoorType.arch => DoorType.door,
      DoorType.door => DoorType.locked,
      DoorType.locked => DoorType.secret,
      DoorType.secret => DoorType.arch,
    };

/// The short tag an invalid ghost shows for [refusal]: "Overlaps room",
/// "Too small" or "Off the map" (Main-Edit-Details.dc.html).
String ghostTagFor(String refusal) => switch (refusal) {
      roomOverlapRefusal => 'Overlaps room',
      roomTooSmallRefusal => 'Too small',
      offMapRefusal => 'Off the map',
      _ => refusal,
    };

/// The mouse cursor over [handle].
MouseCursor resizeCursorFor(ResizeHandle handle) => switch (handle) {
      ResizeHandle.topLeft ||
      ResizeHandle.bottomRight =>
        SystemMouseCursors.resizeUpLeftDownRight,
      ResizeHandle.topRight ||
      ResizeHandle.bottomLeft =>
        SystemMouseCursors.resizeUpRightDownLeft,
      ResizeHandle.top ||
      ResizeHandle.bottom =>
        SystemMouseCursors.resizeUpDown,
      ResizeHandle.left ||
      ResizeHandle.right =>
        SystemMouseCursors.resizeLeftRight,
    };

/// How an opening of [type] is named in the editor's hints.
String doorTypeName(DoorType type) => switch (type) {
      DoorType.arch => 'arch',
      DoorType.door => 'door',
      DoorType.locked => 'locked door',
      DoorType.secret => 'secret door',
    };

/// The hint by Place door's hover bar over a wall holding [current]
/// (Main-Edit-Details.dc.html "Click: add door").
String doorHintFor(DoorType? current) => current == null
    ? 'Click: add door'
    : 'Click: make ${doorTypeName(nextDoorType(current))}';

/// The red outline and tag showing what Erase's [op] removes on [l]
/// (Main-Edit-Details.dc.html "Erase room 6").
EditOverlayState eraseOutlineFor(EditOp? op, DungeonLayout l) => switch (op) {
      ToggleTrap(:final cell) => EditOverlayState(
          eraseRect: GridRect(cell.x, cell.y, 1, 1), tag: 'Erase trap'),
      RemoveStairs(:final direction) => switch (
            direction == StairsDirection.up ? l.stairs : l.stairsDown) {
          final GridPoint c => EditOverlayState(
              eraseRect: GridRect(c.x, c.y, 1, 1), tag: 'Erase stairs'),
          null => EditOverlayState.empty,
        },
      SetOpening(:final edge) => EditOverlayState(
          eraseEdge: edge,
          tag: switch (l.openings[edge.key]) {
            final o? => 'Erase ${doorTypeName(o.type)}',
            null => null,
          }),
      EraseCells(:final cells) =>
        EditOverlayState(eraseCells: cells, tag: 'Erase corridor'),
      DeleteRoom(:final number) => switch (l.roomByNumberOrNull(number)) {
          final Room r =>
            EditOverlayState(eraseRect: r.rect, tag: 'Erase room $number'),
          null => EditOverlayState.empty,
        },
      _ => EditOverlayState.empty,
    };

/// What the editor's overlay shows right now: hover, ghost, path and erase
/// outlines. Everything is in squares on the floor shown.
@immutable
class EditOverlayState {
  /// Creates an overlay state; the default shows nothing.
  const EditOverlayState({
    this.hoverCell,
    this.hoverEdge,
    this.ghost,
    this.ghostValid = true,
    this.ghostTag,
    this.path = const [],
    this.eraseRect,
    this.eraseEdge,
    this.eraseCells = const [],
    this.tag,
  });

  /// Shows nothing.
  static const empty = EditOverlayState();

  /// The square under the pointer (amber).
  final GridPoint? hoverCell;

  /// The wall under the pointer for Place door (amber bar).
  final GridEdge? hoverEdge;

  /// The room being drawn, moved or resized: dashed amber, or red when
  /// [ghostValid] is false.
  final GridRect? ghost;
  final bool ghostValid;

  /// The tag under the ghost: "4 × 3", "Overlaps room", "Too small".
  final String? ghostTag;

  /// The corridor being drawn.
  final List<GridPoint> path;

  /// What an Erase tap removes: a square or a room ([eraseRect]), an
  /// opening ([eraseEdge]), or the squares an Erase drag clears
  /// ([eraseCells]). Red outlines.
  final GridRect? eraseRect;
  final GridEdge? eraseEdge;
  final List<GridPoint> eraseCells;

  /// The hint by the hover bar ("Click: add door", amber) or the erase
  /// outline ("Erase room 3", red).
  final String? tag;

  @override
  bool operator ==(Object other) =>
      other is EditOverlayState &&
      other.hoverCell == hoverCell &&
      other.hoverEdge == hoverEdge &&
      other.ghost == ghost &&
      other.ghostValid == ghostValid &&
      other.ghostTag == ghostTag &&
      listEquals(other.path, path) &&
      other.eraseRect == eraseRect &&
      other.eraseEdge == eraseEdge &&
      listEquals(other.eraseCells, eraseCells) &&
      other.tag == tag;

  @override
  int get hashCode => Object.hash(
        hoverCell,
        hoverEdge,
        ghost,
        ghostValid,
        ghostTag,
        Object.hashAll(path),
        eraseRect,
        eraseEdge,
        Object.hashAll(eraseCells),
        tag,
      );
}

/// Paints the map editor's preview layer (Map.dc.html `ghost`,
/// `hover-edge`, `path`, `handles`): repaints whenever [state] changes,
/// without rebuilding anything.
class EditOverlayPainter extends CustomPainter {
  /// Creates the overlay painter. [offset] is where the map's top-left
  /// corner sits (the coordinate gutter).
  EditOverlayPainter({
    required this.state,
    required this.layout,
    required this.cellSize,
    this.offset = Offset.zero,
    this.selection,
    this.floorIndex = 0,
    this.showHandles = true,
  }) : super(repaint: state);

  final ValueListenable<EditOverlayState> state;
  final DungeonLayout layout;
  final double cellSize;
  final Offset offset;
  final MapSelection? selection;
  final int floorIndex;

  /// Draws the selected room's resize handles (the Select tool).
  final bool showHandles;

  /// Brass, from Map.dc.html (`#E2A84B`).
  static const _amber = DelveColors.primary;

  /// The handle fill, `#FFF8EA` (Map.dc.html `handles`).
  static const _handleFill = Color(0xFFFFF8EA);

  @override
  void paint(Canvas canvas, Size size) {
    final s = cellSize;
    final st = state.value;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);

    _paintSelectionOutline(canvas);

    final pathFill = Paint()..color = _amber.withValues(alpha: 0.5);
    final pathLine = Paint()
      ..color = _amber.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final c in st.path) {
      final r = Rect.fromLTWH(c.x * s, c.y * s, s, s);
      canvas.drawRect(r, pathFill);
      canvas.drawRect(r.deflate(0.5), pathLine);
    }

    if (st.hoverCell case final c?) {
      final r = Rect.fromLTWH(c.x * s, c.y * s, s, s);
      canvas.drawRect(r, Paint()..color = _amber.withValues(alpha: 0.3));
      canvas.drawRect(r.deflate(0.5), pathLine);
    }

    if (st.hoverEdge case final e?) {
      final bar = _edgeRect(e);
      canvas.drawRRect(
          RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(5)),
          Paint()..color = _amber.withValues(alpha: 0.35));
      canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)),
          Paint()..color = _amber);
      // Up and to the right of the bar (Main-Edit-Details.dc.html).
      if (st.tag case final t?) {
        _paintTag(canvas, t, _amber, Offset(bar.right + 6, bar.top - 26),
            below: bar.bottom + 6);
      }
    }

    // A 2 px red border over a 14% red fill with a 3 px 25% red glow
    // (Main-Edit-Details.dc.html, Erase hovering room 6).
    final erase = Paint()
      ..color = DelveColors.danger
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final eraseFill = Paint()
      ..color = DelveColors.danger.withValues(alpha: 0.14);
    final eraseGlow = Paint()
      ..color = DelveColors.danger.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    Rect? eraseBox;
    void eraseOutline(Rect box, double radius) {
      eraseBox = box;
      canvas.drawRRect(
          RRect.fromRectAndRadius(box, Radius.circular(radius)), eraseFill);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              box.inflate(2.5), Radius.circular(radius + 3)),
          eraseGlow);
      canvas.drawRRect(
          RRect.fromRectAndRadius(box.deflate(1), Radius.circular(radius)),
          erase);
    }

    if (st.eraseRect case final r?) eraseOutline(cellRect(r, s).inflate(2), 3);
    if (st.eraseEdge case final e?) eraseOutline(_edgeRect(e).inflate(3), 4);
    for (final c in st.eraseCells) {
      final r = Rect.fromLTWH(c.x * s, c.y * s, s, s);
      canvas.drawRect(r, eraseFill);
      canvas.drawRect(r.deflate(1), erase);
    }
    if ((eraseBox, st.tag) case (final box?, final t?)) {
      _paintTag(canvas, t, DelveColors.danger, Offset(box.left, box.bottom + 6),
          below: box.top - 26);
    }

    if (showHandles) _paintHandles(canvas);

    if (st.ghost case final g?) {
      _paintGhost(canvas, g, st.ghostValid, st.ghostTag);
    }
    canvas.restore();
  }

  /// A 4 px bar along [e] (Map.dc.html `hover-edge`).
  Rect _edgeRect(GridEdge e) {
    final s = cellSize;
    return e.vertical
        ? Rect.fromLTWH(e.x * s - 2, e.y * s, 4, s)
        : Rect.fromLTWH(e.x * s, e.y * s - 2, s, 4);
  }

  void _outline(Canvas canvas, Rect rect) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(5)),
      Paint()
        ..color = DelveColors.selectionGlow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(3)),
      Paint()
        ..color = _amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _paintSelectionOutline(Canvas canvas) {
    final s = cellSize;
    Rect square(GridPoint c) =>
        Rect.fromLTWH(c.x * s - 2, c.y * s - 2, s + 4, s + 4);
    switch (selection) {
      case OpeningSelection(:final floor, :final edge) when floor == floorIndex:
        _outline(canvas, _edgeRect(edge).inflate(3));
      case TrapSelection(:final floor, :final cell) when floor == floorIndex:
        _outline(canvas, square(cell));
      case StairsSelection(:final floor, :final dir) when floor == floorIndex:
        final c = dir == StairsDirection.up ? layout.stairs : layout.stairsDown;
        if (c != null) _outline(canvas, square(c));
      default:
        break;
    }
  }

  void _paintHandles(Canvas canvas) {
    final sel = selection;
    if (sel is! RoomSelection) return;
    final room = layout.roomByNumberOrNull(sel.number);
    if (room == null || !handlesOffered(room, cellSize)) return;
    final hs = handleSize(cellSize);
    final shadow = Paint()
      ..color = const Color(0x73000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    final fill = Paint()..color = _handleFill;
    final border = Paint()
      ..color = _amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final c in handleCentres(room, cellSize).values) {
      final r = Rect.fromCenter(center: c, width: hs, height: hs);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              r.shift(const Offset(0, 1)), const Radius.circular(2)),
          shadow);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(2)), fill);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r.deflate(1), const Radius.circular(1)),
          border);
    }
  }

  void _paintGhost(Canvas canvas, GridRect g, bool valid, String? tag) {
    final s = cellSize;
    final color = valid ? _amber : DelveColors.danger;
    final rect = cellRect(g, s);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()..color = color.withValues(alpha: 0.22));
    _dashedRect(canvas, rect.deflate(1), color);
    if (tag == null) return;
    // Under the ghost (Map.dc.html), or above it at the bottom of the map.
    _paintTag(canvas, tag, color, Offset(rect.left, rect.bottom + 4),
        below: rect.top - 24);
  }

  /// A 20 px pill reading [text] on [color] with its top-left at [at],
  /// kept across the map: at [below] instead when it would leave the top or
  /// the bottom, and pushed left off the right edge.
  void _paintTag(Canvas canvas, String text, Color color, Offset at,
      {required double below}) {
    final s = cellSize;
    final painter = TextPainter(
      text: TextSpan(
          text: text, style: MapGlyphs.markStyle(11, DelveColors.onPrimary)),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width + 12;
    var top = at.dy;
    if (top < 0 || top + 20 > layout.height * s) top = below;
    final left = math.min(at.dx, layout.width * s - width);
    final pill = Rect.fromLTWH(math.max(0, left), top, width, 20);
    canvas.drawRRect(
        RRect.fromRectAndRadius(pill, const Radius.circular(DelveRadii.badge)),
        Paint()..color = color);
    painter.paint(canvas,
        Offset(pill.left + 6, pill.top + (pill.height - painter.height) / 2));
    painter.dispose();
  }

  /// A 2 px dashed outline (CSS `border: 2px dashed`): 6 px dashes, 4 px
  /// gaps, starting at each corner.
  static void _dashedRect(Canvas canvas, Rect r, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void side(Offset a, Offset b) {
      final length = (b - a).distance;
      if (length == 0) return;
      final dir = (b - a) / length;
      for (var t = 0.0; t < length; t += 10) {
        canvas.drawLine(a + dir * t, a + dir * math.min(t + 6, length), paint);
      }
    }

    side(r.topLeft, r.topRight);
    side(r.topRight, r.bottomRight);
    side(r.bottomRight, r.bottomLeft);
    side(r.bottomLeft, r.topLeft);
  }

  @override
  bool shouldRepaint(covariant EditOverlayPainter old) =>
      old.state != state ||
      old.layout != layout ||
      old.cellSize != cellSize ||
      old.offset != offset ||
      old.selection != selection ||
      old.floorIndex != floorIndex ||
      old.showHandles != showHandles;
}
