import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/generator_panel.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

// Phase 3 acceptance: the desktop editor (Main.dc.html) through DelveDemo.
//
// * 1280x720 (the Linux template's window): the full scripted flow.
// * 1024x768: the inspector sits under the map in the map column; both
//   columns scroll and nothing overflows.
// * 1440x940 (the artboard): three columns that scroll independently.
// * Keyboard: Ctrl+Z / Ctrl+Shift+Z / Ctrl+Y undo and redo the parameters,
//   except inside a text field, which keeps its own text undo; Cmd on
//   macOS; Tab visits the top bar, the settings, the map, the inspector.

Future<DungeonSession> _pump(WidgetTester tester, Size size,
    {DungeonSession? session}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = session ?? DungeonSession();
  addTearDown(s.dispose);
  await tester.pumpWidget(DelveDemo(session: s));
  await tester.pumpAndSettle();
  expect(find.byType(EditorScreen), findsOneWidget);
  return s;
}

ScrollPosition _position(WidgetTester tester, Key key) => tester
    .state<ScrollableState>(find
        .descendant(of: find.byKey(key), matching: find.byType(Scrollable))
        .first)
    .position;

/// Scrolls the mouse wheel by [dy] over [key]'s scroll view.
Future<void> _wheel(WidgetTester tester, Key key, double dy) async {
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  final at = tester.getCenter(find.byKey(key));
  await tester.sendEventToBinding(pointer.hover(at));
  await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
  await tester.pumpAndSettle();
}

