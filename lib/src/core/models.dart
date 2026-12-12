import 'dart:math' as math;

/// Rough dungeon size. [HouseRules] maps each size to room and item ranges.
enum DungeonSize {
  small('Small'),
  medium('Medium'),
  large('Large'),
  huge('Huge'),
  gargantuan('Gargantuan');

  const DungeonSize(this.label);

  final String label;

  /// One letter for the compact size picker: S, M, L, H, G.
  String get letter => label.substring(0, 1);
}

/// What kind of danger fills the dungeon.
enum Danger {
  puzzle('Puzzle', 'Riddles, mechanisms and locked doors. No combat adds +1.'),
  traps('Traps', 'A gauntlet of pits, blades and runes. No combat adds +1.'),
  horde('Horde', 'A grind through waves of weaker monsters.'),
  elite('Elite', 'Fewer fights, every one of them dangerous.'),
  mixed('Mixed', 'A bit of everything: fights, traps and a puzzle.');

  const Danger(this.label, this.blurb);

  final String label;
  final String blurb;

  /// Only puzzle and trap dungeons can claim the No combat bonus.
  bool get allowsNoCombat => this == Danger.puzzle || this == Danger.traps;
}

/// D&D magic item rarity, lowest first.
enum Rarity {
  common('Common', 'C'),
  uncommon('Uncommon', 'U'),
  rare('Rare', 'R'),
  veryRare('Very Rare', 'VR'),
  legendary('Legendary', 'L');

  const Rarity(this.label, this.short);

  final String label;
  final String short;

  /// This rarity moved down [steps] places, never below common.
  Rarity lowered(int steps) => Rarity.values[math.max(0, index - steps)];
}

/// What a room is for. The ending room's display label depends on the
/// dungeon's modifiers; see `Dungeon.roomLabel`.
///
/// [entrance], [end], [descent] and [landing] are structural: the generator
/// assigns them by position, never from the danger's pool. New kinds go at
/// the end so existing indices never shift.
enum RoomKind {
  entrance('Entrance'),
  end('Ending room'),
  combat('Fight'),
  elite('Elite fight'),
  trap('Trap room'),
  puzzle('Puzzle'),
  treasure('Treasure cache'),
  empty('Empty / rest'),

  /// The deepest room on a floor that has a floor below. It holds the
  /// stairs down ([DungeonLayout.stairsDown]).
  descent('Stairs down'),

  /// The arrival room on the second floor and below. It holds the stairs
  /// up ([DungeonLayout.stairs]), under the stairs down of the floor above.
  landing('Landing');

  const RoomKind(this.label);

  final String label;

  /// True for the kinds placed by position rather than rolled: [entrance],
  /// [end], [descent] and [landing].
  bool get isStructural =>
      this == entrance || this == end || this == descent || this == landing;
}

/// How a corridor meets a room. Secret doors draw as wall in both views; the
/// DM view adds an S mark on them.
enum DoorType { arch, door, locked, secret }

/// A square on the grid, in cells.
class GridPoint {
  const GridPoint(this.x, this.y);

  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is GridPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'GridPoint($x, $y)';
}

/// A rectangular room. On the top floor the entrance has the lowest number
/// and the deepest room the highest; deeper floors carry on the numbering
/// from the floor above, starting at their landing.
class Room {
  const Room({
    required this.index,
    required this.number,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.kind,
  });

  /// Position in [DungeonLayout.rooms] and the value stored in its grid cells.
  final int index;

  /// The number shown on the map, unique across the dungeon's floors. 1 is
  /// the entrance.
  final int number;
  final int x;
  final int y;
  final int width;
  final int height;
  final RoomKind kind;

  int get centerX => x + width ~/ 2;
  int get centerY => y + height ~/ 2;

  /// Size in feet, at 5 ft per square.
  int get widthFt => width * 5;
  int get heightFt => height * 5;

  bool contains(int px, int py) =>
      px >= x && px < x + width && py >= y && py < y + height;

  @override
  String toString() => 'Room($number, ${kind.name}, $x,$y ${width}x$height)';
}

/// A side of a room.
enum Side {
  north('north'),
  east('east'),
  south('south'),
  west('west');

  const Side(this.label);
  final String label;
}

/// Where a corridor crosses into a room.
///
/// Coordinates are grid lines, not cells. A vertical opening sits on the line
/// X = [x] between cells (x - 1, y) and (x, y). A horizontal one sits on the
/// line Y = [y] between cells (x, y - 1) and (x, y).
class Opening {
  const Opening({
    required this.x,
    required this.y,
    required this.vertical,
    required this.roomIndex,
    required this.onLoop,
    required this.type,
  });

  final int x;
  final int y;
  final bool vertical;

  /// Index of the room this opening leads into.
  final int roomIndex;

  /// True when the corridor is one of the extra loop corridors, which is
  /// where secret doors come from.
  final bool onLoop;
  final DoorType type;

  String get key => edgeKey(x, y, vertical);

  /// Which wall of [room] this opening is on.
  ///
  /// The opening sits on a grid line between two cells. A vertical one on
  /// X = x lies on the room's west wall when x == room.x (the room is the
  /// cell to its right), otherwise on its east wall (x == room.x + width).
  /// A horizontal one on Y = y lies on the north wall when y == room.y,
  /// otherwise the south wall. The layout generator picks the room cell on
  /// the right/lower side first, which matches this rule.
  ///
  /// Only meaningful for an opening on [room]'s walls, such as one from
  /// [DungeonLayout.openingsFor]; any other opening reads as east or south.
  Side sideOf(Room room) {
    if (vertical) return x == room.x ? Side.west : Side.east;
    return y == room.y ? Side.north : Side.south;
  }

