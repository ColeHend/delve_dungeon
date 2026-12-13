/// What a screen reader says after a hand edit goes through, on desktop
/// and on the phone alike ([editAnnouncement]).
library;

import 'package:delve_dungeon/delve_dungeon.dart';

import 'edit_details.dart' show cellName;

/// The short sentence read out after [op] went through as [result],
/// turning [before] into [after] on floor [floor] (the floor on screen when
/// it was applied, 0 is the top): "Room 9 added", "Door: locked", "Trap
/// added at V 15", "Corridor drawn, 6 squares". Null when there is nothing
/// worth saying (an erase that changed nothing).
///
/// Refusals are not covered: their reason is read out where they are shown.
String? editAnnouncement(
    EditOp op, EditApplied result, Dungeon before, Dungeon after,
    {required int floor}) {
  DungeonLayout? floorOf(Dungeon d) =>
      floor >= 0 && floor < d.floors.length ? d.floors[floor] : null;
  switch (op) {
    case AddRoom():
      final n = result.addedRoom;
      return n == null ? 'Room added' : 'Room $n added';
    case DeleteRoom(:final number):
      return 'Room $number deleted';
    case MoveRoom(:final number):
      final room = after.roomByNumber(number)?.room;
      return room == null
          ? 'Room $number moved'
          : 'Room $number moved to ${cellName(GridPoint(room.x, room.y))}';
    case ResizeRoom(:final number, :final rect):
      return 'Room $number is now ${rect.width} by ${rect.height}';
    case SetRoomKind(:final number, :final kind):
      return 'Room $number: ${kind.label}';
    case SetOpening(:final edge, :final type):
      if (type == null) return 'Door removed';
      final had = floorOf(before)?.openings[edge.key];
      if (had == null) {
        return type == DoorType.door
            ? 'Door added'
            : 'Door added: ${_doorName(type)}';
      }
      return 'Door: ${_doorName(type)}';
    case ToggleTrap(:final cell):
      final now = floorOf(after)?.traps.contains(cell) ?? false;
      return now ? 'Trap added at ${cellName(cell)}' : 'Trap removed';
    case SetStairs(:final direction):
      return switch (direction) {
        StairsDirection.down => 'Stairs down placed',
        StairsDirection.up when floor == 0 => 'Stairs in placed',
        StairsDirection.up => 'Stairs up placed',
      };
    case RemoveStairs():
      return 'Stairs removed';
    case PaintCorridor():
      final was = floorOf(before)?.corridorCells.length ?? 0;
      final now = floorOf(after)?.corridorCells.length ?? 0;
      final carved = now - was;
      return carved > 0
          ? 'Corridor drawn, ${_squares(carved)}'
          : 'Corridor drawn';
    case EraseCells(:final cells):
      final b = floorOf(before);
      final a = floorOf(after);
      if (b == null || a == null) return null;
      var erased = 0;
      for (final c in cells.toSet()) {
        if (c.x < 0 || c.y < 0 || c.x >= b.width || c.y >= b.height) continue;
        if (c.x >= a.width || c.y >= a.height) continue;
        if (b.cellAt(c.x, c.y) != a.cellAt(c.x, c.y) ||
            b.traps.contains(c) != a.traps.contains(c)) {
          erased++;
        }
      }
      return erased == 0 ? null : 'Erased ${_squares(erased)}';
    case Renumber():
      return 'Rooms renumbered';
    case AddFloor():
      return floorCountAnnouncement(before.floors.length, after.floors.length);
    case RemoveFloor():
      return floorCountAnnouncement(before.floors.length, after.floors.length);
    case ResizeGrid(:final width, :final height):
      return 'Grid is now $width by $height';
  }
}

/// What is read out when a dungeon goes from [before] floors to [after]:
/// "Floor 3 added", "Floor 3 removed", "Floors 3 to 5 removed". Null when
/// the count did not change.
String? floorCountAnnouncement(int before, int after) {
  if (after == before) return null;
  if (after > before) {
    return after - before == 1
        ? 'Floor $after added'
        : 'Floors ${before + 1} to $after added';
  }
  return before - after == 1
      ? 'Floor $before removed'
      : 'Floors ${after + 1} to $before removed';
}

String _squares(int n) => n == 1 ? '1 square' : '$n squares';

String _doorName(DoorType type) => switch (type) {
      DoorType.arch => 'arch',
      DoorType.door => 'door',
      DoorType.locked => 'locked',
      DoorType.secret => 'secret',
    };
