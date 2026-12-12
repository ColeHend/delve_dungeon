import 'dart:ui' show Tristate;

import 'package:delve_dungeon/src/core/layout_generator.dart';
import 'package:delve_dungeon/src/core/loot_calculator.dart';
import 'package:delve_dungeon/src/core/models.dart';
import 'package:delve_dungeon/src/ui/delve_theme.dart';
import 'package:delve_dungeon/src/ui/dungeon_map.dart';
import 'package:delve_dungeon/src/ui/map_frame.dart';
import 'package:delve_dungeon/src/ui/map_glyphs.dart';
import 'package:delve_dungeon/src/ui/map_legend.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// The map's room semantics, boss marker, rim and coordinate density, the
// glyph helpers, the legend, and the desktop well / phone viewport. Same
// pinned layout as map_widget_test.dart (seed 2013003182, 8 rooms).

final _layout = const LayoutGenerator().generate(
    width: 25, height: 25, rooms: 8, seed: 2013003182, danger: Danger.horde);

Future<void> _pump(WidgetTester tester, Widget child,
    {Size window = const Size(900, 800)}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: delveTheme(),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(padding: const EdgeInsets.all(8), child: child),
      ),
    ),
  ));
  await tester.pump();
}

RenderObject _mapCanvas(WidgetTester tester) =>
    tester.renderObject(find.descendant(
        of: find.byType(DungeonMap), matching: find.byType(CustomPaint)));

