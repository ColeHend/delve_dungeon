import 'dart:math' as math;

import 'dungeon_generator.dart';
import 'layout_generator.dart';
import 'models.dart';
import 'rng.dart';
import 'share_code.dart' show ShareCode;

/// Smallest room side, in squares, that an edit accepts.
const int minRoomSide = 2;

/// Why [roomRectRefusal] refuses a rect that overlaps another room.
const String roomOverlapRefusal = "Rooms can't overlap";

/// Why [roomRectRefusal] refuses a rect under [minRoomSide] a side.
const String roomTooSmallRefusal =
    'Rooms are at least $minRoomSide × $minRoomSide squares';

/// Why [roomRectRefusal] refuses a rect that leaves the grid.
const String offMapRefusal = "That's off the map";

/// Why [SetOpening] refuses an edge that is not a door edge.
const String doorEdgeRefusal =
    'Doors go in a wall between a room and a corridor or two rooms';

/// Why [ToggleTrap] refuses a rock square.
const String trapCellRefusal = 'Traps go on a room or corridor square';

/// Why [SetStairs] refuses a rock square.
const String stairsCellRefusal = 'Stairs go on a room or corridor square';

/// Why a room can't be drawn over [r] on [l], or null if it can: under
/// [minRoomSide] a side (skipped when [checkSize] is false, as for a move,
/// which keeps the room's size), off the grid, or overlapping another room.
/// The room numbered [ignoreNumber] (the one being moved or resized) is not
/// counted as an overlap. [AddRoom], [MoveRoom] and [ResizeRoom] refuse
/// with exactly these reasons, so an editor can preview them.
String? roomRectRefusal(DungeonLayout l, GridRect r,
    {int? ignoreNumber, bool checkSize = true}) {
  if (checkSize && (r.width < minRoomSide || r.height < minRoomSide)) {
    return roomTooSmallRefusal;
  }
  if (r.x < 0 || r.y < 0 || r.right > l.width || r.bottom > l.height) {
    return offMapRefusal;
  }
  for (final room in l.rooms) {
    if (room.number != ignoreNumber && room.rect.overlaps(r)) {
      return roomOverlapRefusal;
    }
  }
  return null;
}

/// Which stairs on a floor: [up] is [DungeonLayout.stairs] (the way in),
/// [down] is [DungeonLayout.stairsDown].
enum StairsDirection { up, down }

/// A floor-by-floor copy of [d]'s map that hand edits can work on.
///
/// A generated dungeon's floors are rebuilt with [DungeonLayout.fromParts],
/// each floor's rooms sorted by number so list order is number order. Loot
/// for a custom dungeon cycles through rooms in list order, so
/// `DungeonGenerator().build(d.params, floors: materialise(d))` places
/// every item where [d] had it. A custom dungeon's floors are returned as
/// they are.
List<DungeonLayout> materialise(Dungeon d) =>
    d.custom ? d.floors : [for (final f in d.floors) _materialiseFloor(f)];

DungeonLayout _materialiseFloor(DungeonLayout l) => DungeonLayout.fromParts(
      width: l.width,
      height: l.height,
      rooms: l.roomsByNumber,
      corridors: l.corridorCells,
      openings: {for (final o in l.openings.values) o.key: o.type},
      traps: l.traps,
      stairs: l.stairs,
      stairsDown: l.stairsDown,
    );

/// The smallest grid that holds everything drawn on [floors] (rooms,
/// corridors, traps and stairs), never below [DungeonParams.minGrid].
/// [ResizeGrid] refuses anything smaller.
GridSize minGridFor(List<DungeonLayout> floors) {
  var w = DungeonParams.minGrid;
  var h = DungeonParams.minGrid;
  void fit(int right, int bottom) {
    w = math.max(w, right);
    h = math.max(h, bottom);
  }

  for (final f in floors) {
    for (final r in f.rooms) {
      fit(r.x + r.width, r.y + r.height);
    }
    for (final c in f.corridorCells) {
      fit(c.x + 1, c.y + 1);
    }
    for (final t in f.traps) {
      fit(t.x + 1, t.y + 1);
    }
    for (final s in [f.stairs, f.stairsDown]) {
      if (s != null) fit(s.x + 1, s.y + 1);
    }
  }
  return GridSize(w, h);
}