/// Presses [key] with Control (or Meta when [meta]) and optionally Shift.
Future<void> _chord(WidgetTester tester, LogicalKeyboardKey key,
    {bool shift = false, bool meta = false}) async {
  final modifier =
      meta ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
  await tester.sendKeyDownEvent(modifier);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('the full desktop flow at 1280x720', (tester) async {
    await _pump(tester, const Size(1280, 720));
    expect(find.byKey(EditorScreen.inspectorScrollKey), findsOneWidget);
    await exerciseDesktopFlow(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1024x768: the inspector under the map, both columns scroll',
      (tester) async {
    final session = await _pump(tester, const Size(1024, 768));
    expect(find.byKey(EditorScreen.inspectorScrollKey), findsNothing);

    final panel = tester.getRect(find.byKey(EditorScreen.panelScrollKey));
    final main = tester.getRect(find.byKey(EditorScreen.mainScrollKey));
    expect(panel.width, EditorScreen.panelWidth - 1); // less the border
    expect(main.left, EditorScreen.panelWidth);
    expect(main.right, 1024);

    // The inspector is in the map column, under the map pane, full width.
    final pane = tester.getRect(find.byType(MapPane));
    final inspector =
        tester.getRect(find.byKey(EditorScreen.inspectorBlockKey));
    expect(inspector.top, pane.bottom);
    expect(inspector.left, main.left);
    expect(inspector.width, main.width);
    expect(
        find.descendant(
            of: find.byKey(EditorScreen.mainScrollKey),
            matching: find.byType(Inspector)),
        findsOneWidget);

    // Both columns scroll, each on its own.
    final panelPos = _position(tester, EditorScreen.panelScrollKey);
    final mainPos = _position(tester, EditorScreen.mainScrollKey);
    expect(panelPos.maxScrollExtent, greaterThan(0));
    expect(mainPos.maxScrollExtent, greaterThan(0));
    await _wheel(tester, EditorScreen.mainScrollKey, 2000);
    expect(mainPos.pixels, mainPos.maxScrollExtent);
    expect(panelPos.pixels, 0);
    expect(find.text('Loot'), findsWidgets);
    expect(
        tester.getRect(find.byType(LootPanel)).bottom, lessThanOrEqualTo(768));
    await _wheel(tester, EditorScreen.panelScrollKey, 2000);
    expect(panelPos.pixels, panelPos.maxScrollExtent);
    expect(mainPos.pixels, mainPos.maxScrollExtent);

    // A room picked on the map opens in the inspector below it.
    await _wheel(tester, EditorScreen.mainScrollKey, -4000);
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 3, ')).first);
    await tester.pumpAndSettle();
    expect(session.inspectorTab, InspectorTab.rooms);
    expect(find.byKey(const ValueKey('room-detail-3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1440x940: three columns that scroll independently',
      (tester) async {
    final session = await _pump(tester, const Size(1440, 940));
    final panel = tester.getRect(find.byKey(EditorScreen.panelScrollKey));
    final main = tester.getRect(find.byKey(EditorScreen.mainScrollKey));
    final inspector =
        tester.getRect(find.byKey(EditorScreen.inspectorScrollKey));
    final bar = tester.getRect(find.byType(EditorTopBar));
    expect(panel.left, 0);
    expect(main.left, EditorScreen.panelWidth);
    expect(main.right, 1440 - EditorScreen.inspectorWidth);
    expect(inspector.right, 1440);
    expect(inspector.width, EditorScreen.inspectorWidth - 1);
    for (final column in [panel, main, inspector]) {
      expect(column.top, bar.bottom);
      expect(column.bottom, 940);
    }

    // Give every column something to scroll: a crowded grid adds the
    // callout to the settings, 150 % zoom grows the map, and a Gargantuan
    // hoard lengthens the loot list.
    session.apply(session.params.copyWith(
        size: DungeonSize.gargantuan,
        rooms: 20,
        gridWidth: 20,
        gridHeight: 20));
    session
      ..zoomIn()
      ..zoomIn();
    await tester.pumpAndSettle();
    expect(find.byKey(GeneratorPanel.crowdedCalloutKey), findsOneWidget);
    final positions = {
      for (final key in [
        EditorScreen.panelScrollKey,
        EditorScreen.mainScrollKey,
        EditorScreen.inspectorScrollKey,
      ])
        key: _position(tester, key),
    };
    positions.forEach((key, p) {
      expect(p.maxScrollExtent, greaterThan(0), reason: '$key');
      expect(p.pixels, 0);
    });

    for (final key in positions.keys) {
      await _wheel(tester, key, 60);
      for (final entry in positions.entries) {
        expect(entry.value.pixels, entry.key == key ? 60 : 0,
            reason: 'scrolling $key');
      }
      await _wheel(tester, key, -60);
    }
    expect(tester.takeException(), isNull);
  });

  group('keyboard', () {
    testWidgets('Ctrl+Z, Ctrl+Shift+Z and Ctrl+Y undo and redo the settings',
        (tester) async {
      final session = await _pump(tester, const Size(1280, 800));
      final start = session.params;
      await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
      await tester.pumpAndSettle();
      final raised = session.params;
      expect(raised.cr, start.cr + 1);

      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(session.params, start);
      await _chord(tester, LogicalKeyboardKey.keyZ, shift: true);
      expect(session.params, raised);
      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(session.params, start);
      await _chord(tester, LogicalKeyboardKey.keyY);
      expect(session.params, raised);
      expect(
          find.text('CR ${raised.cr} · Large · 8 rooms · Horde · '
              '25×25 (125×125 ft)'),
          findsOneWidget);

      // Nothing to redo: the keys do nothing.
      await _chord(tester, LogicalKeyboardKey.keyY);
      expect(session.params, raised);
    });

    testWidgets('Cmd+Z and Cmd+Shift+Z on macOS', (tester) async {
      final session = await _pump(tester, const Size(1280, 800));
      final start = session.params;
      await tester.tap(find.bySemanticsLabel('More rooms'));
      await tester.pumpAndSettle();
      final more = session.params;
      await _chord(tester, LogicalKeyboardKey.keyZ, meta: true);
      expect(session.params, start);
      await _chord(tester, LogicalKeyboardKey.keyZ, meta: true, shift: true);
      expect(session.params, more);
      // Control works there too.
      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(session.params, start);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('Ctrl+Z in the DM notes undoes the text only', (tester) async {
      final session = await _pump(tester, const Size(1280, 800));
      await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
      await tester.pumpAndSettle();
      final params = session.params;
      expect(session.canUndo, isTrue);
      session.selectRoom(8, openRoomsTab: true);
      await tester.pumpAndSettle();

      final notes = find.bySemanticsLabel(RegExp(r'^DM notes'));
      await tester.ensureVisible(notes);
      await tester.pumpAndSettle();
      await tester.tap(notes);
      await tester.enterText(notes, 'Ogre');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(notes, 'Ogre den');
      await tester.pump(const Duration(seconds: 1));
      expect(session.notes[8], 'Ogre den');

      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(_fieldText(tester, notes), 'Ogre');
      expect(session.notes[8], 'Ogre');
      expect(session.params, params, reason: 'the settings are not undone');
      expect(session.canRedo, isFalse);

      await _chord(tester, LogicalKeyboardKey.keyZ, shift: true);
      expect(_fieldText(tester, notes), 'Ogre den');
      expect(session.params, params);

      // Leaving the field gives the keys back to the editor.
      tester.binding.focusManager.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(session.params.cr, params.cr - 1);
    });

    testWidgets('Ctrl+Z in a grid field undoes the text, not the history',
        (tester) async {
      final session = await _pump(tester, const Size(1280, 800));
      final field = find.byKey(GeneratorPanel.gridWidthKey);
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.enterText(field, '30');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(field, '31');
      await tester.pump(const Duration(seconds: 1));
      expect(session.params.gridWidth, 31);

      await _chord(tester, LogicalKeyboardKey.keyZ);
      expect(_fieldText(tester, field), '30');
      // A text edit, applied like typing: new history, nothing to redo.
      expect(session.params.gridWidth, 30);
      expect(session.canRedo, isFalse);
    });

    testWidgets('Tab visits the top bar, settings, map, then inspector',
        (tester) async {
      await _pump(tester, const Size(1440, 940));
      int column() {
        final context = FocusManager.instance.primaryFocus!.context!;
        bool inside<T extends Widget>() =>
            context.widget is T ||
            context.findAncestorWidgetOfExactType<T>() != null;
        if (inside<EditorTopBar>()) return 0;
        if (inside<GeneratorPanel>()) return 1;
        if (inside<MapPane>()) return 2;
        if (inside<Inspector>()) return 3;
        return -1;
      }

      final seen = <int>[];
      for (var i = 0; i < 300; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final c = column();
        if (seen.isNotEmpty && c < seen.last) break; // wrapped around
        if (seen.isEmpty || seen.last != c) seen.add(c);
      }
      expect(seen, [0, 1, 2, 3]);
    });
  });

  testWidgets('1440x940: the artboard state fits every column', (tester) async {
    final s = await _pump(tester, const Size(1440, 940));
    s.selectRoom(8);
    await tester.pumpAndSettle();
    // Main.dc.html fits in 940: the map style picker shares the legend's
    // last line instead of taking one of its own.
    expect(_position(tester, EditorScreen.mainScrollKey).maxScrollExtent, 0);
    expect(
        _position(tester, EditorScreen.inspectorScrollKey).maxScrollExtent, 0);
    expect(_position(tester, EditorScreen.panelScrollKey).maxScrollExtent, 0);
  });

  testWidgets('text scale 1.3: stepper labels and values are not clipped',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final s = await _pump(tester, const Size(1280, 800));
    final label = find.text('Challenge rating');
    expect(label, findsOneWidget);
    // The label wraps rather than being cut, and its row grows to hold it.
    final para = tester.renderObject<RenderParagraph>(label);
    expect(para.didExceedMaxLines, isFalse);
    expect(para.getMaxIntrinsicHeight(para.size.width),
        lessThanOrEqualTo(para.size.height + 0.5));
    // The value box grows with the number.
    final value = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.byKey(const ValueKey('stepper-cr')),
        matching: find.text('${s.params.cr}')));
    expect(value.getMaxIntrinsicHeight(double.infinity),
        lessThanOrEqualTo(value.size.height + 0.5));
    expect(tester.takeException(), isNull);
  });
}
