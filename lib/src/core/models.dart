import 'dart:collection';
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

/// A rectangle of grid cells: [width] × [height] squares from the top-left
/// cell ([x], [y]).
class GridRect {
  /// Creates a rectangle of cells.
  const GridRect(this.x, this.y, this.width, this.height);

  final int x;
  final int y;
  final int width;
  final int height;

  /// One past the rightmost column.
  int get right => x + width;

  /// One past the bottom row.
  int get bottom => y + height;

  /// True when cell ([px], [py]) is inside.
  bool contains(int px, int py) =>
      px >= x && px < x + width && py >= y && py < y + height;

  /// True when the two rectangles share at least one cell. Rectangles that
  /// only touch along an edge do not overlap.
  bool overlaps(GridRect other) =>
      x < other.right &&
      other.x < right &&
      y < other.bottom &&
      other.y < bottom;

  @override
  bool operator ==(Object other) =>
      other is GridRect &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() => 'GridRect($x, $y, ${width}x$height)';
}

/// A grid's size in squares.
class GridSize {
  /// Creates a grid size.
  const GridSize(this.width, this.height);

  final int width;
  final int height;

  @override
  bool operator ==(Object other) =>
      other is GridSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '$width × $height';
}

/// The edge between two neighbouring cells, in [Opening] coordinates.
///
/// A vertical edge lies on the line X = [x] between cells (x - 1, y) and
/// (x, y); a horizontal one on the line Y = [y] between cells (x, y - 1) and
/// (x, y).
class GridEdge {
  /// Creates an edge on a grid line.
  const GridEdge(this.x, this.y, this.vertical);

  /// The edge between two 4-neighbouring cells [a] and [b], in either order.
  factory GridEdge.between(GridPoint a, GridPoint b) {
    assert((a.x - b.x).abs() + (a.y - b.y).abs() == 1,
        '$a and $b are not neighbours');
    return a.y == b.y
        ? GridEdge(math.max(a.x, b.x), a.y, true)
        : GridEdge(a.x, math.max(a.y, b.y), false);
  }

  /// Reads an [Opening.edgeKey] ("3,4,v"), or null if it is not one.
  static GridEdge? tryParse(String key) {
    final parts = key.split(',');
    if (parts.length != 3) return null;
    final x = int.tryParse(parts[0]);
    final y = int.tryParse(parts[1]);
    if (x == null || y == null) return null;
    return switch (parts[2]) {
      'v' => GridEdge(x, y, true),
      'h' => GridEdge(x, y, false),
      _ => null,
    };
  }

  final int x;
  final int y;
  final bool vertical;

  /// The cell on the left (vertical) or above (horizontal).
  GridPoint get before => vertical ? GridPoint(x - 1, y) : GridPoint(x, y - 1);

  /// The cell on the right (vertical) or below (horizontal).
  GridPoint get after => GridPoint(x, y);

  /// The key openings are stored under; see [Opening.edgeKey].
  String get key => Opening.edgeKey(x, y, vertical);

  @override
  bool operator ==(Object other) =>
      other is GridEdge &&
      other.x == x &&
      other.y == y &&
      other.vertical == vertical;

  @override
  int get hashCode => Object.hash(x, y, vertical);

  @override
  String toString() => 'GridEdge($key)';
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

  /// The cells the room covers.
  GridRect get rect => GridRect(x, y, width, height);

  /// A copy with the given fields changed.
  Room copyWith({
    int? index,
    int? number,
    int? x,
    int? y,
    int? width,
    int? height,
    RoomKind? kind,
  }) =>
      Room(
        index: index ?? this.index,
        number: number ?? this.number,
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
        kind: kind ?? this.kind,
      );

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