/// The first spot on [l], scanning rows top to bottom and each row left to
/// right, where a [w] × [h] room fits on rock: inside the grid, over no
/// corridor and no other room. A spot with a one-square gap to every other
/// room wins; when there is none, a spot touching another room will do.
/// Null when nothing fits. What the "Add room" button draws with [AddRoom].
GridRect? firstFreeRect(DungeonLayout l, int w, int h) {
  bool free(GridRect r, int gap) {
    if (r.x < 0 || r.y < 0 || r.right > l.width || r.bottom > l.height) {
      return false;
    }
    final grown =
        GridRect(r.x - gap, r.y - gap, r.width + 2 * gap, r.height + 2 * gap);
    for (final room in l.rooms) {
      if (room.rect.overlaps(grown)) return false;
    }
    for (var y = r.y; y < r.bottom; y++) {
      for (var x = r.x; x < r.right; x++) {
        if (l.cellAt(x, y) != DungeonLayout.rockCell) return false;
      }
    }
    return true;
  }

  for (final gap in const [1, 0]) {
    for (var y = 0; y + h <= l.height; y++) {
      for (var x = 0; x + w <= l.width; x++) {
        final r = GridRect(x, y, w, h);
        if (free(r, gap)) return r;
      }
    }
  }
  return null;
}

/// One hand edit to a dungeon's map. Apply it with [applyEdit].
sealed class EditOp {
  const EditOp();
}

/// Draws a room. Its number is one more than the highest in the dungeon (1
/// on an empty one). Without a [kind], the first room on an empty top floor
/// is the entrance, the first on an empty deeper floor the landing, and any
/// other room empty. A corridor that ran through the area still connects:
/// an arch is cut wherever it meets the new room's wall. Refused when the
/// floor already holds [ShareCode.maxRooms] rooms.
final class AddRoom extends EditOp {
  /// Draws a room over [rect].
  const AddRoom(this.rect, {this.kind});

  final GridRect rect;
  final RoomKind? kind;
}

/// Moves room [number] by ([dx], [dy]) squares, with the doors on its walls,
/// the traps and stairs inside it. Doors that no longer meet floor are
/// dropped; corridor under the new position becomes room floor (cut with
/// arches where it meets the corridor outside, as [AddRoom] does) and the
/// squares it leaves become rock.
final class MoveRoom extends EditOp {
  /// Moves a room.
  const MoveRoom(this.number, this.dx, this.dy);

  final int number;
  final int dx;
  final int dy;
}

/// Gives room [number] a new [rect]. Doors on walls the old and new rooms
/// share are kept, traps left outside are dropped, and stairs inside are
/// pulled into the new rect. Corridor the room grows over is cut with arches
/// where it meets the corridor outside, as [AddRoom] does.
final class ResizeRoom extends EditOp {
  /// Resizes a room.
  const ResizeRoom(this.number, this.rect);

  final int number;
  final GridRect rect;
}

/// Deletes room [number]: its squares become rock, and its doors, traps and
/// stairs go with it.
final class DeleteRoom extends EditOp {
  /// Deletes a room.
  const DeleteRoom(this.number);

  final int number;
}

/// Sets room [number]'s kind. Entrance, Ending room, Landing and Stairs
/// down are unique (see [applyEdit]); setting one demotes its old holder to
/// [RoomKind.empty]. Stairs never move.
final class SetRoomKind extends EditOp {
  /// Changes a room's kind.
  const SetRoomKind(this.number, this.kind);

  final int number;
  final RoomKind kind;
}

/// Carves a corridor along [path]. Points that are not neighbours are
/// joined with an L (across first, then down or up). Rock becomes corridor;
/// rooms are untouched. Where the path crosses from one room or corridor
/// into another, an arch is cut unless the wall already has an opening.
final class PaintCorridor extends EditOp {
  /// Carves a corridor.
  const PaintCorridor(this.path);

  final List<GridPoint> path;
}

