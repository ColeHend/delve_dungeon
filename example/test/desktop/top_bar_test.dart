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
  VoidCallback? onExport,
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
    var rules = 0, exports = 0;
    await _pump(tester, onHouseRules: () => rules++, onExport: () => exports++);
    expect(find.byTooltip(kComingLaterTooltip), findsNothing);
    await tester.tap(find.text('House rules'));
    await tester.tap(find.text('Export'));
    expect(rules, 1);
    expect(exports, 1);
  });

  testWidgets('tools: Select pressed, the rest disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    expect(tester.getSemantics(_label('Select')),
        containsSemantics(isSelected: true, isEnabled: true));
    for (final t in DelveTool.values.where((t) => !t.enabled)) {
      expect(tester.getSemantics(_label(t.label)),
          containsSemantics(isSelected: false, isEnabled: false),
          reason: t.label);
    }
    expect(find.byTooltip('Select'), findsOneWidget);
    expect(find.byTooltip(ToolPalette.tooltipFor(DelveTool.erase)),
        findsOneWidget);
    expect(session.tool, DelveTool.select);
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
    await tester.tap(_label('Copy seed $seed'));
    await tester.pumpAndSettle();
    expect(copied, seed);
    expect(find.byTooltip('Copy seed'), findsOneWidget);

    session.generate();
    await tester.pumpAndSettle();
    expect(
        _label('Copy seed ${formatSeed(session.params.seed)}'), findsOneWidget);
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
