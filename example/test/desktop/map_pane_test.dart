import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// The desktop map pane (Main.dc.html lines 115-168) on the default dungeon
// (CR 6, Large, 8 rooms, Horde, 25x25, seed 2013003182), at 1440x940 with
// the pane 800 wide beside a 340 wide inspector in a scroll view.

const _meta = 'CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)';

Future<DungeonSession> _pump(WidgetTester tester,
    {double width = 800, double? height}) async {
  tester.view.physicalSize = const Size(1440, 940);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession();
  addTearDown(session.dispose);
  final pane = SizedBox(width: width, height: height, child: const MapPane());
  await tester.pumpWidget(DungeonScope(
    session: session,
    child: MaterialApp(
      theme: delveTheme(density: DelveDensity.desktop),
      home: Scaffold(
        body: height != null
            ? Align(alignment: Alignment.topLeft, child: pane)
            : SingleChildScrollView(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    pane,
                    const SizedBox(width: 340, child: Inspector()),
                  ],
                ),
              ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return session;
}

DungeonMap _map(WidgetTester tester) =>
    tester.widget<DungeonMap>(find.byKey(MapPane.mapKey));

/// Centre of room [n] in global coordinates.
Offset _roomCenter(WidgetTester tester, DungeonSession session, int n) {
  final room = session.dungeon.layout.roomByNumber(n);
  final cell = _map(tester).cellSize;
  final origin = tester.getTopLeft(find.byKey(MapPane.mapKey));
  return origin +
      Offset(DungeonMap.gutterLeft + (room.x + room.width / 2) * cell,
          DungeonMap.gutterTop + (room.y + room.height / 2) * cell);
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('shows the dungeon name, meta and labelled map', (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    expect(find.text(session.dungeon.name), findsOneWidget);
    expect(find.text(_meta), findsOneWidget);
    expect(session.dungeon.meta, _meta);
    expect(find.bySemanticsLabel('Dungeon map: $_meta'), findsOneWidget);
    final map = _map(tester);
    expect(map.showCoordinates, isTrue);
    expect(map.elevated, isTrue);
    expect(map.showBossMarker, session.params.showsBossMarker);
    expect(find.text(MapLegend.dmNote), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('DM view | Players toggles the session view', (tester) async {
    final session = await _pump(tester);
    expect(_map(tester).view, MapView.dm);
    await tester.tap(find.text('Players'));
    await tester.pumpAndSettle();
    expect(session.view, MapView.players);
    expect(_map(tester).view, MapView.players);
    // The legend keeps its note in both views (line 165).
    expect(find.text(MapLegend.dmNote), findsOneWidget);
    await tester.tap(find.text('DM view'));
    await tester.pumpAndSettle();
    expect(session.view, MapView.dm);
    expect(_map(tester).view, MapView.dm);
  });

  testWidgets('zoom steps follow the artboard cell-size formula',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    double cell() => _map(tester).cellSize;
    expect(cell(), 25);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(cell(), 31);
    expect(find.text('125%'), findsOneWidget);

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(cell(), 38);
    expect(find.text('150%'), findsOneWidget);
    expect(session.canZoomIn, isFalse);

    await tester.tap(find.bySemanticsLabel('Reset zoom'));
    await tester.pumpAndSettle();
    expect(cell(), 25);

    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    expect(cell(), 19);
    expect(find.text('75%'), findsOneWidget);
    semantics.dispose();
  });

  test('cellSizeFor clamps to 8..40', () {
    final small = DungeonSession(
        params: const DungeonParams(
            size: DungeonSize.small, rooms: 3, gridWidth: 10, gridHeight: 10));
    final big = DungeonSession(
        params: const DungeonParams(gridWidth: 60, gridHeight: 60));
    expect(MapPane.cellSizeFor(small.dungeon.layout, 1.5), 40);
    expect(MapPane.cellSizeFor(big.dungeon.layout, 0.75), 8);
    expect(MapPane.cellSizeFor(big.dungeon.layout, 1), 10);
    small.dispose();
    big.dispose();
  });

  testWidgets('a room tap selects it and opens the Rooms tab', (tester) async {
    final semantics = tester.ensureSemantics();
    final session = await _pump(tester);
    expect(session.selectedRoom, isNull);
    expect(session.inspectorTab, InspectorTab.loot);

    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 3, ')));
    await tester.pumpAndSettle();
    expect(session.selectedRoom, 3);
    expect(session.inspectorTab, InspectorTab.rooms);
    expect(_map(tester).selectedRoom, 3);
    expect(find.byKey(const ValueKey('room-detail-3')), findsOneWidget);

    // A pointer tap goes through the cursor regions to the map.
    session.setInspectorTab(InspectorTab.loot);
    await tester.pumpAndSettle();
    await tester.tapAt(_roomCenter(tester, session, 5));
    await tester.pumpAndSettle();
    expect(session.selectedRoom, 5);
    expect(session.inspectorTab, InspectorTab.rooms);
    semantics.dispose();
  });

  testWidgets('rooms show the click cursor', (tester) async {
    final session = await _pump(tester);
    final gesture =
        await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
    await gesture.addPointer(location: _roomCenter(tester, session, 2));
    addTearDown(gesture.removePointer);
    await tester.pump();
    expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click);
  });

  testWidgets('map style picker switches the palette', (tester) async {
    final session = await _pump(tester);
    expect(find.text('Map style'), findsOneWidget);
    await tester.tap(find.text('Parchment'));
    await tester.pumpAndSettle();
    expect(session.palette, MapPalette.parchment);
    expect(_map(tester).palette, MapPalette.parchment);
    await tester.tap(find.text('Night'));
    await tester.pumpAndSettle();
    expect(session.palette, MapPalette.night);
    await tester.tap(find.text('Classic blue'));
    await tester.pumpAndSettle();
    expect(session.palette, MapPalette.classicBlue);
  });

  for (final width in [520.0, 800.0]) {
    testWidgets('no overflow at pane width $width at every zoom',
        (tester) async {
      final session = await _pump(tester, width: width);
      for (var i = 0; i < 4; i++) {
        expect(tester.takeException(), isNull, reason: session.zoomLabel);
        session.zoomIn();
        await tester.pumpAndSettle();
      }
      session.selectRoom(8);
      session.setView(MapView.players);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a bounded pane shrinks the well to the map, then scrolls it',
      (tester) async {
    final session = await _pump(tester, width: 800, height: 920);
    final wellScrolls = find.descendant(
        of: find.byType(MapWell), matching: find.byType(Scrollable));
    ScrollPosition pos(int i) =>
        tester.state<ScrollableState>(wellScrolls.at(i)).position;
    // At 100% the 25x25 map fits: the well is border + padding + letter
    // row + 25 cells tall, with nothing to scroll.
    expect(tester.getSize(find.byType(MapWell)).height,
        2 + 32 + DungeonMap.gutterTop + 25 * 25);
    expect(pos(0).maxScrollExtent, 0);
    expect(pos(1).maxScrollExtent, 0);
    // At 150% (38 px cells, 976 px wide) it scrolls both ways.
    session.zoomIn();
    session.zoomIn();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(pos(0).maxScrollExtent, greaterThan(0));
    expect(pos(1).maxScrollExtent, greaterThan(0));
  });
}
