import 'dart:ui' as ui;

import 'package:delve_dungeon/src/ui/delve_icons.dart';
import 'package:delve_dungeon/src/ui/delve_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fonts.dart';

void main() {
  setUpAll(loadBundledFonts);

  test('every icon paints on a canvas', () {
    for (final icon in DelveIcons.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      DelveIconPainter(icon, color: DelveColors.primary)
          .paint(canvas, const Size.square(20));
      expect(recorder.endRecording(), isNotNull, reason: icon.name);
    }
  });

  testWidgets('every icon builds at its default and ambient size',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: delveTheme(),
      home: Scaffold(
        body: IconTheme(
          data: const IconThemeData(size: 18, color: DelveColors.muted),
          child: Wrap(children: [
            for (final icon in DelveIcons.values)
              DelveIcon(icon, key: ValueKey(icon)),
            const DelveIcon(DelveIcons.dice, size: 15, key: ValueKey('15')),
          ]),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final icon in DelveIcons.values) {
      expect(tester.getSize(find.byKey(ValueKey(icon))),
          Size.square(icon == DelveIcons.logo ? 28 : 18),
          reason: icon.name);
    }
    expect(tester.getSize(find.byKey(const ValueKey('15'))),
        const Size.square(15));
  });

  test('path parser follows the SVG commands', () {
    // Implicit lineto after a relative moveto pair: chevron right.
    expect(
        delveIconPathBounds('M8 5l5 5-5 5'), const Rect.fromLTRB(8, 5, 13, 15));
    // H / V / z: the Draw room square.
    expect(delveIconPathBounds('M4 4h12v12H4z'),
        const Rect.fromLTRB(4, 4, 16, 16));
    // The undo arc a4 4 0 0 1 0 8 bulges right to x = 16.
    final undo =
        delveIconPathBounds('M7 5L3.5 8.5 7 12M3.5 8.5H12a4 4 0 0 1 0 8h-2');
    expect(undo.right, closeTo(16, 0.01));
    expect(undo.bottom, closeTo(16.5, 0.01));
    // The redo arc a4 4 0 0 0 0 8 bulges left to x = 4.
    final redo =
        delveIconPathBounds('M13 5l3.5 3.5L13 12M16.5 8.5H8a4 4 0 0 0 0 8h2');
    expect(redo.left, closeTo(4, 0.01));
    // The landing's pencil: a leading-dot relative lineto (l.9-3.6).
    final pencil = delveIconPathBounds(
        'M4 16l.9-3.6L13 4.3 15.7 7l-8.1 8.1zM11.3 6l2.7 2.7');
    expect(pencil.left, closeTo(4, 0.01));
    expect(pencil.top, closeTo(4.3, 0.01));
    expect(pencil.right, closeTo(15.7, 0.01));
    expect(pencil.bottom, closeTo(16, 0.01));
    // The landing's bin: lid, handle (V then h then v) and body.
    final trash = delveIconPathBounds(
        'M3.5 5.5h13M8 5.5V3.8h4v1.7M5.3 5.5l.8 10.7h7.8l.8-10.7'
        'M8.4 8.6v4.8M11.6 8.6v4.8');
    expect(trash.left, closeTo(3.5, 0.01));
    expect(trash.top, closeTo(3.8, 0.01));
    expect(trash.right, closeTo(16.5, 0.01));
    expect(trash.bottom, closeTo(16.2, 0.01));
    // The logo arch a5 5 0 0 1 10 0 rises to y = 8.
    expect(
        delveIconPathBounds('M9 21v-8a5 5 0 0 1 10 0v8').top, closeTo(8, 0.01));
  });
}
