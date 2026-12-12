import 'dart:convert';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/rules/check_dungeon.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:delve_dungeon_example/rules/rules_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// The House rules page (Rules.dc.html) inside the app: draft editing, the
// share-code notice, the cap menus, item pools, "Check a dungeon", leaving
// with edits, and its layout at desktop and phone sizes.

class _App {
  _App(this.session, this.prefs, this.store);

  final DungeonSession session;
  final DelvePrefs prefs;
  final MemoryPrefsStore store;
}

const _artboardParams =
    DungeonParams(cr: 4, size: DungeonSize.medium, rooms: 5, boss: false);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The app on a fresh store with [params], House rules open.
Future<_App> _open(WidgetTester tester,
    {Size size = const Size(1280, 800),
    DungeonParams params = _artboardParams,
    MemoryPrefsStore? store}) async {
  _size(tester, size);
  final s = store ?? MemoryPrefsStore();
  final prefs = await DelvePrefs.load(s);
  final session =
      DungeonSession(rules: prefs.rules, params: params, started: true);
  addTearDown(session.dispose);
  await tester.pumpWidget(
      DelveDemo(session: session, prefs: prefs, exporter: FakeMapExporter()));
  await tester.pumpAndSettle();
  openHouseRules(tester.element(find.byType(Navigator).first));
  await tester.pumpAndSettle();
  expect(find.byType(HouseRulesScreen), findsOneWidget);
  return _App(session, prefs, s);
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await _show(tester, f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final f = find.bySemanticsLabel(label);
  await _show(tester, f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

String _step(WidgetTester tester, int n) => tester
    .widget<Text>(find.byKey(ValueKey('check-step-$n')))
    .textSpan!
    .toPlainText();

List<String> _steps(WidgetTester tester) =>
    [for (var n = 1; n <= 5; n++) _step(tester, n)];

bool _enabled(WidgetTester tester, Finder f) =>
    tester
        .getSemantics(f)
        .getSemanticsData()
        .flagsCollection
        .isEnabled
        .toBoolOrNull() ??
    true;

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('desktop: rules top bar, artboard values and aside steps',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(find.byType(RulesTopBar), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('House rules').first),
        isSemantics(isSelected: true));
    // Field values from the artboard (lines 56-115).
    for (final (label, value) in const [
      ('Small rooms, minimum', '2'),
      ('Gargantuan rooms, maximum', '20'),
      ('Common score band, maximum', '8'),
      ('Very rare score band, minimum', '21'),
      ('Legendary score band, minimum', '28'),
      ('Cap band two CR, maximum', '10'),
      ('Uncapped from CR', '11'),
      ('Boss bonus', '3'),
      ('No combat bonus', '1'),
      ('Dead end gold multiplier', '2'),
      ('Top prize count', '1'),
      ('Runner-up count, maximum', '2'),
      ('Gold per CR per room', '25'),
    ]) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(node.value, value, reason: label);
    }
    expect(find.bySemanticsLabel('Cap for CR 1 to 4: Rare'), findsOneWidget);
    expect(
        find.bySemanticsLabel('Cap for CR 5 to 10: Very Rare'), findsOneWidget);
    expect(
        find.bySemanticsLabel('Cap for CR 11 and up: No cap'), findsOneWidget);
    expect(find.text('+'), findsWidgets);
    expect(_steps(tester), [
      'CR 4 + 5 rooms = 9',
      '9 is in 9–14, so Uncommon',
      'CR 1–4 allows up to Rare, not reached',
      'Medium rolls 3–5: 1 Uncommon, the rest Common',
      '4 × 5 × 25 = 500 gp',
    ]);
    expect(find.text('CR 4 · 5 rooms → 4 × 5 × 25 = 500 gp'), findsOneWidget);
    // Nothing to save yet.
    expect(_enabled(tester, find.bySemanticsLabel('Save rules')), isFalse);
    expect(find.byKey(HouseRulesScreen.problemsKey), findsNothing);
    expect(find.byKey(HouseRulesScreen.sharedNoticeKey), findsNothing);
    semantics.dispose();
  });

  testWidgets('linked ranges, the gold example and validation', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    // A band's maximum moves the next band's minimum.
    await _enter(tester, 'Common score band, maximum', '9');
    expect(
        tester
            .getSemantics(find.bySemanticsLabel('Uncommon score band, minimum'))
            .value,
        '10');
    expect(_step(tester, 2), '9 is in 2–9, so Common');
    // Gold follows in the example line and step 5.
    await _enter(tester, 'Gold per CR per room', '40');
    expect(find.text('CR 4 · 5 rooms → 4 × 5 × 40 = 800 gp'), findsOneWidget);
    expect(_step(tester, 5), '4 × 5 × 40 = 800 gp');
    expect(_enabled(tester, find.bySemanticsLabel('Save rules')), isTrue);
    // An invalid range: Save disabled, the problem shown.
    await _enter(tester, 'Small rooms, minimum', '5');
    expect(find.byKey(HouseRulesScreen.problemsKey), findsOneWidget);
    expect(find.textContaining('Small: rooms must run low to high'),
        findsOneWidget);
    expect(_enabled(tester, find.bySemanticsLabel('Save rules')), isFalse);
    expect(_enabled(tester, find.bySemanticsLabel('Generate with these rules')),
        isFalse);
    // Nothing reached the session.
    expect(app.session.rules, HouseRules.defaults());
    await _enter(tester, 'Small rooms, minimum', '2');
    expect(find.byKey(HouseRulesScreen.problemsKey), findsNothing);
    semantics.dispose();
  });

  testWidgets('cap menu changes a cap and step 3 follows', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    await _tap(tester, find.bySemanticsLabel('Cap for CR 1 to 4: Rare'));
    // Middle rows offer no "No cap".
    expect(find.byKey(const ValueKey('cap-option-0-5')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('cap-option-0-1')));
    await tester.pumpAndSettle();
    expect(
        find.bySemanticsLabel('Cap for CR 1 to 4: Uncommon'), findsOneWidget);
    expect(_step(tester, 3), 'CR 1–4 allows up to Uncommon, just reached');

    // The open row: capping it adds a cap reaching CR 30.
    await _tap(tester, find.bySemanticsLabel('Cap for CR 11 and up: No cap'));
    await tester.tap(find.byKey(const ValueKey('cap-option-2-4')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Cap for CR 11 to 30: Legendary'),
        findsOneWidget);
    expect(find.bySemanticsLabel('Uncapped from CR'), findsNothing);
    // "No cap" on the last capped row reopens it.
    await _tap(tester, find.bySemanticsLabel('Cap for CR 11 to 30: Legendary'));
    await tester.tap(find.byKey(const ValueKey('cap-option-2-5')));
    await tester.pumpAndSettle();
    expect(
        find.bySemanticsLabel('Cap for CR 11 and up: No cap'), findsOneWidget);
    expect(app.session.rules, HouseRules.defaults());
    semantics.dispose();
  });

  testWidgets('item pools: remove, add with Enter, Escape cancels',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    String count(Rarity r) =>
        tester.widget<Text>(find.byKey(ValueKey('pool-count-${r.name}'))).data!;
    expect(count(Rarity.common), '4');
    await _tap(tester, find.bySemanticsLabel('Remove Potion of Healing'));
    expect(count(Rarity.common), '3');
    expect(find.text('Potion of Healing'), findsNothing);

    await _tap(tester, find.bySemanticsLabel('Add Common item'));
    final field = find.bySemanticsLabel('New Common item');
    expect(field, findsOneWidget);
    await tester.enterText(field, '  Rope of Climbing ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(count(Rarity.common), '4');
    expect(find.text('Rope of Climbing'), findsOneWidget);
    expect(find.bySemanticsLabel('New Common item'), findsNothing);

    await _tap(tester, find.bySemanticsLabel('Add Rare item'));
    await tester.enterText(find.bySemanticsLabel('New Rare item'), 'Wand');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('New Rare item'), findsNothing);
    expect(count(Rarity.rare), '4');

    // Save keeps the edited pool.
    await _tap(tester, find.bySemanticsLabel('Save rules'));
    expect(app.session.rules.itemPools[Rarity.common],
        contains('Rope of Climbing'));
    expect(app.prefs.rules.itemPools[Rarity.common],
        isNot(contains('Potion of Healing')));
    semantics.dispose();
  });

  testWidgets('Check a dungeon updates live and Generate uses its setup',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    final seed = app.session.params.seed;

    await tester.enterText(find.byKey(const ValueKey('check-cr')), '11');
    await tester.pumpAndSettle();
    expect(_step(tester, 1), 'CR 11 + 5 rooms = 16');
    expect(_step(tester, 3), 'CR 11 and up has no cap');

    await _tap(tester, find.bySemanticsLabel('Size: Medium'));
    await tester.tap(find.byKey(const ValueKey('check-size-option-2')));
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel('Modifiers: None'));
    await tester.tap(find.byKey(const ValueKey('check-modifiers-option-1')));
    await tester.pumpAndSettle();
    final checked = _artboardParams.copyWith(
        cr: 11, size: DungeonSize.large, rooms: 6, boss: true);
    expect(_steps(tester),
        [for (final s in explainLoot(HouseRules.defaults(), checked)) s.text]);
    expect(_step(tester, 1), contains('+ boss 3'));

    // A draft edit shows up in the steps at once.
    await _enter(tester, 'Gold per CR per room', '30');
    expect(_step(tester, 5), '11 × 6 × 30 = 1,980 gp');

    await _tap(tester, find.bySemanticsLabel('Generate with these rules'));
    expect(find.byType(HouseRulesScreen), findsNothing);
    expect(app.session.rules.goldPerCrPerRoom, 30);
    expect(app.prefs.rules.goldPerCrPerRoom, 30);
    final p = app.session.params;
    expect(p.seed, isNot(seed));
    expect((p.cr, p.size, p.rooms, p.bossApplies),
        (11, DungeonSize.large, 6, true));
    // The page is gone, so no "Rules saved" note is left over the editor.
    expect(find.text(kRulesSaved), findsNothing);
    semantics.dispose();
  });

  testWidgets('No combat in the check switches a fighting dungeon to Puzzle',
      (tester) async {
    await _open(tester, params: _artboardParams.copyWith(danger: Danger.horde));
    await _tap(tester, find.bySemanticsLabel('Modifiers: None'));
    await tester.tap(find.byKey(const ValueKey('check-modifiers-option-2')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Modifiers: No combat'), findsOneWidget);
    expect(_step(tester, 1), 'CR 4 + 5 rooms + no combat 1 = 10');
    expect(
        CheckModifiers.noCombat.applyTo(_artboardParams).danger, Danger.puzzle);
  });

  testWidgets('share-code rules: Use my saved rules, then Save them',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final store = MemoryPrefsStore();
    final shared = HouseRules.defaults().copyWith(goldPerCrPerRoom: 70);
    final app = await _open(tester, store: store);
    expect(find.byKey(HouseRulesScreen.sharedNoticeKey), findsNothing);

    app.session.loadShared(app.session.params, rules: shared);
    await tester.pumpAndSettle();
    expect(find.text(kSharedRulesNotice), findsOneWidget);
    // The draft follows the session's rules (it had no edits).
    expect(
        tester
            .getSemantics(find.bySemanticsLabel('Gold per CR per room'))
            .value,
        '70');
    await _tap(tester, find.text('Use my saved rules'));
    expect(app.session.rules, HouseRules.defaults());
    expect(find.text(kSharedRulesNotice), findsNothing);
    expect(
        tester
            .getSemantics(find.bySemanticsLabel('Gold per CR per room'))
            .value,
        '25');

    app.session.loadShared(app.session.params, rules: shared);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Save them'));
    expect(find.text(kSharedRulesNotice), findsNothing);
    expect(app.prefs.rules, shared);
    expect(
        HouseRules.fromJson(jsonDecode(store.values[DelvePrefs.rulesKey]!)
            as Map<String, Object?>),
        shared);
    expect(find.text(kRulesSaved), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('leaving with edits asks first (tab, system back)',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    await _enter(tester, 'Boss bonus', '5');

    await _tap(tester, find.bySemanticsLabel('Dungeons'));
    expect(find.text(kDiscardTitle), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    expect(find.byType(HouseRulesScreen), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Boss bonus')).value, '5');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(kDiscardTitle), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    expect(find.byType(HouseRulesScreen), findsNothing);
    expect(app.session.rules, HouseRules.defaults());
    expect(app.store.values.containsKey(DelvePrefs.rulesKey), isFalse);

    // Without edits it just leaves.
    openHouseRules(tester.element(find.byType(Navigator).first));
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel('Dungeons'));
    expect(find.byType(HouseRulesScreen), findsNothing);
    expect(find.text(kDiscardTitle), findsNothing);
    semantics.dispose();
  });

  testWidgets('phone: Back asks with edits; Generate shows the map',
      (tester) async {
    final semantics = tester.ensureSemantics();
    _size(tester, const Size(360, 800));
    final prefs = await DelvePrefs.load(MemoryPrefsStore());
    await tester.pumpWidget(DelveDemo(prefs: prefs));
    await tester.pumpAndSettle();
    // The New dungeon form's brass link.
    await _tap(tester, find.text('House rules'));
    expect(find.byType(HouseRulesScreen), findsOneWidget);
    expect(find.byKey(HouseRulesScreen.footerKey), findsOneWidget);
    expect(find.byType(RulesTopBar), findsNothing);

    await _enter(tester, 'Top prize count', '2');
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.text(kDiscardTitle), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));

    await _tap(tester, find.bySemanticsLabel('Generate with these rules'));
    expect(find.byType(HouseRulesScreen), findsNothing);
    expect(find.byType(PhoneMapScreen), findsOneWidget);
    expect(prefs.rules.topPrizes, 2);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('the page follows the window across the breakpoint',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _enter(tester, 'Boss bonus', '7');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byKey(HouseRulesScreen.footerKey), findsOneWidget);
    expect(find.byType(RulesTopBar), findsNothing);
    expect(tester.getSemantics(find.bySemanticsLabel('Boss bonus')).value, '7');
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.byType(RulesTopBar), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('aside beside the cards from 980 px of content, below it under',
      (tester) async {
    await _open(tester, size: const Size(1440, 1600));
    final aside = find.byType(CheckDungeonPanel);
    final sizes = find.byType(SizeBandsCard);
    final scores = find.byType(ScoreBandsCard);
    final pools = find.byType(ItemPoolsCard);
    // 1440: body 1256 wide, aside 320 + its share of the free space.
    expect(
        tester.getRect(aside).left, greaterThan(tester.getRect(pools).right));
    expect(tester.getSize(aside).width, moreOrLessEquals(320.28, epsilon: 0.1));
    expect(tester.getRect(sizes).top, tester.getRect(scores).top);
    expect(tester.getSize(sizes).height, tester.getSize(scores).height);
    expect(tester.getSize(pools).width,
        moreOrLessEquals(1256 - 20 - 320.28, epsilon: 0.1));

    // 1024: content 960 < 980, so the aside drops below; cards still pair.
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpAndSettle();
    expect(
        tester.getRect(aside).top, greaterThan(tester.getRect(pools).bottom));
    expect(tester.getRect(sizes).top, tester.getRect(scores).top);

    // 840: content 776 < 780, one card per row.
    tester.view.physicalSize = const Size(840, 700);
    await tester.pumpAndSettle();
    expect(
        tester.getRect(scores).top, greaterThan(tester.getRect(sizes).bottom));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(1440, 1600),
    Size(1280, 720),
    Size(1024, 768),
    Size(840, 700),
    Size(390, 844),
    Size(360, 640),
  ]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('no overflow at $name', (tester) async {
      await _open(tester, size: size);
      final scrollable = find
          .descendant(
              of: find.byKey(HouseRulesScreen.bodyKey),
              matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      while (true) {
        expect(tester.takeException(), isNull, reason: 'at ${position.pixels}');
        if (position.pixels >= position.maxScrollExtent) break;
        position.jumpTo(
            (position.pixels + 400).clamp(0.0, position.maxScrollExtent));
        await tester.pump();
      }
      // An invalid draft adds the callout; still no overflow.
      await _enter(tester, 'Small rooms, minimum', '9');
      expect(find.byKey(HouseRulesScreen.problemsKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a refused pool name says why', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, find.bySemanticsLabel('Add Common item'));
    await tester.enterText(
        find.bySemanticsLabel('New Common item'), 'potion of healing');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Already in Common.'), findsOneWidget);
    expect(find.bySemanticsLabel('New Common item'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Already in Common.'), findsNothing);
    semantics.dispose();
  });

  testWidgets('text scale 1.3: tables still fit their columns', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      await _open(tester, size: size);
      final scrollable = find
          .descendant(
              of: find.byKey(HouseRulesScreen.bodyKey),
              matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      while (true) {
        expect(tester.takeException(), isNull,
            reason: '$size at ${position.pixels}');
        if (position.pixels >= position.maxScrollExtent) break;
        position.jumpTo(
            (position.pixels + 400).clamp(0.0, position.maxScrollExtent));
        await tester.pump();
      }
    }
  });

  testWidgets('saving rules re-fits the phone form draft to the new band',
      (tester) async {
    _size(tester, const Size(390, 844));
    final prefs = await DelvePrefs.load(MemoryPrefsStore());
    final session = DungeonSession(rules: prefs.rules);
    addTearDown(session.dispose);
    await tester.pumpWidget(
        DelveDemo(session: session, prefs: prefs, exporter: FakeMapExporter()));
    await tester.pumpAndSettle();
    // The draft moves to Small (4 rooms); the session stays Large.
    await _tap(tester, find.bySemanticsLabel(RegExp('^Small')).first);
    expect(find.text('4'), findsWidgets);

    await _tap(tester, find.byKey(const ValueKey('new-dungeon-house-rules')));
    await _enter(tester, 'Small rooms, maximum', '8');
    await _enter(tester, 'Small rooms, minimum', '6');
    await _tap(tester, find.bySemanticsLabel('Save rules'));
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.byType(HouseRulesScreen), findsNothing);

    // The Rooms stepper now reads 6, and Generate uses it.
    await _tap(tester, find.byKey(const ValueKey('generate-dungeon')));
    expect(session.params.size, DungeonSize.small);
    expect(session.params.rooms, 6);
  });
}
