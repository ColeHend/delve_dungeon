@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../landing/landing_support.dart';

// Pixel goldens of the two landing artboards (Phone-Landing.dc.html at
// 390x844 and Landing.dc.html at 1440x940, pixel ratio 1, bundled fonts)
// with the three seeded entries of landing_support.dart on its fixed clock,
// so "Edited 2 h ago" never changes.
//
// Recorded on Linux; font rasterisation differs on other hosts, so they are
// skipped there. Regenerate with:
//
//     flutter test --update-goldens test/goldens/landing_goldens_test.dart

const _frame = ValueKey('golden-frame');

Future<void> _pump(WidgetTester tester, Size size) async {
  setWindow(tester, size);
  final store = await storeWith(Saved.all);
  final library = await loadLibrary(tester, store);
  await tester.pumpWidget(RepaintBoundary(
      key: _frame,
      child: DelveDemo(library: library, prefs: DelvePrefs(store))));
  await tester.pumpAndSettle();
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

  testWidgets('phone landing (Phone-Landing)', skip: skip, (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.text('Open share code'), findsOneWidget);
    await _expectGolden(tester, 'phone_landing.png');
  });

  testWidgets('desktop landing (Landing)', skip: skip, (tester) async {
    await _pump(tester, const Size(1440, 940));
    expect(find.text('Open share code'), findsOneWidget);
    await _expectGolden(tester, 'desktop_landing_1440x940.png');
  });
}