/// Erases [cells]: traps go, corridor becomes rock. Room squares never
/// change, so a drag can't delete a room. Doors left facing rock go too.
final class EraseCells extends EditOp {
  /// Erases cells.
  const EraseCells(this.cells);

  final List<GridPoint> cells;
}

/// Puts an opening of [type] on [edge], changes its type, or removes it
/// when [type] is null. The edge must lie between a room and a corridor or
/// two rooms.
final class SetOpening extends EditOp {
  /// Sets or removes an opening.
  const SetOpening(this.edge, this.type);

  final GridEdge edge;
  final DoorType? type;
}

/// Adds a trap on [cell], or removes the one there.
final class ToggleTrap extends EditOp {
  /// Toggles a trap.
  const ToggleTrap(this.cell);

  final GridPoint cell;
}

/// Moves the floor's stairs up or down to [cell].
final class SetStairs extends EditOp {
  /// Places stairs.
  const SetStairs(this.cell, this.direction);

  final GridPoint cell;
  final StairsDirection direction;
}

/// Removes the floor's stairs up or down.
final class RemoveStairs extends EditOp {
  /// Removes stairs.
  const RemoveStairs(this.direction);

  final StairsDirection direction;
}

/// Resizes the grid of every floor (and the params' grid) to [width] ×
/// [height]. Never crops: see [minGridFor].
final class ResizeGrid extends EditOp {
  /// Resizes the grid.
  const ResizeGrid(this.width, this.height);

  final int width;
  final int height;
}

/// Adds a floor at the bottom: generated from the params (its landing under
/// the old bottom floor's stairs down), or empty when [blank]. The old
/// bottom floor gets stairs down if it has none.
final class AddFloor extends EditOp {
  /// Adds a floor.
  const AddFloor({this.blank = false});

  final bool blank;
}

/// Removes the bottom floor. The new bottom floor's Stairs down room becomes
/// the Ending room and its stairs down go.
final class RemoveFloor extends EditOp {
  /// Removes the bottom floor.
  const RemoveFloor();
}

/// Numbers every room again, floor by floor, continuing from the floor
/// above: the arrival room first, the ending (or stairs down) room last,
/// the rest by walking distance from the arrival. Rooms stay in the same
/// list order, so loot stays in the same physical rooms.
final class Renumber extends EditOp {
  /// Renumbers rooms.
  const Renumber();
}

/// What [applyEdit] did.
sealed class EditResult {
  const EditResult();
}

/// An edit that went through. Rebuild with
/// `DungeonGenerator().build(params, floors: floors)`.
final class EditApplied extends EditResult {
  /// Creates an applied edit.
  const EditApplied({
    required this.floors,
    required this.params,
    this.renumbered = const {},
    this.removedRooms = const {},
    this.addedRoom,
  });

  /// The whole new floor list. Floors the edit did not touch are the same
  /// objects as before.
  final List<DungeonLayout> floors;

  /// The dungeon's params, with the floor count and grid updated by
  /// [ResizeGrid], [AddFloor] and [RemoveFloor].
  final DungeonParams params;

  /// Old to new room numbers, for every number [Renumber] changed.
  final Map<int, int> renumbered;

  /// Room numbers that no longer exist ([DeleteRoom], [RemoveFloor]).
  final Set<int> removedRooms;

  /// The number [AddRoom] gave its room.
  final int? addedRoom;
}

/// An edit that was refused, and why.
final class EditRefused extends EditResult {
  /// Creates a refusal.
  const EditRefused(this.reason);

  /// A short sentence for a snackbar or a screen reader announcement.
  final String reason;

  @override
  String toString() => 'EditRefused($reason)';
}

