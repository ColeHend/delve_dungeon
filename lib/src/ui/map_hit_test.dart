import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../core/layout_edit.dart';
import '../core/map_selection.dart';
import '../core/models.dart';
import 'dungeon_map.dart' show MapView;

// Hit-testing for the map editor. Every helper works in map coordinates:
// pixels from the map's top-left corner at the current cell size, so the
// editor subtracts the coordinate gutter first. Inside an InteractiveViewer
// local positions are already scene coordinates; divide screen-pixel
// tolerances by the viewer's scale so they shrink as you zoom in.

/// The eight resize handles around a selected room (Map.dc.html
/// `handles`), with the direction each moves its edges: [dx] -1 moves the
/// left edge, 1 the right edge, 0 neither; [dy] likewise for top/bottom.
enum ResizeHandle {
  topLeft(-1, -1),
  top(0, -1),
  topRight(1, -1),
  left(-1, 0),
  right(1, 0),
  bottomLeft(-1, 1),
  bottom(0, 1),
  bottomRight(1, 1);

  const ResizeHandle(this.dx, this.dy);

  final int dx;
  final int dy;

  /// The room's rect after dragging this handle by ([cx], [cy]) squares.
  /// An edge never crosses its opposite edge: the room keeps at least one
  /// square a side (the edit then refuses anything under [minRoomSide]).
  GridRect resize(GridRect r, int cx, int cy) {
    var left = r.x;
    var right = r.right;
    var top = r.y;
    var bottom = r.bottom;
    if (dx < 0) left = math.min(left + cx, right - 1);
    if (dx > 0) right = math.max(right + cx, left + 1);
    if (dy < 0) top = math.min(top + cy, bottom - 1);
    if (dy > 0) bottom = math.max(bottom + cy, top + 1);
    return GridRect(left, top, right - left, bottom - top);
  }
}

/// What a pointer is over, in [hitAt]'s priority order.
sealed class HitTarget {
  const HitTarget();
}

/// One of the selected room's resize handles.
final class HandleHit extends HitTarget {
  const HandleHit(this.roomNumber, this.handle);

  final int roomNumber;
  final ResizeHandle handle;

  @override
  bool operator ==(Object other) =>
      other is HandleHit &&
      other.roomNumber == roomNumber &&
      other.handle == handle;

  @override
  int get hashCode => Object.hash(HandleHit, roomNumber, handle);

  @override
  String toString() => 'HandleHit($roomNumber, ${handle.name})';
}

/// The floor's stairs going [dir].
final class StairsHit extends HitTarget {
  const StairsHit(this.dir);

  final StairsDirection dir;

  @override
  bool operator ==(Object other) => other is StairsHit && other.dir == dir;

  @override
  int get hashCode => Object.hash(StairsHit, dir);

  @override
  String toString() => 'StairsHit(${dir.name})';
}

/// The trap on [cell].
final class TrapHit extends HitTarget {
  const TrapHit(this.cell);

  final GridPoint cell;

  @override
  bool operator ==(Object other) => other is TrapHit && other.cell == cell;

  @override
  int get hashCode => Object.hash(TrapHit, cell);

  @override
  String toString() => 'TrapHit(${cell.x},${cell.y})';
}

/// The opening (door, arch, locked or secret door) on [edge].
final class OpeningHit extends HitTarget {
  const OpeningHit(this.edge);

  final GridEdge edge;

  @override
  bool operator ==(Object other) => other is OpeningHit && other.edge == edge;

  @override
  int get hashCode => Object.hash(OpeningHit, edge);

  @override
  String toString() => 'OpeningHit(${edge.key})';
}

/// The room numbered [number].
final class RoomHit extends HitTarget {
  const RoomHit(this.number);

  final int number;

  @override
  bool operator ==(Object other) => other is RoomHit && other.number == number;

  @override
  int get hashCode => Object.hash(RoomHit, number);

  @override
  String toString() => 'RoomHit($number)';
}

/// Most a handle's hit area reaches from its centre, in screen pixels.
const double defaultHandleSlop = 22;

/// The square under [p] on a map of [cell] px squares, or null off the
/// grid.
GridPoint? cellAt(Offset p, double cell, DungeonLayout l) {
  final x = (p.dx / cell).floor();
  final y = (p.dy / cell).floor();
  if (x < 0 || y < 0 || x >= l.width || y >= l.height) return null;
  return GridPoint(x, y);
}

