@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/edit_support.dart';
import '../support/fonts.dart';

// Golden images of the floors and editing marks: the stairs glyphs (in, up
// and down, at desktop and phone sizes, in every map style) with the
// multi-floor legend, and the map editor's overlay (Map.dc.html `ghost`,
// `hover-edge`, `path`, `handles`; Main-Edit-Details.dc.html). Linux only.
// Refresh with `flutter test --tags golden --update-goldens` and check
// every PNG by eye.

const _cell = 24.0;

/// Paints the three stairs glyphs on paper squares the way the map does at
/// [cell] px squares.
class _StairsSwatches extends CustomPainter {
  _StairsSwatches(this.palette, this.cell);

  final MapPalette palette;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = cell >= 18 ? 3.0 : 2.0;
    final step = cell >= 18 ? 5.0 : 4.0;
    final badge = MapGlyphs.stairsBadgeSize(cell);
    for (var i = 0; i < 3; i++) {
      final square = Rect.fromLTWH(i * (cell + 8), 0, cell, cell);
      canvas.drawRect(square, Paint()..color = palette.paper);
      final box = square.deflate(inset);
      switch (i) {
        case 0:
          MapGlyphs.stairs(canvas, box, palette, step: step);
        case 1:
          MapGlyphs.stairsUp(canvas, box, palette, step: step, badge: badge);
        case 2:
          MapGlyphs.stairsDown(canvas, box, palette, step: step, badge: badge);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StairsSwatches old) => false;
}

Widget _frame(Size size, Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: delveTheme(density: DelveDensity.desktop),
      home: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: const ValueKey('golden'),
          child: SizedBox.fromSize(
            size: size,
            child: ColoredBox(
              color: DelveColors.background,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Align(alignment: Alignment.topLeft, child: child),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  setUpAll(loadBundledFonts);
  final skip = !Platform.isLinux;

  testWidgets('stairs glyphs and the multi-floor legend', (tester) async {
    const surface = Size(760, 210);
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_frame(
      surface,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 24, runSpacing: 12, children: [
            for (final palette in MapPalette.all)
              for (final cell in [24.0, 14.0])
                CustomPaint(
                  size: Size(3 * cell + 16, cell),
                  painter: _StairsSwatches(palette, cell),
                ),
          ]),
          const SizedBox(height: 16),
          for (final palette in [MapPalette.classicBlue, MapPalette.night])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MapLegend(
                palette: palette,
                showDmNote: false,
                entries: MapLegend.entriesFor(
                    baseFloor(stairsDown: const GridPoint(13, 4)),
                    floorIndex: 1,
                    floorCount: 3),
              ),
            ),
        ],
      ),
    ));
    await tester.pump();
    await expectLater(find.byKey(const ValueKey('golden')),
        matchesGoldenFile('stairs_glyphs.png'));
  }, skip: skip);

  group('editor overlay', () {
    const surface = Size(512, 512);

    Future<Offset> pump(WidgetTester tester, DelveTool tool,
        {MapSelection? selection, int floorIndex = 0}) async {
      tester.view.physicalSize = surface;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_frame(
        surface,
        DungeonMapEditor(
          layout: baseFloor(stairsDown: const GridPoint(13, 4)),
          tool: tool,
          selection: selection,
          floorIndex: floorIndex,
          floorCount: 2,
          cellSize: _cell,
          onEdit: (_) {},
          onSelect: (_) {},
        ),
      ));
      await tester.pump();
      return tester.getTopLeft(find.byType(DungeonMapEditor));
    }

    Offset at(Offset origin, double x, double y) =>
        origin + Offset(x * _cell, y * _cell);

    Future<void> expectGolden(WidgetTester tester, String name) => expectLater(
        find.byKey(const ValueKey('golden')),
        matchesGoldenFile('editor_overlay_$name.png'));

    testWidgets('draw room ghost', (tester) async {
      final o = await pump(tester, DelveTool.drawRoom);
      final g = await tester.startGesture(at(o, 7.5, 8.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(at(o, 10.5, 10.5));
      await tester.pump();
      await expectGolden(tester, 'ghost');
      await g.cancel();
    }, skip: skip);

    testWidgets('invalid ghost', (tester) async {
      final o = await pump(tester, DelveTool.drawRoom);
      final g = await tester.startGesture(at(o, 8.5, 6.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(at(o, 12.5, 4.5));
      await tester.pump();
      await expectGolden(tester, 'invalid');
      await g.cancel();
    }, skip: skip);

    testWidgets('corridor path', (tester) async {
      final o = await pump(tester, DelveTool.drawCorridor);
      final g = await tester.startGesture(at(o, 8.5, 8.5),
          kind: PointerDeviceKind.mouse);
      await g.moveTo(at(o, 13.5, 11.5));
      await tester.pump();
      await expectGolden(tester, 'path');
      await g.cancel();
    }, skip: skip);

    testWidgets('door hover', (tester) async {
      final o = await pump(tester, DelveTool.placeDoor);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at(o, 10, 10));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(at(o, 6.15, 3.5));
      await tester.pump();
      await expectGolden(tester, 'door_hover');
    }, skip: skip);

    testWidgets('erase hover', (tester) async {
      final o = await pump(tester, DelveTool.erase);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at(o, 10, 10));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(at(o, 4.5, 11.5));
      await tester.pump();
      await expectGolden(tester, 'erase');
    }, skip: skip);

    testWidgets('handles on the selected room, deeper floor stairs',
        (tester) async {
      await pump(tester, DelveTool.select,
          selection: const RoomSelection(2), floorIndex: 1);
      await expectGolden(tester, 'handles');
    }, skip: skip);

    testWidgets('selected door outline', (tester) async {
      await pump(tester, DelveTool.select,
          selection: const OpeningSelection(0, GridEdge(12, 3, true)));
      await expectGolden(tester, 'door_selected');
    }, skip: skip);
  });
}
