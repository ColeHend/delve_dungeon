import 'layout_edit.dart' show StairsDirection;
import 'models.dart';

/// What is selected on a dungeon's map: a room, an opening (door or arch),
/// a trap or a flight of stairs. Rooms are named by their number, which is
/// unique across floors; everything else by its floor (0 is the top) and
/// where it is on that floor.
///
/// Selections compare by value, so a selection made again from the same
/// tap equals the one already held.
sealed class MapSelection {
  const MapSelection();
}

/// The room numbered [number], on whichever floor holds it.
final class RoomSelection extends MapSelection {
  /// Selects room [number].
  const RoomSelection(this.number);

  final int number;

  @override
  bool operator ==(Object other) =>
      other is RoomSelection && other.number == number;

  @override
  int get hashCode => Object.hash(RoomSelection, number);

  @override
  String toString() => 'RoomSelection($number)';
}

/// The opening on [edge] of floor [floor].
final class OpeningSelection extends MapSelection {
  /// Selects the opening on [edge] of [floor].
  const OpeningSelection(this.floor, this.edge);

  final int floor;
  final GridEdge edge;

  @override
  bool operator ==(Object other) =>
      other is OpeningSelection && other.floor == floor && other.edge == edge;

  @override
  int get hashCode => Object.hash(OpeningSelection, floor, edge);

  @override
  String toString() => 'OpeningSelection($floor, ${edge.key})';
}

/// The trap on [cell] of floor [floor].
final class TrapSelection extends MapSelection {
  /// Selects the trap on [cell] of [floor].
  const TrapSelection(this.floor, this.cell);

  final int floor;
  final GridPoint cell;

  @override
  bool operator ==(Object other) =>
      other is TrapSelection && other.floor == floor && other.cell == cell;

  @override
  int get hashCode => Object.hash(TrapSelection, floor, cell);

  @override
  String toString() => 'TrapSelection($floor, ${cell.x},${cell.y})';
}

/// The stairs going [dir] on floor [floor].
final class StairsSelection extends MapSelection {
  /// Selects the stairs going [dir] on [floor].
  const StairsSelection(this.floor, this.dir);

  final int floor;
  final StairsDirection dir;

  @override
  bool operator ==(Object other) =>
      other is StairsSelection && other.floor == floor && other.dir == dir;

  @override
  int get hashCode => Object.hash(StairsSelection, floor, dir);

  @override
  String toString() => 'StairsSelection($floor, ${dir.name})';
}
