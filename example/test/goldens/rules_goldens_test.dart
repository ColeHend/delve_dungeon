@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// Pixel goldens of the House rules page (Rules.dc.html, the 1440x1600
// artboard) at pixel ratio 1 with the bundled fonts: default rules, and a
// session on CR 4, Medium, 5 rooms, no modifiers, so the "Check a dungeon"
// aside reads as the artboard's line 158. 390x844 is the phone layout
// (no artboard; built from the phone kit).
//
// Recorded on Linux; font rasterisation differs on other hosts, so they are
// skipped there. Regenerate with:
//
//     flutter test --update-goldens test/goldens

const _frame = ValueKey('golden-frame');

const _artboardParams = DungeonParams(
  cr: 4,
  size: DungeonSize.medium,
  rooms: 5,
  boss: false,
);

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession(params: _artboardParams, started: true);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    RepaintBoundary(key: _frame, child: DelveDemo(session: session)),
  );
  await tester.pumpAndSettle();
  openHouseRules(tester.element(find.byType(Navigator).first));
  await tester.pumpAndSettle();
  expect(find.byType(HouseRulesScreen), findsOneWidget);
}

/// Matches the frame against [name] with real (blurred) shadows (see
/// desktop_goldens_test.dart).
Future<void> _expectGolden(WidgetTester tester, String name) async {
  debugDisableShadows = false;
  try {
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

  testWidgets('House rules at 1440x1600 (Rules)', skip: skip, (tester) async {
    await _pump(tester, const Size(1440, 1600));
    expect(find.text('CR 4 + 5 rooms = 9'), findsOneWidget);
    expect(find.text('9 is in 9–14, so Uncommon'), findsOneWidget);
    expect(find.text('CR 1–4 allows up to Rare, not reached'), findsOneWidget);
    expect(find.text('Medium rolls 3–5: 1 Uncommon, the rest Common'),
        findsOneWidget);
    expect(find.text('4 × 5 × 25 = 500 gp'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'rules_1440x1600.png');
  });

  testWidgets('House rules at 390x844 (phone)', skip: skip, (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.byKey(HouseRulesScreen.footerKey), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'rules_390x844.png');
  });
}