/// Applies [op] to floor [floor] (0 is the top) of [dungeon]. Pure: the
/// dungeon is not changed.
///
/// A generated dungeon is first [materialise]d. Refusals leave nothing
/// changed. Every applied edit keeps these rules true:
/// - rooms stay inside the grid, at least [minRoomSide] squares a side when
///   drawn or resized, and never overlap;
/// - room numbers are unique across the dungeon;
/// - [RoomKind.entrance]: at most one, on the top floor only;
/// - [RoomKind.end]: at most one, on the bottom floor only;
/// - [RoomKind.landing]: at most one per floor, below the top floor only;
/// - [RoomKind.descent]: at most one per floor, on every floor but the
///   bottom one.
EditResult applyEdit(Dungeon dungeon, int floor, EditOp op) {
  final floors = materialise(dungeon);
  if (floor < 0 || floor >= floors.length) {
    return EditRefused('There is no floor ${floor + 1}');
  }
  final e = _Editor(floors, floor, dungeon.params);
  return switch (op) {
    AddRoom() => e.addRoom(op),
    MoveRoom() => e.moveRoom(op),
    ResizeRoom() => e.resizeRoom(op),
    DeleteRoom() => e.deleteRoom(op),
    SetRoomKind() => e.setRoomKind(op),
    PaintCorridor() => e.paintCorridor(op),
    EraseCells() => e.eraseCells(op),
    SetOpening() => e.setOpening(op),
    ToggleTrap() => e.toggleTrap(op),
    SetStairs() => e.setStairs(op),
    RemoveStairs() => e.removeStairs(op),
    ResizeGrid() => e.resizeGrid(op),
    AddFloor() => e.addFloor(op),
    RemoveFloor() => e.removeFloor(),
    Renumber() => e.renumber(),
  };
}

/// Why a [kind] can't go on floor [floor] of [floorCount], or null if it
/// can. Only the four unique kinds have a floor rule.
String? kindRefusal(RoomKind kind, int floor, int floorCount) {
  final last = floor == floorCount - 1;
  return switch (kind) {
    RoomKind.entrance when floor != 0 => 'The entrance goes on the top floor',
    RoomKind.end when !last => 'The ending room goes on the bottom floor',
    RoomKind.landing when floor == 0 => 'Landing is for floors 2 and below',
    RoomKind.descent when last =>
      'Stairs down needs a floor below. Add a floor first.',
    _ => null,
  };
}

/// A floor's parts, mutable while an edit works on them.
class _Draft {
  _Draft(DungeonLayout l)
      : width = l.width,
        height = l.height,
        rooms = [...l.rooms],
        corridors = {...l.corridorCells},
        openings = {for (final o in l.openings.values) o.key: o.type},
        traps = [...l.traps],
        stairs = l.stairs,
        stairsDown = l.stairsDown;

  int width;
  int height;
  final List<Room> rooms;
  final Set<GridPoint> corridors;
  Map<String, DoorType> openings;
  final List<GridPoint> traps;
  GridPoint? stairs;
  GridPoint? stairsDown;

  DungeonLayout build() => DungeonLayout.fromParts(
        width: width,
        height: height,
        rooms: rooms,
        corridors: corridors,
        openings: openings,
        traps: traps,
        stairs: stairs,
        stairsDown: stairsDown,
      );
}

class _Editor {
  _Editor(this.floors, this.floor, this.params);

  final List<DungeonLayout> floors;
  final int floor;
  final DungeonParams params;

  DungeonLayout get layout => floors[floor];
  int get count => floors.length;

  static const _offMap = offMapRefusal;
  static const _sharedStairs = "Stairs up and down can't share a square";
  static const _tooManyRooms =
      'A floor holds at most ${ShareCode.maxRooms} rooms';

  /// Arches on [rect]'s boundary wherever a corridor cell outside meets a
  /// cell inside that was a corridor before the room covered it, so a
  /// corridor that ran through the area still connects. Existing openings
  /// are kept.
  void _linkCorridors(_Draft d, GridRect rect) {
    bool corridorAt(int x, int y) =>
        _inside(x, y) && layout.cellAt(x, y) == DungeonLayout.corridorCell;
    void link(GridPoint inner, GridPoint outer) {
      if (corridorAt(inner.x, inner.y) && corridorAt(outer.x, outer.y)) {
        d.openings.putIfAbsent(
            GridEdge.between(inner, outer).key, () => DoorType.arch);
      }
    }

    for (var x = rect.x; x < rect.right; x++) {
      link(GridPoint(x, rect.y), GridPoint(x, rect.y - 1));
      link(GridPoint(x, rect.bottom - 1), GridPoint(x, rect.bottom));
    }
    for (var y = rect.y; y < rect.bottom; y++) {
      link(GridPoint(rect.x, y), GridPoint(rect.x - 1, y));
      link(GridPoint(rect.right - 1, y), GridPoint(rect.right, y));
    }
  }

