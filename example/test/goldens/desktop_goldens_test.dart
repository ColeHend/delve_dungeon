@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// Pixel goldens of the desktop editor (Main.dc.html, the 1440x940
// artboard) at pixel ratio 1 with the bundled fonts, on the artboard's
// defaults (its DEF: the default DungeonParams, room 8 selected, Loot tab).
// 1440x940 is the artboard; 1280x720 is the Linux template's window, the
// narrowest three-column layout; 1024x768 shows the inspector under the
// map.
//
// Recorded on Linux; font rasterisation differs on other hosts, so they are
// skipped there. Regenerate with:
//
//     flutter test --update-goldens test/goldens

const _frame = ValueKey('golden-frame');

Future<DungeonSession> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession(started: true)..selectRoom(8);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    RepaintBoundary(key: _frame, child: DelveDemo(session: session)),
  );
  await tester.pumpAndSettle();
  return session;
}

/// Matches the frame against [name] with real (blurred) shadows: widget
/// tests draw every BoxShadow as a hard-edged block unless
/// [debugDisableShadows] is off, which must be restored before the test
/// ends.
Future<void> _expectGolden(WidgetTester tester, String name) async {
  debugDisableShadows = false;
  try {
    // Repaint everything with the shadows on.
    _markAllNeedsPaint(tester.binding.rootElement!);
    await tester.pump();
    await expectLater(find.byKey(_frame), matchesGoldenFile(name));
  } finally {
    debugDisableShadows = true;
    _markAllNeedsPaint(tester.binding.rootElement!);
    await tester.pump();
  }
}

void _markAllNeedsPaint(Element root) {
  void visit(Element e) {
    e.renderObject?.markNeedsPaint();
    e.visitChildren(visit);
  }

  visit(root);
}

void main() {
  setUpAll(loadBundledFonts);
  setUp(() => EditableText.debugDeterministicCursor = true);
  tearDown(() => EditableText.debugDeterministicCursor = false);

  final skip = !Platform.isLinux;

  for (final (size, name) in const [
    (Size(1440, 940), 'desktop_1440x940.png'),
    (Size(1280, 720), 'desktop_1280x720.png'),
    (Size(1024, 768), 'desktop_1024x768.png'),
  ]) {
    testWidgets(
        'desktop editor at ${size.width.toInt()}x'
        '${size.height.toInt()} (Main)',
        skip: skip, (tester) async {
      final session = await _pump(tester, size);
      expect(find.byType(EditorScreen), findsOneWidget);
      expect(session.selectedRoom, 8);
      expect(session.inspectorTab, InspectorTab.loot);
      expect(find.text('CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, name);
    });
  }

  // Phase 6: the editor at text scale 1.3 in a 1280x800 window. Nothing
  // may be cut: stepper labels wrap, controls grow from their artboard
  // heights.
  testWidgets('desktop editor at 1280x800, text scale 1.3', skip: skip,
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, const Size(1280, 800));
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'desktop_1280x800_1_3x.png');
  });
}