  static String edgeKey(int x, int y, bool vertical) =>
      vertical ? '$x,$y,v' : '$x,$y,h';
}

/// A straight run of wall along one grid line, merged from cell edges.
class WallSegment {
  const WallSegment({
    required this.horizontal,
    required this.at,
    required this.from,
    required this.to,
  });

  /// Horizontal runs lie on row line y = [at], from x = [from] to [to].
  /// Vertical runs lie on column line x = [at], from y = [from] to [to].
  final bool horizontal;
  final int at;
  final int from;
  final int to;

  @override
  String toString() => '${horizontal ? 'h' : 'v'}$at:$from-$to';
}

/// One floor of a dungeon: rooms, corridors, doors, traps and stairs.
class DungeonLayout {
  DungeonLayout({
    required this.width,
    required this.height,
    required this.rooms,
    required List<List<int>> grid,
    required this.openings,
    required this.stairs,
    required this.traps,
    required this.requestedRooms,
    this.stairsDown,
  }) : _grid = grid;

  /// Grid value for solid rock.
  static const int rockCell = -2;

  /// Grid value for corridor floor. Room floor holds the room's index.
  static const int corridorCell = -1;

  final int width;
  final int height;

  /// Rooms in placement order, so `rooms[i].index == i`.
  final List<Room> rooms;
  final List<List<int>> _grid;

  /// Openings keyed by [Opening.key].
  final Map<String, Opening> openings;

  /// The way in: the entrance stairs on the top floor, the stairs up (in
  /// the landing) on deeper floors. Null only for a floor with no rooms.
  final GridPoint? stairs;

  /// The stairs down to the next floor, in the [descentRoom] (or the only
  /// room of a one-room floor). Null on the deepest floor.
  final GridPoint? stairsDown;
  final List<GridPoint> traps;

  /// How many rooms were asked for. Fewer may fit on a small grid.
  final int requestedRooms;

  int get placedRooms => rooms.length;

  /// True when not every requested room fit on the grid.
  bool get crowded => placedRooms < requestedRooms;

  /// [rockCell], [corridorCell] or a room index.
  int cellAt(int x, int y) => _grid[y][x];

  bool isFloor(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && _grid[y][x] != rockCell;

  Room? roomAt(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final v = _grid[y][x];
    return v >= 0 ? rooms[v] : null;
  }

  Room roomByNumber(int number) => rooms.firstWhere((r) => r.number == number);

  Room? roomByNumberOrNull(int number) {
    for (final r in rooms) {
      if (r.number == number) return r;
    }
    return null;
  }

  /// The way in to this floor: the first room of kind [RoomKind.entrance]
  /// or [RoomKind.landing], or null if there is none.
  Room? get entrance {
    for (final r in rooms) {
      if (r.kind == RoomKind.entrance || r.kind == RoomKind.landing) return r;
    }
    return null;
  }

  /// The dungeon's ending room if it is on this floor: the first room of
  /// kind [RoomKind.end]. Null on a floor with a floor below (its deepest
  /// room is the [descentRoom]) and on a one-room floor.
  Room? get endingRoom {
    for (final r in rooms) {
      if (r.kind == RoomKind.end) return r;
    }
    return null;
  }

  /// The room holding the stairs down: the first room of kind
  /// [RoomKind.descent], or null.
  Room? get descentRoom {
    for (final r in rooms) {
      if (r.kind == RoomKind.descent) return r;
    }
    return null;
  }

  /// Openings on [room]'s walls: those with a cell of the room on either
  /// side of the grid line.
  List<Opening> openingsFor(Room room) => [
        for (final o in openings.values)
          if (room.contains(o.x, o.y) ||
              room.contains(
                  o.vertical ? o.x - 1 : o.x, o.vertical ? o.y : o.y - 1))
            o,
      ];

  /// Rooms sorted by number, for lists.
  List<Room> get roomsByNumber =>
      [...rooms]..sort((a, b) => a.number.compareTo(b.number));

  /// Wall runs to draw: every floor edge that meets rock, plus edges between
  /// a room and a corridor where no opening was cut. Secret doors stay wall.
  late final List<WallSegment> walls = _computeWalls();

  List<WallSegment> _computeWalls() {
    final out = <WallSegment>[];
    for (var lineY = 0; lineY <= height; lineY++) {
      var run = -1;
      for (var x = 0; x <= width; x++) {
        var wall = false;
        if (x < width) {
          final up = isFloor(x, lineY - 1);
          final down = isFloor(x, lineY);
          if (up != down) {
            wall = true;
          } else if (up && down && _grid[lineY - 1][x] != _grid[lineY][x]) {
            final opening = openings[Opening.edgeKey(x, lineY, false)];
            wall = opening == null || opening.type == DoorType.secret;
          }
        }
        if (wall && run < 0) run = x;
        if (!wall && run >= 0) {
          out.add(WallSegment(horizontal: true, at: lineY, from: run, to: x));
          run = -1;
        }
      }
    }
    for (var lineX = 0; lineX <= width; lineX++) {
      var run = -1;
      for (var y = 0; y <= height; y++) {
        var wall = false;
        if (y < height) {
          final left = isFloor(lineX - 1, y);
          final right = isFloor(lineX, y);
          if (left != right) {
            wall = true;
          } else if (left && right && _grid[y][lineX - 1] != _grid[y][lineX]) {
            final opening = openings[Opening.edgeKey(lineX, y, true)];
            wall = opening == null || opening.type == DoorType.secret;
          }
        }
        if (wall && run < 0) run = y;
        if (!wall && run >= 0) {
          out.add(WallSegment(horizontal: false, at: lineX, from: run, to: y));
          run = -1;
        }
      }
    }
    return out;
  }
}
