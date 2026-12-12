import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// Widget-level checks for DungeonMap: hit-testing, semantics, size and the
// repaint rule. They use the same layout the prototype pins in layout_test.dart
// (seed 2013003182, Large, Horde, 8 rooms), so the room numbers are known.

final _layout = const LayoutGenerator().generate(
    width: 25, height: 25, rooms: 8, seed: 2013003182, danger: Danger.horde);

const _cell = 24.0;

/// Pumps [map] top-left in a 900x800 logical window (1:1 pixels). Fonts are
/// already loaded by [loadBundledFonts] in `setUpAll`.
Future<void> _pumpMap(WidgetTester tester, Widget map) async {
  tester.view.physicalSize = const Size(900, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: Align(alignment: Alignment.topLeft, child: map)),
  ));
  await tester.pump();
}

Offset _cellCentre(WidgetTester tester, int x, int y, {required bool coords}) {
  final origin = tester.getTopLeft(find.byType(DungeonMap));
  final left = coords ? DungeonMap.gutterLeft : 0.0;
  final top = coords ? DungeonMap.gutterTop : 0.0;
  return origin + Offset(left + (x + 0.5) * _cell, top + (y + 0.5) * _cell);
}

void main() {
  setUpAll(loadBundledFonts);

  for (final coords in [true, false]) {
    testWidgets(
        'tapping the middle of each room reports that room '
        '(coordinates ${coords ? 'on' : 'off'})', (tester) async {
      final tapped = <int>[];
      await _pumpMap(
        tester,
        DungeonMap(
          layout: _layout,
          cellSize: _cell,
          showCoordinates: coords,
          onRoomTap: (room) => tapped.add(room.number),
        ),
      );
      expect(_layout.rooms, hasLength(8));
      for (final room in _layout.rooms) {
        tapped.clear();
        await tester.tapAt(
            _cellCentre(tester, room.centerX, room.centerY, coords: coords));
        expect(tapped, [room.number], reason: 'room ${room.number}');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('tapping rock or the coordinate gutter reports nothing',
      (tester) async {
    final tapped = <int>[];
    await _pumpMap(
      tester,
      DungeonMap(
        layout: _layout,
        cellSize: _cell,
        showCoordinates: true,
        onRoomTap: (room) => tapped.add(room.number),
      ),
    );
    // First grid square that is not inside any room (rock or corridor).
    late int rx, ry;
    var found = false;
    for (var y = 0; y < _layout.height && !found; y++) {
      for (var x = 0; x < _layout.width && !found; x++) {
        if (_layout.roomAt(x, y) == null) {
          rx = x;
          ry = y;
          found = true;
        }
      }
    }
    expect(found, isTrue);
    await tester.tapAt(_cellCentre(tester, rx, ry, coords: true));
    await tester.tapAt(tester.getTopLeft(find.byType(DungeonMap)) +
        const Offset(5, 5)); // inside the gutter, left of and above the grid
    expect(tapped, isEmpty);
  });

  testWidgets('without onRoomTap a tap does nothing and does not throw',
      (tester) async {
    await _pumpMap(tester, DungeonMap(layout: _layout, cellSize: _cell));
    final room = _layout.rooms.first;
    await tester
        .tapAt(_cellCentre(tester, room.centerX, room.centerY, coords: false));
    expect(tester.takeException(), isNull);
  });

  testWidgets('announces itself to screen readers', (tester) async {
    // Disposed in the body: the framework checks for open handles before it
    // runs addTearDown callbacks.
    final handle = tester.ensureSemantics();
    await _pumpMap(tester, DungeonMap(layout: _layout, cellSize: _cell));
    expect(find.bySemanticsLabel('Dungeon map, 8 rooms on a 25 by 25 grid'),
        findsOneWidget);
    handle.dispose();
  });

  testWidgets('is sized from the grid, cell size and gutters', (tester) async {
    final canvas = find.descendant(
        of: find.byType(DungeonMap), matching: find.byType(CustomPaint));

    await _pumpMap(tester,
        DungeonMap(layout: _layout, cellSize: _cell, showCoordinates: true));
    expect(canvas, findsOneWidget);
    expect(
        tester.getSize(canvas),
        const Size(DungeonMap.gutterLeft + 25 * _cell,
            DungeonMap.gutterTop + 25 * _cell));

    await _pumpMap(tester, DungeonMap(layout: _layout, cellSize: 12));
    expect(tester.getSize(canvas), const Size(25 * 12, 25 * 12));
  });

  testWidgets('paints every palette in both views without errors',
      (tester) async {
    for (final palette in [
      MapPalette.classicBlue,
      MapPalette.parchment,
      MapPalette.night,
    ]) {
      for (final view in MapView.values) {
        await _pumpMap(
          tester,
          DungeonMap(
            layout: _layout,
            cellSize: _cell,
            palette: palette,
            view: view,
            selectedRoom: 3,
            showBossMarker: true,
            showCoordinates: true,
            loot: const [
              LootItem(
                  name: '+1 Weapon',
                  rarity: Rarity.uncommon,
                  roomNumber: 3,
                  isTopPrize: true),
            ],
          ),
        );
        expect(tester.takeException(), isNull,
            reason: '${palette.name} / ${view.name}');
      }
    }
  });

  test('shouldRepaint is true only when something visible changed', () {
    DungeonMapPainter make({
      double cell = _cell,
      int? selected,
      MapView view = MapView.dm,
      List<LootItem> loot = const [],
      bool boss = false,
      bool coords = false,
    }) =>
        DungeonMapPainter(
          layout: _layout,
          cellSize: cell,
          selectedRoom: selected,
          view: view,
          loot: loot,
          showBossMarker: boss,
          showCoordinates: coords,
        );

    final base = make();
    expect(base.shouldRepaint(make()), isFalse);
    expect(base.shouldRepaint(make(cell: 12)), isTrue);
    expect(base.shouldRepaint(make(selected: 2)), isTrue);
    expect(base.shouldRepaint(make(view: MapView.players)), isTrue);
    expect(base.shouldRepaint(make(boss: true)), isTrue);
    expect(base.shouldRepaint(make(coords: true)), isTrue);
    // Loot is compared by identity: a new list repaints, the same one doesn't.
    final loot = <LootItem>[];
    expect(make(loot: loot).shouldRepaint(make(loot: loot)), isFalse);
    expect(make(loot: loot).shouldRepaint(make(loot: <LootItem>[])), isTrue);
  });
}