  EditApplied _with(DungeonLayout next,
          {Set<int> removed = const {}, int? added}) =>
      EditApplied(
        floors: [
          for (var i = 0; i < count; i++) i == floor ? next : floors[i],
        ],
        params: params,
        removedRooms: removed,
        addedRoom: added,
      );

  bool _inside(int x, int y) =>
      x >= 0 && y >= 0 && x < layout.width && y < layout.height;

  int? _indexOf(int number) {
    for (final r in layout.rooms) {
      if (r.number == number) return r.index;
    }
    return null;
  }

  EditRefused _noRoom(int number) => EditRefused('There is no room $number');

  /// Gives [rooms][index] [kind], demoting another holder of a unique kind
  /// on this floor to empty.
  void _setKind(List<Room> rooms, int index, RoomKind kind) {
    if (kind.isStructural) {
      for (var i = 0; i < rooms.length; i++) {
        if (i != index && rooms[i].kind == kind) {
          rooms[i] = rooms[i].copyWith(kind: RoomKind.empty);
        }
      }
    }
    rooms[index] = rooms[index].copyWith(kind: kind);
  }

  static bool _onBoundary(GridEdge e, GridRect r) =>
      r.contains(e.before.x, e.before.y) != r.contains(e.after.x, e.after.y);

  static int _maxNumber(List<DungeonLayout> floors) {
    var n = 0;
    for (final f in floors) {
      for (final r in f.rooms) {
        n = math.max(n, r.number);
      }
    }
    return n;
  }

  EditResult addRoom(AddRoom op) {
    // A share code holds at most this many rooms a floor.
    if (layout.rooms.length >= ShareCode.maxRooms) {
      return const EditRefused(_tooManyRooms);
    }
    final refusal = roomRectRefusal(layout, op.rect);
    if (refusal != null) return EditRefused(refusal);
    final RoomKind kind;
    if (op.kind != null) {
      final k = kindRefusal(op.kind!, floor, count);
      if (k != null) return EditRefused(k);
      kind = op.kind!;
    } else if (layout.rooms.isEmpty) {
      kind = floor == 0 ? RoomKind.entrance : RoomKind.landing;
    } else {
      kind = RoomKind.empty;
    }
    final number = _maxNumber(floors) + 1;
    final d = _Draft(layout);
    final rect = op.rect;
    // A corridor that ran through the area keeps its connections.
    _linkCorridors(d, rect);
    d.rooms.add(Room(
      index: d.rooms.length,
      number: number,
      x: rect.x,
      y: rect.y,
      width: rect.width,
      height: rect.height,
      kind: RoomKind.empty,
    ));
    _setKind(d.rooms, d.rooms.length - 1, kind);
    return _with(d.build(), added: number);
  }

  EditResult moveRoom(MoveRoom op) {
    final i = _indexOf(op.number);
    if (i == null) return _noRoom(op.number);
    final old = layout.rooms[i];
    final rect = GridRect(old.x + op.dx, old.y + op.dy, old.width, old.height);
    // A move keeps the room's size, so only the grid and overlaps count.
    final refusal = roomRectRefusal(layout, rect,
        ignoreNumber: old.number, checkSize: false);
    if (refusal != null) return EditRefused(refusal);
    final d = _Draft(layout);
    final from = old.rect;
    GridPoint shift(GridPoint p) => GridPoint(p.x + op.dx, p.y + op.dy);
    GridPoint? carry(GridPoint? p) =>
        p != null && from.contains(p.x, p.y) ? shift(p) : p;

    final kept = <String, DoorType>{};
    final moved = <String, DoorType>{};
    for (final o in layout.openings.values) {
      final edge = GridEdge(o.x, o.y, o.vertical);
      if (_onBoundary(edge, from)) {
        moved[GridEdge(o.x + op.dx, o.y + op.dy, o.vertical).key] = o.type;
      } else {
        kept[o.key] = o.type;
      }
    }
    d.openings = {...kept, ...moved};
    for (var t = 0; t < d.traps.length; t++) {
      d.traps[t] = carry(d.traps[t])!;
    }
    d.stairs = carry(d.stairs);
    d.stairsDown = carry(d.stairsDown);
    if (d.stairs != null && d.stairs == d.stairsDown) {
      return const EditRefused(_sharedStairs);
    }
    _linkCorridors(d, rect);
    d.rooms[i] = old.copyWith(x: rect.x, y: rect.y);
    return _with(d.build());
  }

