/// The editing rules the desktop inspector and the phone share: which
/// kinds a room may take, which steps of its size and position steppers
/// work, where Place stairs starts, and what a selected door, trap or
/// stairs card says and does.
library;

import 'package:delve_dungeon/delve_dungeon.dart';

/// Room kinds in the edit card's order (Main-Floors.dc.html,
/// Phone-Room-Edit.dc.html).
const roomKindOrder = [
  RoomKind.entrance,
  RoomKind.combat,
  RoomKind.elite,
  RoomKind.trap,
  RoomKind.puzzle,
  RoomKind.treasure,
  RoomKind.empty,
  RoomKind.landing,
  RoomKind.descent,
  RoomKind.end,
];

/// The kinds [room] on floor [floor] of [floorCount] can be given
/// ([kindRefusal]), in [roomKindOrder]; its own kind is always listed.
List<RoomKind> roomKindChoices(Room room, int floor, int floorCount) => [
      for (final k in roomKindOrder)
        if (kindRefusal(k, floor, floorCount) == null || k == room.kind) k,
    ];

/// [room] on [layout] grown by [dw] squares wide and [dh] tall, or null
/// when that size is too small or does not fit there.
GridRect? resizedRoomRect(DungeonLayout layout, Room room, int dw, int dh) {
  final r = GridRect(room.x, room.y, room.width + dw, room.height + dh);
  if (r.width < minRoomSide || r.height < minRoomSide) return null;
  if (roomRectRefusal(layout, r, ignoreNumber: room.number) != null) {
    return null;
  }
  return r;
}

/// Whether [room] on [layout] can move [dx] squares right and [dy] down.
bool canMoveRoom(DungeonLayout layout, Room room, int dx, int dy) =>
    roomRectRefusal(
        layout, GridRect(room.x + dx, room.y + dy, room.width, room.height),
        ignoreNumber: room.number, checkSize: false) ==
    null;

/// The stairs Place stairs puts down on floor [floorIndex] of [dungeon]
/// before the user picks: down when that floor has a floor below and no
/// stairs down yet, else up.
StairsDirection defaultStairsDirection(Dungeon dungeon, int floorIndex) {
  final floors = dungeon.floors;
  final i = floorIndex.clamp(0, floors.length - 1);
  return i < floors.length - 1 && floors[i].stairsDown == null
      ? StairsDirection.down
      : StairsDirection.up;
}

/// A square as the cards write it: "V 15".
String cellName(GridPoint p) => '${columnLabel(p.x)} ${p.y + 1}';

/// A square without the space: "V15".
String cellNameTight(GridPoint p) => '${columnLabel(p.x)}${p.y + 1}';

/// What the card of a selected door, trap or stairs shows and does
/// (Main-Edit-Details.dc.html on desktop, Phone-Selection.dc.html on the
/// phone). Build it with [SelectionCardInfo.of].
class SelectionCardInfo {
  const SelectionCardInfo._({
    required this.floor,
    required this.icon,
    required this.label,
    required this.title,
    required this.shortTitle,
    required this.line,
    required this.removeLabel,
    required this.remove,
    required this.removeKey,
    this.door,
    this.doorType,
    this.goToFloor,
  });

