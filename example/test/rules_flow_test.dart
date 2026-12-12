import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

// The House rules acceptance run (Phase 5) on the whole app with an
// in-memory preference store, at a desktop (1280x800) and a phone (360x800)
// window:
//
// * Gold per CR per room 40, Save, back: the same seed rebuilds with
//   6 × 8 × 40 = 1,920 gp (default settings); name, summary and seed stay;
// * a new app on the same store starts with those rules;
// * an invalid range (Small rooms minimum 5 > maximum 4) disables Save and
//   shows the problem; leaving asks first, Keep editing stays, Discard
//   leaves without saving;
// * Reset to defaults + Save restores HouseRules.defaults() and saves it.

Future<DungeonSession> _start(
    WidgetTester tester, MemoryPrefsStore store) async {
  final prefs = await DelvePrefs.load(store);
  await tester.pumpWidget(DelveDemo(prefs: prefs, exporter: FakeMapExporter()));
  await tester.pumpAndSettle();
  return DungeonScope.read(tester.element(find.byType(Navigator).first));
}

bool _saveEnabled(WidgetTester tester) =>
    tester
        .getSemantics(find.bySemanticsLabel('Save rules'))
        .getSemanticsData()
        .flagsCollection
        .isEnabled
        .toBoolOrNull() ??
    true;

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [Size(1280, 800), Size(360, 800)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('house rules save, survive a restart and reset at $name',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final store = MemoryPrefsStore();
      var session = await _start(tester, store);
      expect(session.rules, HouseRules.defaults());
      final d = session.dungeon;
      expect((d.params.cr, d.layout.placedRooms), (6, 8));
      expect(d.loot.gold, 1200);

      // Gold per CR per room 40, Save, back to the dungeon.
      await openHouseRulesPage(tester);
      await enterOnRulesPage(tester, 'Gold per CR per room', '40');
      expect(session.rules.goldPerCrPerRoom, 25, reason: 'only a draft');
      await tapOnRulesPage(tester, find.text('Save rules'));
      expect(find.text(kRulesSaved), findsOneWidget);
      expect(store.values[DelvePrefs.rulesKey], isNotNull);
      await leaveHouseRulesPage(tester);
      expect(find.byType(HouseRulesScreen), findsNothing);
      expect(session.dungeon.loot.gold, 1920);
      expect(formatGp(session.dungeon.loot.gold), '1,920 gp');
      expect(session.params.seed, d.params.seed);
      expect(session.dungeon.summary, d.summary);
      expect(session.dungeon.name, d.name);

      // A restart on the same store starts with the saved rules.
      await tester.pumpWidget(const SizedBox());
      session = await _start(tester, store);
      expect(session.rules.goldPerCrPerRoom, 40);
      expect(session.dungeon.loot.gold, 1920);

      // An invalid range: Save off, the problem shown, nothing applied.
      await openHouseRulesPage(tester);
      await enterOnRulesPage(tester, 'Small rooms, minimum', '5');
      expect(_saveEnabled(tester), isFalse);
      expect(find.byKey(HouseRulesScreen.problemsKey), findsOneWidget);
      expect(find.textContaining('Small: rooms must run low to high'),
          findsOneWidget);
      await tapOnRulesPage(tester, find.text('Save rules'));
      expect(session.rules.band(DungeonSize.small).minRooms, 2);

      // Leaving asks: Keep editing stays, Discard leaves unsaved.
      await leaveHouseRulesPage(tester);
      expect(find.text(kDiscardTitle), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseRulesScreen), findsOneWidget);
      await leaveHouseRulesPage(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseRulesScreen), findsNothing);
      expect(session.rules.band(DungeonSize.small).minRooms, 2);
      expect((await DelvePrefs.load(store)).rules.goldPerCrPerRoom, 40);

      // Reset to defaults, Save.
      await openHouseRulesPage(tester);
      expect(find.byKey(HouseRulesScreen.problemsKey), findsNothing,
          reason: 'the discarded draft is gone');
      await tapOnRulesPage(tester, find.text('Reset to defaults'));
      expect(session.rules.goldPerCrPerRoom, 40, reason: 'not saved yet');
      await tapOnRulesPage(tester, find.text('Save rules'));
      expect(session.rules, HouseRules.defaults());
      expect((await DelvePrefs.load(store)).rules, HouseRules.defaults());
      await leaveHouseRulesPage(tester);
      expect(session.dungeon.loot.gold, 1200);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