/// The square under [p], clamped onto the grid (for drags that leave it).
GridPoint clampedCellAt(Offset p, double cell, DungeonLayout l) => GridPoint(
      (p.dx / cell).floor().clamp(0, l.width - 1),
      (p.dy / cell).floor().clamp(0, l.height - 1),
    );

/// The nearest side of the square under [p], whatever lies on either side
/// of it: the square is split into four triangles by its diagonals, so the
/// pointer never needs to be more than half a square from the edge and two
/// parallel walls one square apart are never confused. Null off the grid.
GridEdge? nearestEdgeAt(Offset p, double cell, DungeonLayout l) {
  final c = cellAt(p, cell, l);
  if (c == null) return null;
  final fx = p.dx / cell - c.x;
  final fy = p.dy / cell - c.y;
  final left = fx;
  final right = 1 - fx;
  final top = fy;
  final bottom = 1 - fy;
  final m = math.min(math.min(left, right), math.min(top, bottom));
  if (m == left) return GridEdge(c.x, c.y, true);
  if (m == right) return GridEdge(c.x + 1, c.y, true);
  if (m == top) return GridEdge(c.x, c.y, false);
  return GridEdge(c.x, c.y + 1, false);
}

/// [nearestEdgeAt] when it can hold an opening (between a room and a
/// corridor or two rooms, [DungeonLayout.isDoorEdge]) or already does;
/// else null.
GridEdge? edgeAt(Offset p, double cell, DungeonLayout l) {
  final e = nearestEdgeAt(p, cell, l);
  if (e == null) return null;
  return l.isDoorEdge(e) || l.openings.containsKey(e.key) ? e : null;
}

/// How far [p] is from [e]'s grid line, in pixels.
double distanceToEdge(Offset p, double cell, GridEdge e) =>
    e.vertical ? (p.dx - e.x * cell).abs() : (p.dy - e.y * cell).abs();

/// Side of a resize handle in map pixels at [cell] px squares:
/// `max(8, min(10, round(cell * .42)))` (Map.dc.html `hs`).
double handleSize(double cell) =>
    math.max(8.0, math.min(10.0, (cell * 0.42).roundToDouble()));

/// Whether [room] is big enough at [cell] px squares to offer resize
/// handles: its shorter side is at least three handles long. Smaller rooms
/// change size through the room card's steppers.
bool handlesOffered(Room room, double cell) =>
    math.min(room.width, room.height) * cell >= 3 * handleSize(cell);

/// Centre of each of [room]'s handles, 4 px outside its corners and on the
/// middle of each side (Map.dc.html `hx`/`hy`).
Map<ResizeHandle, Offset> handleCentres(Room room, double cell) {
  final xs = [
    room.x * cell - 4,
    (room.x + room.width / 2) * cell,
    (room.x + room.width) * cell + 4,
  ];
  final ys = [
    room.y * cell - 4,
    (room.y + room.height / 2) * cell,
    (room.y + room.height) * cell + 4,
  ];
  return {
    for (final h in ResizeHandle.values) h: Offset(xs[h.dx + 1], ys[h.dy + 1]),
  };
}

/// The handle of [room] under [p], if any. Each handle answers within
/// `min(handleSlop, ¼ of the room's shorter side)` px of its centre on
/// both axes, so a tap in the middle of a small room never grabs one.
ResizeHandle? handleAt(Offset p, double cell, Room room,
    {double handleSlop = defaultHandleSlop}) {
  if (!handlesOffered(room, cell)) return null;
  final slop =
      math.min(handleSlop, math.min(room.width, room.height) * cell / 4);
  ResizeHandle? best;
  var bestDistance = double.infinity;
  handleCentres(room, cell).forEach((h, c) {
    final d = (p - c);
    if (d.dx.abs() <= slop && d.dy.abs() <= slop && d.distance < bestDistance) {
      best = h;
      bestDistance = d.distance;
    }
  });
  return best;
}