  /// The details of [selection] in [dungeon], or null for a room (or
  /// nothing).
  static SelectionCardInfo? of(Dungeon dungeon, MapSelection? selection) {
    final d = dungeon;
    final count = d.floors.length;
    switch (selection) {
      case OpeningSelection(:final floor, :final edge):
        if (floor < 0 || floor >= count) return null;
        final layout = d.floors[floor];
        final opening = layout.openings[edge.key];
        final room = layout.roomAt(edge.after.x, edge.after.y) ??
            layout.roomAt(edge.before.x, edge.before.y);
        final title = room == null || opening == null
            ? 'Door'
            : 'Door · room ${room.number}, ${opening.sideOf(room).label} wall';
        return SelectionCardInfo._(
          floor: floor,
          icon: DelveIcons.placeDoor,
          label: 'Selected door',
          title: title,
          shortTitle: title,
          line: 'Between ${cellName(edge.before)} and ${cellName(edge.after)}',
          door: edge,
          doorType: opening?.type ?? DoorType.door,
          removeLabel: 'Remove door',
          removeKey: 'remove-door',
          remove: SetOpening(edge, null),
        );
      case TrapSelection(:final floor, :final cell):
        if (floor < 0 || floor >= count) return null;
        final room = d.floors[floor].roomAt(cell.x, cell.y);
        return SelectionCardInfo._(
          floor: floor,
          icon: DelveIcons.placeTrap,
          label: 'Selected trap',
          title: 'Trap at ${cellNameTight(cell)} · '
              '${room == null ? 'corridor' : 'room ${room.number}'}',
          shortTitle: 'Trap at ${cellNameTight(cell)}',
          line: 'DM view only',
          removeLabel: 'Remove trap',
          removeKey: 'remove-trap',
          remove: ToggleTrap(cell),
        );
      case StairsSelection(:final floor, :final dir):
        if (floor < 0 || floor >= count) return null;
        final layout = d.floors[floor];
        final down = dir == StairsDirection.down;
        final cell = down ? layout.stairsDown : layout.stairs;
        final room = cell == null ? null : layout.roomAt(cell.x, cell.y);
        final inRoom = room == null ? '' : 'room ${room.number} ';
        final String title;
        final String shortTitle;
        if (down) {
          title = 'Stairs down · $inRoom→ floor ${floor + 2}';
          shortTitle = 'Stairs down · to floor ${floor + 2}';
        } else if (floor == 0) {
          title = 'Stairs in${room == null ? '' : ' · room ${room.number}'}';
          shortTitle = title;
        } else {
          title = 'Stairs up · from floor $floor';
          shortTitle = 'Stairs up · to floor $floor';
        }
        final below = down && floor + 1 < count ? d.floors[floor + 1] : null;
        final target = down ? floor + 1 : floor - 1;
        return SelectionCardInfo._(
          floor: floor,
          icon: DelveIcons.placeStairs,
          label: 'Selected stairs',
          title: title,
          shortTitle: shortTitle,
          line: [
            if (cell != null) cellName(cell),
            if (below != null && cell != null && below.stairs == cell)
              'lines up with floor ${floor + 2}',
          ].join(' · '),
          goToFloor: (down || floor > 0) && target >= 0 && target < count
              ? target
              : null,
          removeLabel: 'Remove stairs',
          removeKey: 'remove-stairs',
          remove: RemoveStairs(dir),
        );
      case RoomSelection():
      case null:
        return null;
    }
  }

  /// The floor the selection is on (0 is the top).
  final int floor;

  /// The tool icon on the card's tile.
  final DelveIcons icon;

  /// The card's accessible name: "Selected door".
  final String label;

  /// The desktop card's title: "Door · room 1, east wall", "Trap at V15 ·
  /// room 3", "Stairs down · room 4 → floor 2".
  final String title;

  /// The phone selection bar's shorter title: "Trap at V15", "Stairs down ·
  /// to floor 2" (a door's is [title]).
  final String shortTitle;

  /// The desktop card's mono line: "Between I 5 and J 5", "DM view only".
  final String line;

  /// The selected door's wall, or null for a trap or stairs.
  final GridEdge? door;

  /// The selected door's type, or null for a trap or stairs.
  final DoorType? doorType;

  /// The floor "Go to floor N" shows (0 is the top), or null for none.
  final int? goToFloor;

  /// "Remove door", "Remove trap" or "Remove stairs".
  final String removeLabel;

  /// The value of the remove button's key on desktop: "remove-door".
  final String removeKey;

  /// The edit that removes the selected thing.
  final EditOp remove;
}
