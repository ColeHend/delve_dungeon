import 'dart:ui' as ui;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/edit_support.dart';
import 'support/fonts.dart';

// Floors in the map widgets: stairs glyphs, the legend's entries, the
// map's label, the PNG export, and the tool palette's new tool and
// options.

void main() {
  setUpAll(loadBundledFonts);

  group('legend entries', () {
    test('one floor keeps the six classic marks', () {
      final l = baseFloor();
      expect(MapLegend.entriesFor(l), MapLegend.defaultEntries);
      expect(MapLegend.defaultEntries.map((e) => e.label), [
        'Door',
        'Locked',
        'Secret door',
        'Trap',
        'Stairs in',
        'Loot, colored by rarity',
      ]);
    });

    test('the top floor of several: Stairs in, then Stairs down', () {
      final l = baseFloor(stairsDown: const GridPoint(13, 4));
      expect(
          MapLegend.entriesFor(l, floorIndex: 0, floorCount: 3)
              .map((e) => e.label),
          [
            'Door',
            'Locked',
            'Secret door',
            'Trap',
            'Stairs in',
            'Stairs down',
            'Loot, colored by rarity',
          ]);
    });

    test('deeper floors: Stairs up, and Stairs down only when there', () {
      final mid = baseFloor(stairsDown: const GridPoint(13, 4));
      expect(MapLegend.entriesFor(mid, floorIndex: 1, floorCount: 3), [
        MapLegendEntry.door,
        MapLegendEntry.locked,
        MapLegendEntry.secretDoor,
        MapLegendEntry.trap,
        MapLegendEntry.stairsUp,
        MapLegendEntry.stairsDown,
        MapLegendEntry.loot,
      ]);
      expect(MapLegend.entriesFor(baseFloor(), floorIndex: 2, floorCount: 3),
          isNot(contains(MapLegendEntry.stairsDown)));
      expect(MapLegend.entriesFor(baseFloor(), floorIndex: 2, floorCount: 3),
          contains(MapLegendEntry.stairsUp));
    });

    testWidgets('the legend draws the entries it is given', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: delveTheme(),
        home: Scaffold(
          body: Column(children: [
            const MapLegend(key: ValueKey('one')),
            MapLegend(
              key: const ValueKey('deep'),
              entries: MapLegend.entriesFor(
                  baseFloor(stairsDown: const GridPoint(13, 4)),
                  floorIndex: 1,
                  floorCount: 2),
            ),
          ]),
        ),
      ));
      Finder inLegend(String key, String text) => find.descendant(
          of: find.byKey(ValueKey(key)), matching: find.text(text));
      expect(inLegend('one', 'Stairs in'), findsOneWidget);
      expect(inLegend('one', 'Stairs up'), findsNothing);
      expect(inLegend('one', 'Stairs down'), findsNothing);
      expect(inLegend('deep', 'Stairs in'), findsNothing);
      expect(inLegend('deep', 'Stairs up'), findsOneWidget);
      expect(inLegend('deep', 'Stairs down'), findsOneWidget);
    });
  });

  group('stairs glyphs', () {
    test('the badge follows Map.dc.html: max(9, round(cell × .62))', () {
      expect(MapGlyphs.stairsBadgeSize(24), 15);
      expect(MapGlyphs.stairsBadgeSize(14), 9);
      expect(MapGlyphs.stairsBadgeSize(10), 9);
      expect(MapGlyphs.stairsBadgeSize(40), 25);
    });

    test('every legend swatch paints something', () async {
      for (final e in MapLegendEntry.values) {
        final recorder = ui.PictureRecorder();
        MapLegendSwatchPainter(e, MapPalette.night)
            .paint(Canvas(recorder), const Size(26, 18));
        final image = recorder.endRecording().toImageSync(26, 18);
        final bytes = (await image.toByteData())!;
        image.dispose();
        // Pixels in the middle of the swatch that are not plain paper.
        final paper = MapPalette.night.paper;
        int channel(double v) => (v * 255).round();
        final want = [channel(paper.r), channel(paper.g), channel(paper.b)];
        var inked = 0;
        for (var y = 4; y < 14; y++) {
          for (var x = 6; x < 20; x++) {
            final i = (y * 26 + x) * 4;
            if ([for (var k = 0; k < 3; k++) bytes.getUint8(i + k)]
                .indexed
                .any((c) => (c.$2 - want[c.$1]).abs() > 2)) {
              inked++;
            }
          }
        }
        expect(inked, greaterThan(10), reason: e.name);
      }
    });

    test('the floor index is part of the painter repaint rule', () {
      final l = baseFloor();
      DungeonMapPainter make(int floor) =>
          DungeonMapPainter(layout: l, cellSize: 24, floorIndex: floor);
      expect(make(1).shouldRepaint(make(0)), isTrue);
      expect(make(1).shouldRepaint(make(1)), isFalse);
    });
  });

  group('map label', () {
    test('one floor is unchanged; several name the floor', () {
      final l = baseFloor();
      expect(DungeonMap.defaultSemanticLabel(l),
          'Dungeon map, 3 rooms on a 20 by 20 grid');
      expect(DungeonMap.defaultSemanticLabel(l, floorIndex: 1, floorCount: 3),
          'Dungeon map, floor 2 of 3, 3 rooms on a 20 by 20 grid');
    });
  });

  group('PNG export', () {
    testWidgets('floors below the top draw Stairs up and Stairs down',
        (tester) async {
      final l = baseFloor(stairsDown: const GridPoint(13, 4));
      Future<List<int>> png(int floor) async => (await tester.runAsync(
            () => renderDungeonMapPng(
              layout: l,
              palette: MapPalette.classicBlue,
              view: MapView.dm,
              floorIndex: floor,
              floorCount: 2,
              pixelRatio: 1,
            ),
          ))!;
      final top = await png(0);
      final deep = await png(1);
      expect(top, isNot(equals(deep)));
      // The top floor's way in is the plain "Stairs in" stripes: floor 1
      // of 2 exports exactly as a one-floor dungeon does.
      Future<List<int>> plain({int? floor, int? count}) async =>
          (await tester.runAsync(() => floor == null
              ? renderDungeonMapPng(
                  layout: baseFloor(),
                  palette: MapPalette.classicBlue,
                  view: MapView.dm,
                  pixelRatio: 1,
                )
              : renderDungeonMapPng(
                  layout: baseFloor(),
                  palette: MapPalette.classicBlue,
                  view: MapView.dm,
                  floorIndex: floor,
                  floorCount: count!,
                  pixelRatio: 1,
                )))!;
      final oneFloor = await plain();
      expect(await plain(floor: 0, count: 2), equals(oneFloor));
      expect(await plain(floor: 1, count: 2), isNot(equals(oneFloor)));
    });
  });

  group('tools', () {
    test('Place stairs sits before Erase; every tool has a hotkey', () {
      expect(DelveTool.values.map((t) => t.label), [
        'Select',
        'Draw room',
        'Draw corridor',
        'Place door',
        'Place trap',
        'Place stairs',
        'Erase',
      ]);
      expect(DelveTool.values.map((t) => t.hotkey).join(), 'VRCDTSE');
      expect(DelveTool.placeStairs.icon, DelveIcons.placeStairs);
    });

    test('tooltips: hotkeys when enabled and shown, else coming later', () {
      const all = {...DelveTool.values};
      expect(ToolPalette.tooltipFor(DelveTool.drawRoom),
          'Draw room — editing coming later');
      expect(ToolPalette.tooltipFor(DelveTool.drawRoom, enabledTools: all),
          'Draw room');
      expect(
          ToolPalette.tooltipFor(DelveTool.drawRoom,
              enabledTools: all, showHotkeys: true),
          'Draw room (R)');
      expect(ToolPalette.tooltipFor(DelveTool.select, showHotkeys: true),
          'Select (V)');
      expect(ToolPalette.tooltipFor(DelveTool.erase, showHotkeys: true),
          'Erase — editing coming later');
    });

    testWidgets('enabledTools and tools pick what shows and works',
        (tester) async {
      final picked = <DelveTool>[];
      await tester.pumpWidget(MaterialApp(
        theme: delveTheme(),
        home: Scaffold(
          body: Center(
            child: ToolPalette(
              selected: DelveTool.select,
              onSelected: picked.add,
              tools: const [
                DelveTool.select,
                DelveTool.placeStairs,
                DelveTool.erase,
              ],
              enabledTools: const {DelveTool.select, DelveTool.placeStairs},
              showHotkeys: true,
            ),
          ),
        ),
      ));
      expect(find.bySemanticsLabel('Draw room'), findsNothing);
      for (final label in ['Select', 'Place stairs', 'Erase']) {
        await tester.tap(find.bySemanticsLabel(label), warnIfMissed: false);
      }
      expect(picked, [DelveTool.select, DelveTool.placeStairs]);
      expect(find.byTooltip('Place stairs (S)'), findsOneWidget);
      expect(find.byTooltip('Erase — editing coming later'), findsOneWidget);
    });
  });
}
