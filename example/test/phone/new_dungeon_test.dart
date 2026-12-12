import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

class _Harness {
  _Harness(this.session);

  final DungeonSession session;
  final generated = <DungeonParams>[];
  var closes = 0;
  var houseRules = 0;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  bool started = false,
  Size size = const Size(360, 800),
  bool withHouseRules = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final h = _Harness(DungeonSession(started: started));
  addTearDown(h.session.dispose);
  await tester.pumpWidget(DungeonScope(
    session: h.session,
    child: MaterialApp(
      theme: delveTheme(),
      home: Builder(builder: (context) {
        final s = DungeonScope.of(context);
        return NewDungeonScreen(
          initial: s.params,
          canClose: s.started,
          onClose: () => h.closes++,
          onGenerate: h.generated.add,
          onHouseRules: withHouseRules ? () => h.houseRules++ : null,
        );
      }),
    ),
  ));
  await tester.pumpAndSettle();
  return h;
}

String _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data!;

String _score(WidgetTester tester) => _text(tester, NewDungeonScreen.scoreKey);

Future<void> _tapLabel(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final f = find.byKey(key);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

ModifierRow _modifier(WidgetTester tester, String name) =>
    tester.widget<ModifierRow>(find.byKey(ValueKey('modifier-$name')));

Finder _field(String key) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('title, and Close only once a dungeon has been started',
      (tester) async {
    await _pump(tester);
    expect(find.text('New dungeon'), findsOneWidget);
    expect(find.bySemanticsLabel('Close'), findsNothing);
    expect(find.text('Generate dungeon'), findsOneWidget);
    expect(find.text('LOOT PREVIEW'), findsOneWidget);

    final h = await _pump(tester, started: true);
    expect(find.bySemanticsLabel('Close'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pump();
    expect(h.closes, 1);
    expect(h.generated, isEmpty);
  });

  testWidgets('brass House rules link in the header (Phone-Generate line 23)',
      (tester) async {
    final h = await _pump(tester);
    final link = find.byKey(const ValueKey('new-dungeon-house-rules'));
    expect(link, findsOneWidget);
    expect(tester.getSize(link).height, 44);
    final text = tester.widget<Text>(find.text('House rules'));
    expect(text.style!.color, DelveColors.primary);
    expect(text.style!.fontSize, 14);
    // At the right edge: 6 px header padding.
    expect(tester.getRect(link).right, 360 - 6);
    await tester.tap(link);
    expect(h.houseRules, 1);

    await _pump(tester, withHouseRules: false);
    expect(find.text('House rules'), findsNothing);
  });

  testWidgets('edits update the footer preview, not the session',
      (tester) async {
    final h = await _pump(tester);
    final initial = h.session.params;
    final gen = h.session.generator;
    int expected(DungeonParams p) => gen.previewLoot(p).score;
    var draft = initial;

    expect(_score(tester), '${expected(draft)}');

    await _tapLabel(tester, 'Raise challenge rating');
    draft = draft.copyWith(cr: draft.cr + 1);
    expect(_score(tester), '${expected(draft)}');
    expect(_score(tester), '${expected(initial) + 1}');

    await _tapLabel(tester, 'Fewer rooms');
    draft = draft.copyWith(rooms: draft.rooms - 1);
    expect(_score(tester), '${expected(draft)}');

    await _tapLabel(
        tester, SizePicker.semanticLabelFor(DungeonSize.huge, h.session.rules));
    draft = draft.withSize(DungeonSize.huge, h.session.rules);
    expect(_score(tester), '${expected(draft)}');
    final band = h.session.rules.band(DungeonSize.huge);
    expect(_text(tester, const ValueKey('size-caption')),
        'Huge · ${band.roomsLabel} rooms · ${band.itemsLabel} items');
    expect(_text(tester, const ValueKey('preview-items')),
        '${band.itemsLabel} items');

    await _tapKey(tester, const ValueKey('danger-puzzle'));
    draft = draft.copyWith(danger: Danger.puzzle);
    expect(_text(tester, const ValueKey('danger-blurb')), Danger.puzzle.blurb);

    await _tapKey(tester, const ValueKey('modifier-boss'));
    draft = draft.copyWith(boss: !initial.boss);
    expect(_score(tester), '${expected(draft)}');

    await _tapKey(tester, const ValueKey('modifier-dead-end'));
    draft = draft.copyWith(deadEnd: true);
    expect(_text(tester, const ValueKey('preview-rarity')), 'No top prize');
    expect(_text(tester, const ValueKey('preview-items')),
        '${band.minItems - 1}–${band.maxItems - 1} items');
    expect(_text(tester, const ValueKey('preview-gold')),
        formatGp(gen.previewLoot(draft).gold));

    expect(h.session.params, initial);
    expect(h.generated, isEmpty);
  });

  testWidgets('No combat needs Puzzle or Traps and turns Boss off',
      (tester) async {
    await _pump(tester);
    // Default danger is Horde.
    expect(_modifier(tester, 'no-combat').onChanged, isNull);
    expect(_modifier(tester, 'no-combat').note, '+1 · Puzzle or Traps only');
    await _tapKey(tester, const ValueKey('danger-mixed'));
    expect(_modifier(tester, 'no-combat').onChanged, isNull);

    await _tapKey(tester, const ValueKey('danger-puzzle'));
    expect(_modifier(tester, 'no-combat').onChanged, isNotNull);
    expect(_modifier(tester, 'boss').value, isTrue);

    await _tapKey(tester, const ValueKey('modifier-no-combat'));
    expect(_modifier(tester, 'no-combat').value, isTrue);
    expect(_modifier(tester, 'boss').value, isFalse);
    expect(_modifier(tester, 'boss').onChanged, isNull);
    expect(_modifier(tester, 'boss').note, 'Off while No combat is on');

    // Back to a fighting danger: No combat no longer applies, Boss returns.
    await _tapKey(tester, const ValueKey('danger-elite'));
    expect(_modifier(tester, 'no-combat').value, isFalse);
    expect(_modifier(tester, 'boss').value, isTrue);
  });

  testWidgets('Generate dungeon hands over the draft', (tester) async {
    final h = await _pump(tester);
    final initial = h.session.params;
    await _tapLabel(tester, 'Raise challenge rating');
    await _tapKey(tester, const ValueKey('danger-traps'));
    await tester.tap(find.text('Generate dungeon'));
    await tester.pump();
    expect(h.generated, [
      initial.copyWith(cr: initial.cr + 1, danger: Danger.traps),
    ]);
    expect(h.session.params, initial);
  });

  testWidgets('a new initial value resets the draft', (tester) async {
    final h = await _pump(tester, started: true);
    await _tapLabel(tester, 'Raise challenge rating');
    expect(_score(tester),
        '${h.session.generator.previewLoot(h.session.params).score + 1}');
    h.session.generate(h.session.params.copyWith(cr: 1));
    await tester.pumpAndSettle();
    expect(_score(tester),
        '${h.session.generator.previewLoot(h.session.params).score}');
    expect(h.session.params.cr, 1);
  });

  testWidgets('grid sheet edits width and height within 10-60', (tester) async {
    final h = await _pump(tester);
    final initial = h.session.params;
    expect(find.text('25 × 25 squares · 125 × 125 ft'), findsOneWidget);

    await _tapKey(tester, const ValueKey('grid-row'));
    expect(find.text('Grid'), findsWidgets);
    expect(find.text('1 square = 5 ft. Range 10–60.'), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-callout')), findsNothing);

    await tester.enterText(_field('grid-width'), '40');
    await tester.pump();
    await tester.enterText(_field('grid-height'), '30');
    await tester.pump();
    expect(find.text('40 × 30 squares · 200 × 150 ft'), findsOneWidget);

    // Out of range: ignored.
    await tester.enterText(_field('grid-width'), '9');
    await tester.pump();
    await tester.enterText(_field('grid-height'), '61');
    await tester.pump();
    expect(find.text('40 × 30 squares · 200 × 150 ft'), findsOneWidget);

    // Letters never get in.
    await tester.enterText(_field('grid-width'), '4x');
    await tester.pump();
    expect(
        tester.widget<EditableText>(_field('grid-width')).controller.text, '4');

    // Close the sheet: the draft keeps the grid, the session does not.
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.text('1 square = 5 ft. Range 10–60.'), findsNothing);
    expect(find.text('40 × 30 squares · 200 × 150 ft'), findsOneWidget);
    expect(h.session.params, initial);

    await tester.tap(find.text('Generate dungeon'));
    await tester.pump();
    expect(h.generated.single.gridWidth, 40);
    expect(h.generated.single.gridHeight, 30);
  });

  testWidgets('grid sheet warns about a crowded grid and fixes it',
      (tester) async {
    final h = await _pump(tester);
    final rooms = h.session.params.rooms;
    final n = suggestedGridSize(rooms);
    await _tapKey(tester, const ValueKey('grid-row'));

    await tester.enterText(_field('grid-width'), '10');
    await tester.pump();
    await tester.enterText(_field('grid-height'), '12');
    await tester.pump();
    // Once in the sheet, once under the Grid row behind it.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('grid-callout')),
            matching:
                find.text('$rooms rooms may not all fit on a 10×12 grid.')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('grid-row-callout')), findsOneWidget);

    await tester.tap(find.text('Use $n×$n'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-callout')), findsNothing);
    expect(find.byKey(const ValueKey('grid-row-callout')), findsNothing);
    expect(tester.widget<EditableText>(_field('grid-width')).controller.text,
        '$n');
    expect(tester.widget<EditableText>(_field('grid-height')).controller.text,
        '$n');
    expect(
        find.text('$n × $n squares · ${n * 5} × ${n * 5} ft'), findsOneWidget);
  });

  testWidgets('grid sheet rises above the keyboard', (tester) async {
    await _pump(tester);
    await _tapKey(tester, const ValueKey('grid-row'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final note = tester.getRect(find.text('1 square = 5 ft. Range 10–60.'));
    expect(note.bottom, lessThanOrEqualTo(800 - 320));
    expect(tester.getRect(find.byKey(const ValueKey('grid-height'))).top,
        greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('footer stays on screen while the body scrolls', (tester) async {
    await _pump(tester, size: const Size(360, 640));
    final footer = find.byKey(NewDungeonScreen.footerKey);
    final before = tester.getRect(footer);
    expect(before.bottom, lessThanOrEqualTo(640));

    final scrollable = find
        .descendant(
            of: find.byKey(NewDungeonScreen.bodyKey),
            matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));

    await tester.drag(
        find.byKey(NewDungeonScreen.bodyKey), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getRect(footer), before);
    expect(find.text('Generate dungeon').hitTestable(), findsOneWidget);
    // The Grid row (last in the body) ends above the footer.
    expect(tester.getRect(find.byKey(const ValueKey('grid-row'))).bottom,
        lessThanOrEqualTo(before.top));
  });

  testWidgets('footer clears the home indicator', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 34);
    await _pump(tester);
    final button =
        tester.getRect(find.byKey(const ValueKey('generate-dungeon')));
    expect(button.bottom, 800 - 34 - 18);
    expect(tester.getRect(find.text('New dungeon')).top, greaterThan(24));
  });

  for (final size in const [Size(360, 640), Size(320, 568)]) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      final h = await _pump(tester, started: true, size: size);
      expect(tester.takeException(), isNull);

      // Longest strings: Gargantuan, high CR, dead end.
      await _tapLabel(tester,
          SizePicker.semanticLabelFor(DungeonSize.gargantuan, h.session.rules));
      for (var i = 0; i < 25; i++) {
        await _tapLabel(tester, 'Raise challenge rating');
      }
      await _tapKey(tester, const ValueKey('danger-traps'));
      await _tapKey(tester, const ValueKey('modifier-no-combat'));
      expect(tester.takeException(), isNull);
      await _tapKey(tester, const ValueKey('modifier-dead-end'));
      await _tapKey(tester, const ValueKey('grid-row'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no overflow at text scale 1.3', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
  });
}