void main() {
  setUpAll(loadBundledFonts);

  group('room semantics', () {
    testWidgets('one button per placed room; a tap selects it', (tester) async {
      final handle = tester.ensureSemantics();
      final tapped = <int>[];
      await _pump(
        tester,
        DungeonMap(
          layout: _layout,
          selectedRoom: 3,
          showCoordinates: true,
          onRoomTap: (room) => tapped.add(room.number),
        ),
      );
      for (final room in _layout.rooms) {
        expect(
            find.semantics.byLabel(RegExp('^Room ${room.number}, ')), findsOne,
            reason: 'room ${room.number}');
      }
      final room3 = find.semantics.byLabel(RegExp('^Room 3'));
      final node = room3.evaluate().single;
      final data = node.getSemanticsData();
      expect(data.label, 'Room 3, ${_layout.roomByNumber(3).kind.label}');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      final room2 = find.semantics.byLabel(RegExp('^Room 2')).evaluate().single;
      expect(room2.getSemanticsData().flagsCollection.isSelected,
          Tristate.isFalse);

      tester.semantics.tap(room3);
      expect(tapped, [3]);

      // The whole-map label stays on the outer container.
      expect(find.bySemanticsLabel('Dungeon map, 8 rooms on a 25 by 25 grid'),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets('roomLabel names the room; no tap action without onRoomTap',
        (tester) async {
      final handle = tester.ensureSemantics();
      final end = _layout.endingRoom!;
      await _pump(
        tester,
        DungeonMap(
          layout: _layout,
          roomLabel: (r) => r.kind == RoomKind.end ? 'Boss lair' : r.kind.label,
        ),
      );
      final node = find.semantics
          .byLabel('Room ${end.number}, Boss lair')
          .evaluate()
          .single;
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      handle.dispose();
    });

    test('shouldRebuildSemantics follows layout, selection and callbacks', () {
      void tap(Room r) {}
      DungeonMapPainter make({int? selected, ValueChanged<Room>? onTap}) =>
          DungeonMapPainter(
              layout: _layout,
              cellSize: 24,
              selectedRoom: selected,
              onRoomTap: onTap);
      expect(make().shouldRebuildSemantics(make()), isFalse);
      expect(make().shouldRebuildSemantics(make(selected: 2)), isTrue);
      expect(make().shouldRebuildSemantics(make(onTap: tap)), isTrue);
      expect(
          make(onTap: tap).shouldRebuildSemantics(make(onTap: tap)), isFalse);
    });

    testWidgets(
        'a keyboard-focused room shows the brass outline and Enter '
        'selects it', (tester) async {
      final tapped = <int>[];
      await _pump(
        tester,
        DungeonMap(layout: _layout, onRoomTap: (r) => tapped.add(r.number)),
      );
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final outline = find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).border ==
              const Border.fromBorderSide(
                  BorderSide(color: DelveColors.primary, width: 2)));
      expect(outline, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tapped, hasLength(1));
    });
  });

  group('boss skull', () {
    Future<void> check(WidgetTester tester,
        {required bool boss,
        double cell = 24,
        MapView view = MapView.dm,
        required int skulls}) async {
      await _pump(
        tester,
        DungeonMap(
            layout: _layout, cellSize: cell, view: view, showBossMarker: boss),
      );
      // The skull is the only path on the map.
      expect(_mapCanvas(tester), paintsExactlyCountTimes(#drawPath, skulls),
          reason: 'boss $boss, cell $cell, ${view.name}');
    }

    testWidgets('drawn when showBossMarker and cells of 14 px or more',
        (tester) async {
      await check(tester, boss: true, skulls: 1);
      await check(tester, boss: true, cell: 14, skulls: 1);
    });

    testWidgets('hidden when showBossMarker is false', (tester) async {
      await check(tester, boss: false, skulls: 0);
    });

    testWidgets('hidden below 14 px per cell', (tester) async {
      await check(tester, boss: true, cell: 13, skulls: 0);
      await check(tester, boss: true, cell: 10, skulls: 0);
    });

    testWidgets('hidden in the players view', (tester) async {
      await check(tester, boss: true, view: MapView.players, skulls: 0);
    });
  });

  testWidgets('a 2 px wall rim is painted just outside the map rect',
      (tester) async {
    await _pump(tester,
        DungeonMap(layout: _layout, cellSize: 12, showCoordinates: true));
    const map = Rect.fromLTWH(
        DungeonMap.gutterLeft, DungeonMap.gutterTop, 25 * 12.0, 25 * 12.0);
    expect(
      _mapCanvas(tester),
      paints
        ..rect(rect: map.inflate(2), color: MapPalette.classicBlue.wall)
        ..rect(rect: const Rect.fromLTWH(0, 0, 300, 300)),
    );
  });

  testWidgets('elevated adds the desktop shadow under the rim', (tester) async {
    await _pump(tester, DungeonMap(layout: _layout, elevated: true));
    final shadow = DelveShadows.mapDesktop.single;
    expect(
      _mapCanvas(tester),
      paints
        ..rect(rect: const Rect.fromLTWH(0, 0, 600, 600).shift(shadow.offset))
        ..rect(
            rect: const Rect.fromLTWH(0, 0, 600, 600).inflate(2),
            color: MapPalette.classicBlue.wall),
    );
  });

  testWidgets('below 14 px per cell only every 5th square is labelled',
      (tester) async {
    // Players view: the only text is coordinates and the 8 room numbers.
    Future<void> count(double cell, int labels) async {
      await _pump(
        tester,
        DungeonMap(
            layout: _layout,
            cellSize: cell,
            view: MapView.players,
            showCoordinates: true),
      );
      expect(
          _mapCanvas(tester), paintsExactlyCountTimes(#drawParagraph, labels),
          reason: 'cell $cell');
    }

    // A F K P U Y and 1 5 10 15 20 25, plus 8 room numbers.
    await count(12, 6 + 6 + 8);
    await count(14, 25 + 25 + 8);
  });

  testWidgets('paints every palette x view x size without errors',
      (tester) async {
    for (final palette in MapPalette.all) {
      for (final view in MapView.values) {
        for (final cell in [10.0, 14.0, 18.0, 24.0]) {
          await _pump(
            tester,
            DungeonMap(
              layout: _layout,
              cellSize: cell,
              palette: palette,
              view: view,
              selectedRoom: 3,
              showBossMarker: true,
              showCoordinates: cell >= 14,
              elevated: cell >= 18,
              onRoomTap: (_) {},
              loot: const [
                LootItem(
                    name: '+1 Weapon',
                    rarity: Rarity.uncommon,
                    roomNumber: 3,
                    isTopPrize: true),
                LootItem(
                    name: 'Potion',
                    rarity: Rarity.common,
                    roomNumber: 3,
                    isTopPrize: false),
              ],
            ),
          );
          expect(tester.takeException(), isNull,
              reason: '${palette.name} / ${view.name} / $cell');
        }
      }
    }
  });

  group('MapGlyphs', () {
    testWidgets('stairs clip the last stripe instead of skipping it',
        (tester) async {
      await _pump(
        tester,
        CustomPaint(
          size: const Size(16, 16),
          painter: _GlyphPainter((canvas) => MapGlyphs.stairs(
              canvas, const Rect.fromLTWH(0, 0, 16, 16), MapPalette.night)),
        ),
      );
      expect(
        tester.renderObject(find.byType(CustomPaint).last),
        paints
          ..rect(rect: const Rect.fromLTRB(0, 0, 2, 16))
          ..rect(rect: const Rect.fromLTRB(5, 0, 7, 16))
          ..rect(rect: const Rect.fromLTRB(10, 0, 12, 16))
          ..rect(rect: const Rect.fromLTRB(15, 0, 16, 16)),
      );
    });

    test('secret badge is 10x12 / 9 px on small cells, 12x14 / 10 px else', () {
      expect(MapGlyphs.secretBadgeSize(small: true), const Size(10, 12));
      expect(MapGlyphs.secretBadgeFontSize(small: true), 9);
      expect(MapGlyphs.secretBadgeSize(small: false), const Size(12, 14));
      expect(MapGlyphs.secretBadgeFontSize(small: false), 10);
    });

    testWidgets('room pill is digits + padding wide, at least the minimum',
        (tester) async {
      await _pump(
        tester,
        CustomPaint(
          size: const Size(60, 30),
          painter: _GlyphPainter((canvas) => MapGlyphs.roomPill(
              canvas, const Offset(30, 15), '12', MapPalette.classicBlue,
              padding: 8)),
        ),
      );
      // Two 12 px JetBrains Mono digits are 14.4 px; + 8 = 22.4 > 20.
      expect(
        tester.renderObject(find.byType(CustomPaint).last),
        paints
          ..rrect(
              rrect: RRect.fromRectAndRadius(
                  Rect.fromCenter(
                      center: const Offset(30, 15), width: 22.4, height: 18),
                  const Radius.circular(4))),
      );
    });
  });

  group('MapLegend', () {
    testWidgets('six swatches with labels and the DM note', (tester) async {
      await _pump(tester, const MapLegend());
      for (final label in [
        'Door',
        'Locked',
        'Secret door',
        'Trap',
        'Stairs in',
        'Loot, colored by rarity',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('DM view only: traps, loot, secret and locked doors'),
          findsOneWidget);
      final swatches = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MapLegendSwatchPainter);
      expect(swatches, findsNWidgets(6));
      expect(tester.getSize(swatches.first), const Size(26, 18));
      expect(tester.takeException(), isNull);
    });

    testWidgets('showDmNote false drops the note; every palette paints',
        (tester) async {
      for (final palette in MapPalette.all) {
        await _pump(tester, MapLegend(palette: palette, showDmNote: false));
        expect(find.text(MapLegend.dmNote), findsNothing);
        expect(tester.takeException(), isNull, reason: palette.name);
      }
    });
  });

  group('MapWell', () {
    testWidgets('centres a map that fits, inside a 1 px hairline border',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: delveTheme(),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 700,
            child: MapWell(
                child: DungeonMap(
                    layout: _layout, cellSize: 12, showCoordinates: true)),
          ),
        ),
      ));
      final well = tester.getRect(find.byType(MapWell));
      final map = tester.getRect(find.byType(DungeonMap));
      expect(map.center.dx, closeTo(well.center.dx, 0.01));
      expect(map.center.dy, closeTo(well.center.dy, 0.01));
      final box = tester.widget<Container>(find.descendant(
          of: find.byType(MapWell), matching: find.byType(Container)));
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, DelveColors.mapWell);
      expect(decoration.borderRadius, BorderRadius.circular(14));
      expect(decoration.border, Border.all(color: DelveColors.hairline));
    });

    testWidgets('scrolls both ways when the map is bigger than the well',
        (tester) async {
      await _pump(
        tester,
        SizedBox(
          width: 300,
          height: 300,
          child: MapWell(
              child: DungeonMap(
                  layout: _layout, cellSize: 30, showCoordinates: true)),
        ),
      );
      final scrollables = find.descendant(
          of: find.byType(MapWell), matching: find.byType(Scrollable));
      expect(scrollables, findsNWidgets(2));
      final before = tester.getTopLeft(find.byType(DungeonMap));
      // One axis per drag, as with any pair of nested scroll views.
      await tester.drag(find.byType(MapWell), const Offset(-100, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(MapWell), const Offset(0, -100));
      await tester.pumpAndSettle();
      final after = tester.getTopLeft(find.byType(DungeonMap));
      expect(after.dx, lessThan(before.dx));
      expect(after.dy, lessThan(before.dy));
    });

    testWidgets('builds in an unbounded column', (tester) async {
      await _pump(
        tester,
        SizedBox(
          width: 700,
          child: SingleChildScrollView(
            child: Column(children: [
              MapWell(child: DungeonMap(layout: _layout, cellSize: 12)),
            ]),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MapWell)).height, 300 + 32 + 2);
    });
  });

  group('PhoneMapViewport', () {
    testWidgets('is side x side, shadowed, and pinch zooms', (tester) async {
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final tapped = <int>[];
      await _pump(
        tester,
        PhoneMapViewport(
          side: 350,
          controller: controller,
          rimColor: MapPalette.classicBlue.wall,
          child: DungeonMap(
              layout: _layout,
              cellSize: 14,
              onRoomTap: (r) => tapped.add(r.number)),
        ),
      );
      expect(
          tester.getSize(find.byType(PhoneMapViewport)), const Size(350, 350));
      expect(
          find.descendant(
              of: find.byType(PhoneMapViewport),
              matching: find.byType(InteractiveViewer)),
          findsOneWidget);
      final box = tester.widget<DecoratedBox>(find
          .descendant(
              of: find.byType(PhoneMapViewport),
              matching: find.byType(DecoratedBox))
          .first);
      expect(
          (box.decoration as BoxDecoration).boxShadow, DelveShadows.mapPhone);

      // A tap still reaches the room under it.
      final room = _layout.rooms.first;
      final origin = tester.getTopLeft(find.byType(DungeonMap));
      await tester.tapAt(origin +
          Offset((room.centerX + 0.5) * 14, (room.centerY + 0.5) * 14));
      expect(tapped, [room.number]);

      // Pinch out.
      final c = tester.getCenter(find.byType(PhoneMapViewport));
      final a = await tester.startGesture(c - const Offset(20, 0), pointer: 1);
      final b = await tester.startGesture(c + const Offset(20, 0), pointer: 2);
      await tester.pump();
      for (var i = 1; i <= 5; i++) {
        await a.moveTo(c - Offset(20 + i * 12, 0));
        await b.moveTo(c + Offset(20 + i * 12, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.5));
      expect(controller.value.getMaxScaleOnAxis(), lessThanOrEqualTo(3));
    });
  });
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.draw);

  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