  /// Builds a floor from its parts, for hand-edited maps and share codes.
  ///
  /// Rooms are re-indexed by their position in [rooms] (their numbers and
  /// kinds are kept). The grid starts as rock, [corridors] are carved, then
  /// rooms are painted over them, so a corridor cell under a room becomes
  /// room floor.
  ///
  /// Every room must lie inside the grid with sides of at least 1, no two
  /// rooms may overlap (touching is fine) and room numbers must be unique.
  /// These are asserted: callers check user input first.
  ///
  /// [openings] (keyed by [Opening.edgeKey]) are kept only on an edge
  /// between two different walkable regions: a room and a corridor, or two
  /// rooms. Anything else (an edge touching rock or the border, between two
  /// corridor cells or inside one room) is dropped. [Opening.roomIndex] is
  /// recomputed (the room side; for two rooms the right or lower one, as in
  /// [Opening.sideOf]) and [Opening.onLoop] is false.
  ///
  /// [traps] are kept on walkable cells only, without repeats, in order.
  /// [stairs] and [stairsDown] become null unless they are on a walkable
  /// cell. [requestedRooms] is the room count, so a built floor is never
  /// [crowded].
  factory DungeonLayout.fromParts({
    required int width,
    required int height,
    required List<Room> rooms,
    Set<GridPoint> corridors = const {},
    Map<String, DoorType> openings = const {},
    List<GridPoint> traps = const [],
    GridPoint? stairs,
    GridPoint? stairsDown,
  }) {
    assert(width >= 1 && height >= 1, 'a grid needs at least one cell');
    bool inside(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;
    final grid = List<List<int>>.generate(
        height, (_) => List<int>.filled(width, rockCell));
    for (final c in corridors) {
      assert(inside(c.x, c.y), 'corridor $c is off the grid');
      if (inside(c.x, c.y)) grid[c.y][c.x] = corridorCell;
    }
    final indexed = <Room>[];
    final numbers = <int>{};
    for (var i = 0; i < rooms.length; i++) {
      final r = rooms[i];
      assert(
          r.width >= 1 &&
              r.height >= 1 &&
              r.x >= 0 &&
              r.y >= 0 &&
              r.width <= width - r.x &&
              r.height <= height - r.y,
          '$r is off the ${width}x$height grid');
      assert(numbers.add(r.number), 'room number ${r.number} is used twice');
      indexed.add(r.index == i ? r : r.copyWith(index: i));
      for (var y = math.max(0, r.y);
          y < math.min(height, r.y + r.height);
          y++) {
        for (var x = math.max(0, r.x);
            x < math.min(width, r.x + r.width);
            x++) {
          assert(grid[y][x] < 0, '$r overlaps ${rooms[grid[y][x]]}');
          grid[y][x] = i;
        }
      }
    }
    final kept = <String, Opening>{};
    for (final e in openings.entries) {
      final edge = GridEdge.tryParse(e.key);
      if (edge == null) continue;
      final a = edge.before;
      final b = edge.after;
      if (!inside(a.x, a.y) || !inside(b.x, b.y)) continue;
      final ga = grid[a.y][a.x];
      final gb = grid[b.y][b.x];
      if (ga == rockCell || gb == rockCell || ga == gb) continue;
      kept[edge.key] = Opening(
        x: edge.x,
        y: edge.y,
        vertical: edge.vertical,
        roomIndex: gb >= 0 ? gb : ga,
        onLoop: false,
        type: e.value,
      );
    }
    bool walkable(GridPoint? p) =>
        p != null && inside(p.x, p.y) && grid[p.y][p.x] != rockCell;
    final seen = <GridPoint>{};
    return DungeonLayout(
      width: width,
      height: height,
      rooms: List.unmodifiable(indexed),
      grid: grid,
      openings: Map.unmodifiable(kept),
      stairs: walkable(stairs) ? stairs : null,
      stairsDown: walkable(stairsDown) ? stairsDown : null,
      traps: List.unmodifiable([
        for (final t in traps)
          if (walkable(t) && seen.add(t)) t
      ]),
      requestedRooms: rooms.length,
    );
  }

  /// An empty floor: all rock, no rooms, corridors or stairs.
  factory DungeonLayout.blank(int width, int height) =>
      DungeonLayout.fromParts(width: width, height: height, rooms: const []);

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

  /// The room a party arrives in: the [entrance] (entrance or landing),
  /// else the lowest-numbered room, else null on a floor with no rooms.
  /// Renumbering and the map check measure reachability from here.
  Room? get arrivalRoom {
    final e = entrance;
    if (e != null) return e;
    Room? best;
    for (final r in rooms) {
      if (best == null || r.number < best.number) best = r;
    }
    return best;
  }

  /// Corridor cells (not room floor), in row-major order.
  late final Set<GridPoint> corridorCells = UnmodifiableSetView(<GridPoint>{
    for (var y = 0; y < height; y++)
      for (var x = 0; x < width; x++)
        if (_grid[y][x] == corridorCell) GridPoint(x, y),
  });

  /// True when [edge] lies between two different walkable regions (a room
  /// and a corridor, or two rooms): the only places an opening can go.
  bool isDoorEdge(GridEdge edge) {
    final a = edge.before;
    final b = edge.after;
    if (!isFloor(a.x, a.y) || !isFloor(b.x, b.y)) return false;
    return _grid[a.y][a.x] != _grid[b.y][b.x];
  }

  /// Walking distance, in squares, from [from] to every room, indexed like
  /// [rooms]: 0 for [from] itself, null for a room that can't be reached.
  ///
  /// Steps go between 4-neighbouring floor cells. Corridor cells connect
  /// freely and so do cells of one room; crossing a room's wall needs an
  /// opening of any type (secret doors included).
  List<int?> roomDistancesFrom(Room from) {
    final out = List<int?>.filled(rooms.length, null);
    final dist = List<int>.filled(width * height, -1);
    final queue = <int>[];
    for (var y = from.y; y < from.y + from.height; y++) {
      for (var x = from.x; x < from.x + from.width; x++) {
        dist[y * width + x] = 0;
        queue.add(y * width + x);
      }
    }
    out[from.index] = 0;
    for (var qi = 0; qi < queue.length; qi++) {
      final c = queue[qi];
      final cx = c % width;
      final cy = c ~/ width;
      final here = _grid[cy][cx];
      for (final (nx, ny) in [
        (cx - 1, cy),
        (cx + 1, cy),
        (cx, cy - 1),
        (cx, cy + 1),
      ]) {
        if (!isFloor(nx, ny) || dist[ny * width + nx] >= 0) continue;
        final there = _grid[ny][nx];
        if (there != here &&
            !openings.containsKey(
                GridEdge.between(GridPoint(cx, cy), GridPoint(nx, ny)).key)) {
          continue;
        }
        final d = dist[c] + 1;
        dist[ny * width + nx] = d;
        queue.add(ny * width + nx);
        if (there >= 0 && out[there] == null) out[there] = d;
      }
    }
    return out;
  }

  /// True when [other] holds the same floor: size, rooms (index, number,
  /// position, size and kind), grid, openings and their types, traps (in
  /// any order), stairs and stairs down. [requestedRooms] and
  /// [Opening.onLoop] are not compared. Layouts have no `==`: the app
  /// tells them apart by identity.
  bool sameAs(DungeonLayout other) {
    if (identical(this, other)) return true;
    if (width != other.width ||
        height != other.height ||
        rooms.length != other.rooms.length ||
        stairs != other.stairs ||
        stairsDown != other.stairsDown ||
        openings.length != other.openings.length) {
      return false;
    }
    for (var i = 0; i < rooms.length; i++) {
      final a = rooms[i];
      final b = other.rooms[i];
      if (a.index != b.index ||
          a.number != b.number ||
          a.x != b.x ||
          a.y != b.y ||
          a.width != b.width ||
          a.height != b.height ||
          a.kind != b.kind) {
        return false;
      }
    }
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (_grid[y][x] != other._grid[y][x]) return false;
      }
    }
    for (final e in openings.entries) {
      if (other.openings[e.key]?.type != e.value.type) return false;
    }
    final mine = traps.toSet();
    final theirs = other.traps.toSet();
    return mine.length == theirs.length && mine.containsAll(theirs);
  }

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