  EditResult resizeRoom(ResizeRoom op) {
    final i = _indexOf(op.number);
    if (i == null) return _noRoom(op.number);
    final old = layout.rooms[i];
    final refusal = roomRectRefusal(layout, op.rect, ignoreNumber: old.number);
    if (refusal != null) return EditRefused(refusal);
    final from = old.rect;
    final to = op.rect;
    final d = _Draft(layout);
    d.openings = {
      for (final o in layout.openings.values)
        if (!_onBoundary(GridEdge(o.x, o.y, o.vertical), from) ||
            _onBoundary(GridEdge(o.x, o.y, o.vertical), to))
          o.key: o.type,
    };
    d.traps
        .removeWhere((t) => from.contains(t.x, t.y) && !to.contains(t.x, t.y));
    GridPoint? clamp(GridPoint? p) => p != null && from.contains(p.x, p.y)
        ? GridPoint(
            p.x.clamp(to.x, to.right - 1), p.y.clamp(to.y, to.bottom - 1))
        : p;
    d.stairs = clamp(d.stairs);
    d.stairsDown = clamp(d.stairsDown);
    if (d.stairs != null && d.stairs == d.stairsDown) {
      return const EditRefused(_sharedStairs);
    }
    _linkCorridors(d, to);
    d.rooms[i] =
        old.copyWith(x: to.x, y: to.y, width: to.width, height: to.height);
    return _with(d.build());
  }

  EditResult deleteRoom(DeleteRoom op) {
    final i = _indexOf(op.number);
    if (i == null) return _noRoom(op.number);
    final rect = layout.rooms[i].rect;
    final d = _Draft(layout);
    d.rooms.removeAt(i);
    d.openings
        .removeWhere((key, _) => _onBoundary(GridEdge.tryParse(key)!, rect));
    d.traps.removeWhere((t) => rect.contains(t.x, t.y));
    if (d.stairs case final s? when rect.contains(s.x, s.y)) d.stairs = null;
    if (d.stairsDown case final s? when rect.contains(s.x, s.y)) {
      d.stairsDown = null;
    }
    return _with(d.build(), removed: {op.number});
  }

  EditResult setRoomKind(SetRoomKind op) {
    final i = _indexOf(op.number);
    if (i == null) return _noRoom(op.number);
    final k = kindRefusal(op.kind, floor, count);
    if (k != null) return EditRefused(k);
    final d = _Draft(layout);
    _setKind(d.rooms, i, op.kind);
    return _with(d.build());
  }

  EditResult paintCorridor(PaintCorridor op) {
    if (op.path.isEmpty) return const EditRefused('Draw at least one square');
    for (final p in op.path) {
      if (!_inside(p.x, p.y)) return const EditRefused(_offMap);
    }
    // Join the points with Ls, across first, like the generator's corridors.
    final cells = <GridPoint>[op.path.first];
    for (final p in op.path.skip(1)) {
      var x = cells.last.x;
      var y = cells.last.y;
      while (x != p.x) {
        x += x < p.x ? 1 : -1;
        cells.add(GridPoint(x, y));
      }
      while (y != p.y) {
        y += y < p.y ? 1 : -1;
        cells.add(GridPoint(x, y));
      }
    }
    final d = _Draft(layout);
    int region(GridPoint p) {
      final v = layout.cellAt(p.x, p.y);
      return v == DungeonLayout.rockCell ? DungeonLayout.corridorCell : v;
    }

    for (final c in cells) {
      if (layout.cellAt(c.x, c.y) == DungeonLayout.rockCell) {
        d.corridors.add(c);
      }
    }
    for (var k = 1; k < cells.length; k++) {
      final a = cells[k - 1];
      final b = cells[k];
      if (region(a) == region(b)) continue;
      d.openings.putIfAbsent(GridEdge.between(a, b).key, () => DoorType.arch);
    }
    return _with(d.build());
  }

