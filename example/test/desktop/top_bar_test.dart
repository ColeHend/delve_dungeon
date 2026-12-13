import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

Future<DungeonSession> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  VoidCallback? onHouseRules,
  ExportMenuActions? onExport,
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
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EditorTopBar(onHouseRules: onHouseRules, onExport: onExport),
            const Expanded(child: SizedBox()),
          ],
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return session;
}

Finder _label(String label) => find.bySemanticsLabel(label);

ExportMenuActions _recording(List<String> calls) => ExportMenuActions(
      onCopyShareCode: () => calls.add('copy'),
      onSaveMapPng: () => calls.add('save'),
      onPasteShareCode: () => calls.add('paste'),
    );

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('shows the brand, nav tabs and disabled later-build controls',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(find.text('Delve'), findsOneWidget);
    expect(find.text('Dungeons'), findsOneWidget);
    expect(find.text('House rules'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(tester.getSemantics(_label('Dungeons')),
        containsSemantics(isSelected: true));
    expect(
        tester.getSemantics(_label('House rules')),
        containsSemantics(
            isButton: true, hasEnabledState: true, isEnabled: false));
    expect(tester.getSemantics(find.bySemanticsLabel('Export')),
        containsSemantics(isButton: true, isEnabled: false));
    expect(find.byTooltip(kComingLaterTooltip), findsNWidgets(2));
    semantics.dispose();
  });

  testWidgets('House rules and Export are live once given callbacks',
      (tester) async {
    var rules = 0;
    final calls = <String>[];
    await _pump(tester,
        onHouseRules: () => rules++, onExport: _recording(calls));
    expect(find.byTooltip(kComingLaterTooltip), findsNothing);
    await tester.tap(find.text('House rules'));
    expect(rules, 1);
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Copy share code'), findsOneWidget);
  });

  testWidgets('RulesTopBar: House rules current, Dungeons leaves',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1440, 940);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var left = 0;
    await tester.pumpWidget(MaterialApp(
      theme: delveTheme(density: DelveDensity.desktop),
      home: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [RulesTopBar(onDungeons: () => left++)],
        ),
      ),
    ));
    expect(find.text('Delve'), findsOneWidget);
    expect(tester.getSemantics(_label('House rules')),
        isSemantics(isSelected: true));
    expect(tester.getSemantics(_label('Dungeons')),
        isSemantics(isButton: true, isEnabled: true, isSelected: false));
    expect(find.text('Export'), findsNothing);
    expect(find.byTooltip(kComingLaterTooltip), findsNothing);
    // Rules.dc.html line 27: 10 + 36 px tabs + 10 + 1 px border.
    expect(tester.getSize(find.byType(RulesTopBar)).height, 57);
    expect(tester.getTopLeft(find.text('Dungeons')).dx,
        greaterThan(tester.getTopRight(find.text('Delve')).dx + 24));
    await tester.tap(find.text('Dungeons'));
    expect(left, 1);
    await tester.tap(find.text('House rules'));
    expect(left, 1);
    semantics.dispose();
  });

  testWidgets('Export menu: each item runs once and closes the menu',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final calls = <String>[];
    await _pump(tester, onExport: _recording(calls));
    expect(find.text('Copy share code'), findsNothing);

    for (final (label, call) in const [
      ('Copy share code', 'copy'),
      ('Save map PNG', 'save'),
      ('Paste share code', 'paste'),
    ]) {
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(find.text('Copy share code'), findsOneWidget);
      expect(find.text('Save map PNG'), findsOneWidget);
      expect(find.text('Paste share code'), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(calls.last, call);
      expect(find.text('Copy share code'), findsNothing, reason: label);
    }
    expect(calls, ['copy', 'save', 'paste']);

    // Clicking Export again closes an open menu.
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Copy share code'), findsNothing);
    semantics.dispose();
  });

  testWidgets('Export menu is kit-styled, under the button', (tester) async {
    await _pump(tester, onExport: _recording([]));
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    final button = tester.getRect(find
        .ancestor(
            of: find.text('Export'), matching: find.byType(DelveRaisedButton))
        .first);
    final copy = tester.getRect(find.byKey(ExportMenu.copyKey));
    expect(copy.height, 36);
    expect(copy.top, greaterThan(button.bottom));
    expect(copy.top, lessThan(button.bottom + 20));
    final text = tester.widget<Text>(find.text('Copy share code'));
    final style =
        DefaultTextStyle.of(tester.element(find.text('Copy share code')))
            .style
            .merge(text.style);
    expect(style.fontSize, 13);
    expect(style.fontWeight, FontWeight.w600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Export menu: keyboard opens, moves, activates; Escape closes',
      (tester) async {
    final calls = <String>[];
    await _pump(tester, onExport: _recording(calls));

    // Tab to Export (past the tabs, tools and Undo / Redo, seed chip).
    Future<void> focusExport() async {
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null &&
            find
                .descendant(
                    of: find.byWidget(focused.widget),
                    matching: find.text('Export'))
                .evaluate()
                .isNotEmpty) {
          return;
        }
      }
      fail('Export never took focus');
    }

    await focusExport();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Copy share code'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Copy share code'), findsNothing);
    expect(calls, isEmpty);

    // Open again: the first row has focus, arrow down to Save map PNG.
    await focusExport();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, ['save']);
    expect(find.text('Copy share code'), findsNothing);
  });

  // Phase 5: the desktop tools are live (Main-Edit-Details.dc.html), so
  // this replaces "Select pressed, the rest disabled".
  testWidgets('tools: all seven enabled, Select pressed, hotkey tooltips',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    expect(tester.getSemantics(_label('Select')),
        containsSemantics(isSelected: true, isEnabled: true));
    for (final t in DelveTool.values) {
      expect(tester.getSemantics(_label(t.label)),
          containsSemantics(isSelected: t == DelveTool.select, isEnabled: true),
          reason: t.label);
      expect(find.byTooltip('${t.label} (${t.hotkey})'), findsOneWidget,
          reason: t.label);
    }
    expect(session.tool, DelveTool.select);
    await tester.tap(_label('Draw room'));
    await tester.pumpAndSettle();
    expect(session.tool, DelveTool.drawRoom);
    expect(tester.getSemantics(_label('Draw room')),
        containsSemantics(isSelected: true));
    semantics.dispose();
  });

  testWidgets('Undo and Redo follow the session history', (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    expect(tester.getSemantics(_label('Undo')),
        containsSemantics(isEnabled: false));
    expect(tester.getSemantics(_label('Redo')),
        containsSemantics(isEnabled: false));
    expect(find.byTooltip('Undo'), findsOneWidget);
    expect(find.byTooltip('Redo'), findsOneWidget);

    final before = session.params;
    session.apply(before.copyWith(cr: 9));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(_label('Undo')),
        containsSemantics(isEnabled: true));
    expect(tester.getSemantics(_label('Redo')),
        containsSemantics(isEnabled: false));

    await tester.tap(_label('Undo'));
    await tester.pumpAndSettle();
    expect(session.params, before);
    expect(tester.getSemantics(_label('Redo')),
        containsSemantics(isEnabled: true));

    await tester.tap(_label('Redo'));
    await tester.pumpAndSettle();
    expect(session.params.cr, 9);
    semantics.dispose();
  });

  testWidgets('seed chip copies formatSeed', (tester) async {
    final session = await _pump(tester);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final seed = formatSeed(session.params.seed);
    await tester.tap(_label(SeedChip.semanticLabelFor(session.params.seed)));
    await tester.pumpAndSettle();
    expect(copied, seed);
    expect(find.byTooltip('Copy seed'), findsOneWidget);

    session.generate();
    await tester.pumpAndSettle();
    expect(
        _label(SeedChip.semanticLabelFor(session.params.seed)), findsOneWidget);
  });

  testWidgets('one line at 1440, wraps without overflow at 840',
      (tester) async {
    await _pump(tester, size: const Size(1440, 940));
    expect(tester.takeException(), isNull);
    final wide = tester.getSize(find.byType(EditorTopBar)).height;
    // 10 + 42 (tool group) + 10 + 1 px border.
    expect(wide, moreOrLessEquals(63, epsilon: 1));
    // Seed chip sits on the first line, right-aligned before Export.
    expect(tester.getTopRight(find.text('Export')).dx, greaterThan(1300));

    await _pump(tester, size: const Size(840, 700));
    expect(tester.takeException(), isNull);
    final narrow = tester.getSize(find.byType(EditorTopBar)).height;
    expect(narrow, greaterThan(wide + 30));
    final bar = tester.getRect(find.byType(EditorTopBar));
    for (final f in [
      find.text('Delve'),
      find.text('House rules'),
      _label('Erase'),
      _label('Redo'),
      find.text('Export'),
    ]) {
      final r = tester.getRect(f);
      expect(bar.contains(r.topLeft) && bar.contains(r.bottomRight), isTrue,
          reason: '$f at $r is outside $bar');
    }
    // The tool group is pushed to the right edge of its line.
    expect(tester.getRect(_label('Redo')).right,
        moreOrLessEquals(840 - 20 - 4, epsilon: 2));
  });
}
