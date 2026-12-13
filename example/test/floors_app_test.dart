import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/rules/rules_cards.dart';
import 'package:flutter_test/flutter_test.dart';

// App text that counts rooms across every floor.

void main() {
  test('the landing card counts the rooms on every floor', () {
    final now = DateTime(2026, 12, 12, 10);
    SavedDungeon entry(DungeonParams params) => SavedDungeon(
          id: 'a',
          created: now,
          updated: now,
          params: params,
          rules: HouseRules.defaults(),
        );
    final deep = entry(const DungeonParams(floors: 3, cr: 6));
    final d = DungeonGenerator().generate(deep.params);
    expect(d.totalRooms, 24);
    final summary = DungeonSummary(deep, d, now);
    expect(summary.meta, 'Large · 3 floors · 24 rooms · CR 6');
    expect(summary.metaSpoken, 'Large, 3 floors, 24 rooms, CR 6');

    final one = entry(const DungeonParams(cr: 6));
    final single =
        DungeonSummary(one, DungeonGenerator().generate(one.params), now);
    expect(single.meta, 'Large · 8 rooms · CR 6');
  });

  test('the gold example counts the rooms on every floor', () {
    final rules = HouseRules.defaults();
    expect(GoldCard.exampleLine(rules, const DungeonParams(cr: 6, rooms: 8)),
        'CR 6 · 8 rooms → 6 × 8 × 25 = 1,200 gp');
    expect(
        GoldCard.exampleLine(
            rules, const DungeonParams(floors: 3, cr: 6, rooms: 8)),
        'CR 6 · 24 rooms → 6 × 24 × 25 = 3,600 gp');
  });
}