  EditResult eraseCells(EraseCells op) {
    final d = _Draft(layout);
    var changed = false;
    for (final c in op.cells) {
      if (!_inside(c.x, c.y)) continue;
      if (d.traps.remove(c)) changed = true;
      if (layout.cellAt(c.x, c.y) == DungeonLayout.corridorCell &&
          d.corridors.remove(c)) {
        changed = true;
      }
    }
    if (!changed) return const EditRefused('Nothing to erase here');
    return _with(d.build());
  }

  EditResult setOpening(SetOpening op) {
    if (!layout.isDoorEdge(op.edge)) {
      return const EditRefused(doorEdgeRefusal);
    }
    final d = _Draft(layout);
    final type = op.type;
    if (type == null) {
      d.openings.remove(op.edge.key);
    } else {
      d.openings[op.edge.key] = type;
    }
    return _with(d.build());
  }

  EditResult toggleTrap(ToggleTrap op) {
    final c = op.cell;
    if (!layout.isFloor(c.x, c.y)) {
      return const EditRefused(trapCellRefusal);
    }
    final d = _Draft(layout);
    if (!d.traps.remove(c)) d.traps.add(c);
    return _with(d.build());
  }

  EditResult setStairs(SetStairs op) {
    final down = op.direction == StairsDirection.down;
    if (down && floor == count - 1) {
      return const EditRefused("There's no floor below. Add a floor first.");
    }
    final c = op.cell;
    if (!layout.isFloor(c.x, c.y)) {
      return const EditRefused(stairsCellRefusal);
    }
    if (c == (down ? layout.stairs : layout.stairsDown)) {
      return const EditRefused(_sharedStairs);
    }
    final d = _Draft(layout);
    if (down) {
      d.stairsDown = c;
    } else {
      d.stairs = c;
    }
    return _with(d.build());
  }

  EditResult removeStairs(RemoveStairs op) {
    final down = op.direction == StairsDirection.down;
    if ((down ? layout.stairsDown : layout.stairs) == null) {
      return EditRefused('There are no stairs ${down ? 'down' : 'up'} here');
    }
    final d = _Draft(layout);
    if (down) {
      d.stairsDown = null;
    } else {
      d.stairs = null;
    }
    return _with(d.build());
  }

  EditResult resizeGrid(ResizeGrid op) {
    const lo = DungeonParams.minGrid;
    const hi = DungeonParams.maxGrid;
    if (op.width < lo || op.width > hi || op.height < lo || op.height > hi) {
      return const EditRefused('The grid is $lo to $hi squares a side');
    }
    final need = minGridFor(floors);
    if (op.width < need.width || op.height < need.height) {
      return EditRefused(
          'Your drawing needs at least ${need.width} × ${need.height}');
    }
    return EditApplied(
      floors: [
        for (final f in floors)
          (_Draft(f)
                ..width = op.width
                ..height = op.height)
              .build(),
      ],
      params: params.copyWith(gridWidth: op.width, gridHeight: op.height),
    );
  }

