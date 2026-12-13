import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('selections compare by value', () {
    const edge = GridEdge(3, 4, true);
    final pairs = <(MapSelection, MapSelection, MapSelection)>[
      (const RoomSelection(4), const RoomSelection(4), const RoomSelection(5)),
      (
        const OpeningSelection(1, edge),
        OpeningSelection(1, GridEdge.tryParse('3,4,v')!),
        const OpeningSelection(0, edge),
      ),
      (
        const TrapSelection(0, GridPoint(2, 2)),
        const TrapSelection(0, GridPoint(2, 2)),
        const TrapSelection(0, GridPoint(2, 3)),
      ),
      (
        const StairsSelection(1, StairsDirection.up),
        const StairsSelection(1, StairsDirection.up),
        const StairsSelection(1, StairsDirection.down),
      ),
    ];
    for (final (a, same, other) in pairs) {
      expect(a, same);
      expect(a.hashCode, same.hashCode);
      expect(a, isNot(other));
    }
    expect(
        const RoomSelection(1), isNot(const TrapSelection(1, GridPoint(1, 1))));
  });
}
