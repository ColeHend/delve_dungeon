import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/generator_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

Future<DungeonSession> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  math.Random? random,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession();
  addTearDown(session.dispose);
  await tester.pumpWidget(DungeonScope(
    session: session,
    child: MaterialApp(
      theme: delveTheme(density: DelveDensity.desktop),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: GeneratorPanel(random: random),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return session;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _label(String label) => find.bySemanticsLabel(label);

String _caption(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(GeneratorPanel.sizeCaptionKey)).data!;

Finder _field(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(TextField));

String _fieldText(WidgetTester tester, Key key) =>
    tester.widget<TextField>(_field(key)).controller!.text;

Future<void> _type(WidgetTester tester, Key key, String text) async {
  await tester.ensureVisible(_field(key));
  await tester.enterText(_field(key), text);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('artboard copy and no overflow at both window sizes',
      (tester) async {
    for (final size in const [Size(1280, 800), Size(840, 700)]) {
      final semantics = tester.ensureSemantics();
      await _pump(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('GENERATOR'), findsOneWidget);
      expect(_caption(tester), 'Large · 6–10 rooms · 5–7 items');
      for (final t in [
        'Size',
        'Challenge rating',
        'Rooms',
        'Danger',
        'Modifiers',
        'Grid',
        'Generate dungeon',
        'Same seed and settings, same dungeon.',
        '1 square = 5 ft. Range 10–60.'
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(_label('Generator settings'), findsOneWidget);
      expect(find.byKey(GeneratorPanel.crowdedCalloutKey), findsNothing);
      expect(find.byTooltip('Roll in range'), findsOneWidget);
      semantics.dispose();
    }
  });

  testWidgets('size applies live with the band clamp', (tester) async {
    final session = await _pump(tester);
    await _tap(tester,
        _label(SizePicker.semanticLabelFor(DungeonSize.small, session.rules)));
    expect(session.params.size, DungeonSize.small);
    expect(session.params.rooms, 4);
    expect(_caption(tester), 'Small · 2–4 rooms · 2–3 items');

    await _tap(
        tester,
        _label(SizePicker.semanticLabelFor(
            DungeonSize.gargantuan, session.rules)));
    expect(session.params.size, DungeonSize.gargantuan);
    expect(session.params.rooms, 15);
    expect(_caption(tester), 'Gargantuan · 15–20+ rooms · 10–14 items');
  });

  testWidgets('CR stepper applies and stops at 1 and 30', (tester) async {
    final session = await _pump(tester);
    await _tap(tester, _label('Raise challenge rating'));
    expect(session.params.cr, 7);
    await _tap(tester, _label('Lower challenge rating'));
    await _tap(tester, _label('Lower challenge rating'));
    expect(session.params.cr, 5);
    session.apply(session.params.copyWith(cr: 1));
    await tester.pumpAndSettle();
    await _tap(tester, _label('Lower challenge rating'));
    expect(session.params.cr, 1);
    session.apply(session.params.copyWith(cr: 30));
    await tester.pumpAndSettle();
    await _tap(tester, _label('Raise challenge rating'));
    expect(session.params.cr, 30);
  });

  testWidgets('Rooms stepper reaches stepperMaxRooms; dice stays in band',
      (tester) async {
    final session = await _pump(tester, random: math.Random(7));
    await _tap(tester, _label('More rooms'));
    expect(session.params.rooms, 9);
    await _tap(tester, _label('Fewer rooms'));
    expect(session.params.rooms, 8);

    await _tap(
        tester,
        _label(SizePicker.semanticLabelFor(
            DungeonSize.gargantuan, session.rules)));
    final band = session.rules.band(DungeonSize.gargantuan);
    final seen = <int>{};
    for (var i = 0; i < 20; i++) {
      await _tap(tester, _label('Roll a room count in range'));
      final r = session.params.rooms;
      expect(r, inInclusiveRange(band.minRooms, band.maxRooms));
      seen.add(r);
    }
    expect(seen.length, greaterThan(1));

    for (var i = 0; i < 12; i++) {
      await _tap(tester, _label('More rooms'));
    }
    expect(session.params.rooms, band.stepperMaxRooms);
    expect(band.stepperMaxRooms, 24);
  });

  testWidgets('danger pills apply and swap the blurb', (tester) async {
    final session = await _pump(tester);
    await _tap(tester, find.byKey(const ValueKey('danger-traps')));
    expect(session.params.danger, Danger.traps);
    expect(tester.widget<Text>(find.byKey(GeneratorPanel.dangerBlurbKey)).data,
        Danger.traps.blurb);
  });

  testWidgets('modifiers follow the No combat and Boss rules', (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    const boss = ValueKey('modifier-boss');
    const noCombat = ValueKey('modifier-no-combat');
    const deadEnd = ValueKey('modifier-dead-end');

    // Horde: No combat is unavailable.
    expect(find.text('Puzzle or Traps only'), findsOneWidget);
    await _tap(tester, find.byKey(noCombat));
    expect(session.params.noCombat, isFalse);

    await _tap(tester, find.byKey(boss));
    expect(session.params.boss, isFalse);
    await _tap(tester, find.byKey(boss));
    expect(session.params.boss, isTrue);

    await _tap(tester, find.byKey(deadEnd));
    expect(session.params.deadEnd, isTrue);
    expect(find.text('No top prize, double gold'), findsOneWidget);

    // Puzzle: No combat turns Boss off and disables it.
    await _tap(tester, find.byKey(const ValueKey('danger-puzzle')));
    expect(find.text('Rewards brains over blades'), findsOneWidget);
    await _tap(tester, find.byKey(noCombat));
    expect(session.params.noCombatApplies, isTrue);
    expect(session.params.bossApplies, isFalse);
    expect(find.text('Off while No combat is on'), findsOneWidget);
    await _tap(tester, find.byKey(boss));
    expect(session.params.boss, isTrue, reason: 'Boss is disabled');
    expect(session.params.bossApplies, isFalse);
    expect(find.text('+3'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('grid fields apply only 10-60', (tester) async {
    final session = await _pump(tester);
    const w = GeneratorPanel.gridWidthKey;
    const h = GeneratorPanel.gridHeightKey;
    await _type(tester, w, '30');
    expect(session.params.gridWidth, 30);
    await _type(tester, h, '40');
    expect(session.params.gridHeight, 40);

    await _type(tester, w, '9');
    expect(session.params.gridWidth, 30);
    expect(_fieldText(tester, w), '9', reason: 'typed text is kept');
    await _type(tester, w, '61');
    expect(session.params.gridWidth, 30);
    await _type(tester, h, '60');
    expect(session.params.gridHeight, 60);
    await _type(tester, h, '10');
    expect(session.params.gridHeight, 10);
  });

  testWidgets('external undo and redo update the number fields',
      (tester) async {
    final session = await _pump(tester);
    const w = GeneratorPanel.gridWidthKey;
    await _type(tester, w, '33');
    expect(session.params.gridWidth, 33);
    session.undo();
    await tester.pumpAndSettle();
    expect(session.params.gridWidth, 25);
    expect(_fieldText(tester, w), '25');
    session.redo();
    await tester.pumpAndSettle();
    expect(_fieldText(tester, w), '33');
    session.apply(session.params.copyWith(gridHeight: 44));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, GeneratorPanel.gridHeightKey), '44');
  });

  testWidgets('crowded callout counts every floor', (tester) async {
    final session = await _pump(tester);
    // Default seed: floors 0 and 1 fit 10 rooms on 20×20, floor 2 fits 8.
    session.apply(session.params
        .copyWith(floors: 3, rooms: 10, gridWidth: 20, gridHeight: 20));
    await tester.pumpAndSettle();
    final d = session.dungeon;
    expect(d.layout.crowded, isFalse);
    expect(d.crowded, isTrue);
    expect(find.byKey(GeneratorPanel.crowdedCalloutKey), findsOneWidget);
    expect(find.text('Only ${d.totalRooms} of 30 rooms fit on this grid.'),
        findsOneWidget);
  });

  testWidgets('crowded callout and Use N×N', (tester) async {
    final session = await _pump(tester);
    session.apply(session.params.copyWith(
        size: DungeonSize.gargantuan,
        rooms: 24,
        gridWidth: 20,
        gridHeight: 20));
    await tester.pumpAndSettle();
    final layout = session.dungeon.layout;
    expect(layout.crowded, isTrue);
    expect(find.byKey(GeneratorPanel.crowdedCalloutKey), findsOneWidget);
    expect(
        find.text('Only ${layout.placedRooms} of 24 rooms fit on this grid.'),
        findsOneWidget);
    final n = suggestedGridSize(24);
    await _tap(tester, find.text('Use $n×$n'));
    expect(session.params.gridWidth, n);
    expect(session.params.gridHeight, n);
    expect(session.dungeon.layout.crowded, isFalse);
    expect(find.byKey(GeneratorPanel.crowdedCalloutKey), findsNothing);
    expect(_fieldText(tester, GeneratorPanel.gridWidthKey), '$n');
    expect(_fieldText(tester, GeneratorPanel.gridHeightKey), '$n');
  });

  testWidgets('Generate rolls a new seed and clears the selection',
      (tester) async {
    final session = await _pump(tester);
    session.selectRoom(3);
    await tester.pumpAndSettle();
    final seed = session.params.seed;
    final cr = session.params.cr;
    await _tap(tester, find.text('Generate dungeon'));
    expect(session.params.seed, isNot(seed));
    expect(session.params.cr, cr);
    expect(session.selectedRoom, isNull);
    expect(session.canUndo, isTrue);
  });
}