/// What a Select click at [p] lands on, in priority order: a handle of the
/// selected room ([selection] a [RoomSelection] on this floor), the stairs,
/// a trap, an opening (within ¼ square of its line), then a room. The
/// Players [view] skips traps and secret doors, as it does not draw them.
/// [handleSlop] is in map pixels (screen pixels over the viewer's scale).
HitTarget? hitAt(
  Offset p,
  double cell,
  DungeonLayout l, {
  required MapView view,
  MapSelection? selection,
  double handleSlop = defaultHandleSlop,
}) {
  if (selection case RoomSelection(:final number)) {
    final room = l.roomByNumberOrNull(number);
    if (room != null) {
      final h = handleAt(p, cell, room, handleSlop: handleSlop);
      if (h != null) return HandleHit(number, h);
    }
  }
  final c = cellAt(p, cell, l);
  if (c == null) return null;
  if (l.rooms.isNotEmpty) {
    if (c == l.stairs) return const StairsHit(StairsDirection.up);
    if (c == l.stairsDown) return const StairsHit(StairsDirection.down);
  }
  if (view == MapView.dm && l.traps.contains(c)) return TrapHit(c);
  final e = nearestEdgeAt(p, cell, l);
  if (e != null && distanceToEdge(p, cell, e) <= cell / 4) {
    final o = l.openings[e.key];
    if (o != null && (view == MapView.dm || o.type != DoorType.secret)) {
      return OpeningHit(e);
    }
  }
  final room = l.roomAt(c.x, c.y);
  return room == null ? null : RoomHit(room.number);
}

/// The selection a Select tap on [hit] makes on floor [floor].
MapSelection? selectionFor(HitTarget? hit, int floor) => switch (hit) {
      HandleHit(:final roomNumber) => RoomSelection(roomNumber),
      StairsHit(:final dir) => StairsSelection(floor, dir),
      TrapHit(:final cell) => TrapSelection(floor, cell),
      OpeningHit(:final edge) => OpeningSelection(floor, edge),
      RoomHit(:final number) => RoomSelection(number),
      null => null,
    };

/// What an Erase tap at [p] removes, as the edit that removes it, in this
/// order: a trap on the square, stairs on the square, an opening within ¼
/// square of the nearest edge, a corridor square, then the room. Null when
/// there is nothing to erase (rock, or off the grid). Like [hitAt], the
/// Players [view] skips traps and secret doors, as it does not draw them.
EditOp? eraseOpAt(Offset p, double cell, DungeonLayout l,
    {MapView view = MapView.dm}) {
  final c = cellAt(p, cell, l);
  if (c == null) return null;
  if (view == MapView.dm && l.traps.contains(c)) return ToggleTrap(c);
  if (c == l.stairs) return const RemoveStairs(StairsDirection.up);
  if (c == l.stairsDown) return const RemoveStairs(StairsDirection.down);
  final e = nearestEdgeAt(p, cell, l);
  if (e != null && distanceToEdge(p, cell, e) <= cell / 4) {
    final o = l.openings[e.key];
    if (o != null && (view == MapView.dm || o.type != DoorType.secret)) {
      return SetOpening(e, null);
    }
  }
  final v = l.cellAt(c.x, c.y);
  if (v == DungeonLayout.corridorCell) return EraseCells([c]);
  final room = l.roomAt(c.x, c.y);
  return room == null ? null : DeleteRoom(room.number);
}

/// The squares from [a] to [b], one step at a time across then down or up
/// (4-connected, like [PaintCorridor]'s joins), [a] excluded and [b]
/// included.
List<GridPoint> stepsBetween(GridPoint a, GridPoint b) {
  final out = <GridPoint>[];
  var x = a.x;
  var y = a.y;
  while (x != b.x) {
    x += x < b.x ? 1 : -1;
    out.add(GridPoint(x, y));
  }
  while (y != b.y) {
    y += y < b.y ? 1 : -1;
    out.add(GridPoint(x, y));
  }
  return out;
}

/// The rect of squares spanned by [a] and [b], both included.
GridRect rectBetween(GridPoint a, GridPoint b) {
  final x = math.min(a.x, b.x);
  final y = math.min(a.y, b.y);
  return GridRect(x, y, (a.x - b.x).abs() + 1, (a.y - b.y).abs() + 1);
}

/// [r] in map pixels at [cell] px squares.
Rect cellRect(GridRect r, double cell) =>
    Rect.fromLTWH(r.x * cell, r.y * cell, r.width * cell, r.height * cell);
