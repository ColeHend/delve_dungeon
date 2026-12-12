import 'dungeon_generator.dart';
import 'models.dart';

/// What a [MapIssue] is about, in the order [checkMap] lists them within a
/// floor.
enum MapIssueKind {
  /// A room that can't be reached from its floor's arrival room.
  unreachable,

  /// The top floor has rooms but no entrance.
  noEntrance,

  /// The dungeon has no ending room. A lone room on the deepest floor with
  /// rooms counts as its own ending, as [Dungeon.finalRoom] treats it.
  noEnding,

  /// A floor below the top one has rooms but no stairs up.
  noStairsUp,

  /// A floor with a floor below it has no stairs down.
  noStairsDown,

  /// A generated floor that could not fit every room asked for.
  crowded,
}

/// A soft warning about a map: nothing stops the dungeon working, but the
/// DM probably wants to know.
class MapIssue {
  /// Creates an issue.
  const MapIssue({
    required this.kind,
    required this.floor,
    required this.message,
    this.roomNumber,
  });

  /// What the issue is about.
  final MapIssueKind kind;

  /// The floor it is on, 0 for the top floor. A dungeon-wide issue
  /// ([MapIssueKind.noEnding]) is on the bottom floor, where the ending
  /// room belongs.
  final int floor;

  /// The room it is about, for [MapIssueKind.unreachable].
  final int? roomNumber;

  /// A short sentence to show. Floors are named ("Floor 2 …") only when the
  /// dungeon has more than one.
  final String message;

  @override
  String toString() => 'MapIssue(${kind.name}, $floor, $message)';
}

/// Soft warnings about [d]'s map, by floor and then in [MapIssueKind]
/// order. A freshly generated dungeon normally has none but
/// [MapIssueKind.crowded].
///
/// Reachability uses [DungeonLayout.roomDistancesFrom] from the floor's
/// [DungeonLayout.arrivalRoom], the same walk Renumber uses.
List<MapIssue> checkMap(Dungeon d) {
  final floors = d.floors;
  final many = floors.length > 1;
  final last = floors.length - 1;
  // A lone room on the deepest floor with rooms is its own ending (see
  // Dungeon.finalRoom), as in a generated one-room dungeon.
  final deepest = floors.lastWhere((f) => f.rooms.isNotEmpty,
      orElse: () => floors.last);
  final needsEnd = deepest.rooms.length > 1 &&
      !floors.any((f) => f.endingRoom != null);
  final out = <MapIssue>[];
  for (var k = 0; k < floors.length; k++) {
    final f = floors[k];
    final name = 'Floor ${k + 1}';
    final arrival = f.arrivalRoom;
    if (arrival != null) {
      final dist = f.roomDistancesFrom(arrival);
      final from = k == 0 ? 'the entrance' : 'the landing';
      for (final r in f.roomsByNumber) {
        if (dist[r.index] != null) continue;
        out.add(MapIssue(
          kind: MapIssueKind.unreachable,
          floor: k,
          roomNumber: r.number,
          message: many
              ? "$name: room ${r.number} can't be reached from $from"
              : "Room ${r.number} can't be reached from $from",
        ));
      }
    }
    if (k == 0 &&
        f.rooms.isNotEmpty &&
        !f.rooms.any((r) => r.kind == RoomKind.entrance)) {
      out.add(const MapIssue(
          kind: MapIssueKind.noEntrance, floor: 0, message: 'No entrance'));
    }
    if (k == last && needsEnd) {
      out.add(MapIssue(
          kind: MapIssueKind.noEnding, floor: k, message: 'No ending room'));
    }
    if (k > 0 && f.rooms.isNotEmpty && f.stairs == null) {
      out.add(MapIssue(
          kind: MapIssueKind.noStairsUp,
          floor: k,
          message: '$name has no stairs up'));
    }
    if (k < last && f.stairsDown == null) {
      out.add(MapIssue(
          kind: MapIssueKind.noStairsDown,
          floor: k,
          message: '$name has no stairs down'));
    }
    if (f.crowded) {
      final fit = 'only ${f.placedRooms} of ${f.requestedRooms} rooms fit';
      out.add(MapIssue(
          kind: MapIssueKind.crowded,
          floor: k,
          message: many ? '$name: $fit' : 'O${fit.substring(1)}'));
    }
  }
  return out;
}