  EditResult addFloor(AddFloor op) {
    if (count >= DungeonParams.maxFloors) {
      return const EditRefused(
          'A dungeon has at most ${DungeonParams.maxFloors} floors');
    }
    final old = floors.last;
    final d = _Draft(old);
    if (d.stairsDown == null && d.rooms.isNotEmpty) {
      final arrival = old.arrivalRoom!;
      var holder = old.endingRoom;
      if (holder == null) {
        holder = old.rooms.first;
        for (final r in old.rooms) {
          if (r.number > holder!.number) holder = r;
        }
      }
      final room = holder!;
      if (room.index != arrival.index) {
        _setKind(d.rooms, room.index, RoomKind.descent);
      }
      // Top row centre, stepping aside like the generator if the stairs up
      // are there.
      final s = d.stairs;
      for (final p in [
        GridPoint(room.centerX, room.y),
        GridPoint(room.centerX, room.y + room.height - 1),
        GridPoint(room.x, room.y),
      ]) {
        if (p != s) {
          d.stairsDown = p;
          break;
        }
      }
    }
    for (var i = 0; i < d.rooms.length; i++) {
      if (d.rooms[i].kind == RoomKind.end) {
        _setKind(d.rooms, i, RoomKind.descent);
      }
    }
    final above = d.build();
    final k = count;
    final DungeonLayout added;
    if (op.blank) {
      added = DungeonLayout.blank(old.width, old.height);
    } else {
      added = _materialiseFloor(const LayoutGenerator().generate(
        width: old.width,
        height: old.height,
        rooms: params.rooms,
        seed: floorSeed(params.seed, k),
        danger: params.danger,
        floor: k,
        numberOffset: _maxNumber(floors),
        arrival: above.stairsDown,
        hasFloorBelow: false,
      ));
    }
    return EditApplied(
      floors: [...floors.take(count - 1), above, added],
      params: params.copyWith(floors: count + 1),
    );
  }

  EditResult removeFloor() {
    if (count <= 1) {
      return const EditRefused('A dungeon needs at least one floor');
    }
    final dropped = floors.last;
    final d = _Draft(floors[count - 2]);
    for (var i = 0; i < d.rooms.length; i++) {
      if (d.rooms[i].kind == RoomKind.descent) {
        d.rooms[i] = d.rooms[i].copyWith(kind: RoomKind.end);
      }
    }
    d.stairsDown = null;
    return EditApplied(
      floors: [...floors.take(count - 2), d.build()],
      params: params.copyWith(floors: count - 1),
      removedRooms: {for (final r in dropped.rooms) r.number},
    );
  }

  EditResult renumber() {
    final out = <DungeonLayout>[];
    final changed = <int, int>{};
    var next = 1;
    for (final f in floors) {
      final order = renumberOrder(f);
      final numbers = List<int>.filled(f.rooms.length, 0);
      for (final r in order) {
        numbers[r.index] = next++;
      }
      var same = true;
      for (final r in f.rooms) {
        if (numbers[r.index] != r.number) {
          same = false;
          changed[r.number] = numbers[r.index];
        }
      }
      if (same) {
        out.add(f);
        continue;
      }
      final d = _Draft(f);
      for (var i = 0; i < d.rooms.length; i++) {
        d.rooms[i] = d.rooms[i].copyWith(number: numbers[i]);
      }
      out.add(d.build());
    }
    return EditApplied(floors: out, params: params, renumbered: changed);
  }
}

/// [layout]'s rooms in the order [Renumber] numbers them: the arrival room
/// ([DungeonLayout.arrivalRoom]) first, the ending or stairs down room last,
/// the rest by walking distance from the arrival
/// ([DungeonLayout.roomDistancesFrom]), ties by centre row (lowest on the
/// map first) then centre column (left first), and rooms that can't be
/// reached after the rest, by their old number.
List<Room> renumberOrder(DungeonLayout layout) {
  final arrival = layout.arrivalRoom;
  if (arrival == null) return const [];
  Room? last;
  for (final r in layout.rooms) {
    if ((r.kind == RoomKind.end || r.kind == RoomKind.descent) &&
        r.index != arrival.index) {
      last = r;
      break;
    }
  }
  final dist = layout.roomDistancesFrom(arrival);
  final rest = [
    for (final r in layout.rooms)
      if (r.index != arrival.index && r.index != last?.index) r,
  ];
  rest.sort((a, b) {
    final da = dist[a.index];
    final db = dist[b.index];
    if (da == null || db == null) {
      if (da != null) return -1;
      if (db != null) return 1;
      return a.number.compareTo(b.number);
    }
    var c = da.compareTo(db);
    if (c != 0) return c;
    c = b.centerY.compareTo(a.centerY);
    if (c != 0) return c;
    c = a.centerX.compareTo(b.centerX);
    if (c != 0) return c;
    return a.number.compareTo(b.number);
  });
  return [arrival, ...rest, if (last != null) last];
}
