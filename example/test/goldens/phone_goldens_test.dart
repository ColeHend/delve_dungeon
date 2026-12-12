@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// Pixel goldens of the four phone artboards, 390x844 at pixel ratio 1 with
// the bundled fonts, on the artboards' sample dungeon (seed 2237996292,
// Medium, CR 4, 5 rooms, Mixed, no modifiers). Compare them against
// Phone-Generate / Phone-Map / Phone-Loot / Phone-Room .dc.html.
//
// Recorded on Linux; font rasterisation differs on other hosts, so they are
// skipped there. Regenerate with:
//
//     flutter test --update-goldens test/goldens

const _artboard = DungeonParams(
  seed: 2237996292,
  size: DungeonSize.medium,
  cr: 4,
  rooms: 5,
  danger: Danger.mixed,
  boss: false,
);

const _frame = ValueKey('golden-frame');

Future<DungeonSession> _pump(WidgetTester tester,
    {required bool started}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession(params: _artboard, started: started);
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

  testWidgets('New dungeon (Phone-Generate)', skip: skip, (tester) async {
    await _pump(tester, started: false);
    expect(find.text('New dungeon'), findsOneWidget);
    await _expectGolden(tester, 'phone_new_dungeon.png');
  });

  testWidgets('map (Phone-Map)', skip: skip, (tester) async {
    await _pump(tester, started: true);
    expect(find.text('CR 4 · Medium · 5 rooms · Mixed'), findsOneWidget);
    await _expectGolden(tester, 'phone_map.png');
  });

  testWidgets('loot sheet (Phone-Loot)', skip: skip, (tester) async {
    await _pump(tester, started: true);
    await tester.tap(find.bySemanticsLabel('Open loot sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Loot'), findsWidgets);
    await _expectGolden(tester, 'phone_loot_sheet.png');
  });

  testWidgets('room sheet (Phone-Room)', skip: skip, (tester) async {
    final session = await _pump(tester, started: true);
    session.selectRoom(5);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('room-detail-5')), findsOneWidget);
    await _expectGolden(tester, 'phone_room_sheet.png');
  });

  // Phase 6: the same artboards at text scale 1.3. Nothing may be cut: a
  // long title wraps, controls grow from their artboard heights.
  group('text scale 1.3', () {
    testWidgets('New dungeon at 1.3x', skip: skip, (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, started: false);
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, 'phone_new_dungeon_1_3x.png');
    });

    testWidgets('map at 1.3x', skip: skip, (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, started: true);
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, 'phone_map_1_3x.png');
    });
  });
}
