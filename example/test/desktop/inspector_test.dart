import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

// The desktop inspector (Main.dc.html lines 169-243) on the default
// dungeon (CR 6, Large, 8 rooms, Horde, 25x25), at 1440x940.

Future<DungeonSession> _pump(WidgetTester tester,
    {double width = 340, double? height}) async {
  tester.view.physicalSize = const Size(1440, 940);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession();
  addTearDown(session.dispose);
  final panel =
      SizedBox(width: width, height: height, child: const Inspector());
  await tester.pumpWidget(DungeonScope(
    session: session,
    child: MaterialApp(
      theme: delveTheme(density: DelveDensity.desktop),
      home: Scaffold(
        body: height != null
            ? Align(alignment: Alignment.topLeft, child: panel)
            : SingleChildScrollView(
                child: Align(alignment: Alignment.topLeft, child: panel)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return session;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

final _notesField = find.byType(TextField);

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('is labelled and opens on the Loot tab', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(find.bySemanticsLabel('Loot and rooms'), findsOneWidget);
    expect(find.text('Loot'), findsOneWidget);
    expect(find.text('Rooms · 8'), findsOneWidget);
    expect(find.byType(LootPanel), findsOneWidget);
    expect(tester.widget<LootPanel>(find.byType(LootPanel)).dense, isTrue);
    semantics.dispose();
  });

  testWidgets('Reroll keeps the seed and bumps the loot nonce', (tester) async {
    final session = await _pump(tester);
    final seed = session.params.seed;
    final nonce = session.params.lootNonce;
    await _tap(tester, find.text('Reroll items'));
    expect(session.params.seed, seed);
    expect(session.params.lootNonce, nonce + 1);
  });

  testWidgets('Rooms tab lists every room; a row tap keeps the tab',
      (tester) async {
    final session = await _pump(tester);
    await _tap(tester, find.text('Rooms · 8'));
    expect(session.inspectorTab, InspectorTab.rooms);
    expect(find.text(Inspector.noSelection), findsOneWidget);
    expect(find.byType(RoomDetail), findsNothing);
    final layout = session.dungeon.layout;
    expect(layout.rooms, hasLength(8));
    for (final room in layout.rooms) {
      expect(find.byKey(ValueKey('room-row-${room.number}')), findsOneWidget);
    }
    expect(find.byType(RoomRow), findsNWidgets(8));

    await _tap(tester, find.byKey(const ValueKey('room-row-3')));
    expect(session.selectedRoom, 3);
    expect(session.inspectorTab, InspectorTab.rooms);
    expect(find.byKey(const ValueKey('room-detail-3')), findsOneWidget);
    expect(find.text(Inspector.noSelection), findsNothing);
    expect(
        tester
            .widget<RoomRow>(find.byKey(const ValueKey('room-row-3')))
            .selected,
        isTrue);

    await _tap(tester, find.byKey(const ValueKey('room-row-6')));
    expect(session.selectedRoom, 6);
    expect(session.inspectorTab, InspectorTab.rooms);
    expect(find.byKey(const ValueKey('room-detail-6')), findsOneWidget);

    // Close room clears the selection.
    await _tap(tester, find.byTooltip('Close room'));
    expect(session.selectedRoom, isNull);
    expect(find.text(Inspector.noSelection), findsOneWidget);
  });

  testWidgets('the selected-room card is the dense, chipless RoomDetail',
      (tester) async {
    final session = await _pump(tester);
    session.selectRoom(8, openRoomsTab: true);
    await tester.pumpAndSettle();
    final detail = tester.widget<RoomDetail>(find.byType(RoomDetail));
    expect(detail.dense, isTrue);
    expect(detail.onPurposeChanged, isNull);
    expect(detail.room.number, 8);
    final room = session.dungeon.layout.roomByNumber(8);
    expect(
        find.text('${room.width}×${room.height} squares · '
            '${room.widthFt}×${room.heightFt} ft'),
        findsOneWidget);
    expect(find.text(session.dungeon.roomLabel(room)), findsWidgets);
  });

  testWidgets('notes typed in the card persist in the session', (tester) async {
    final session = await _pump(tester);
    session.selectRoom(8, openRoomsTab: true);
    await tester.pumpAndSettle();
    await tester.enterText(_notesField, 'Ash wraiths in the alcoves');
    await tester.pumpAndSettle();
    expect(session.notes[8], 'Ash wraiths in the alcoves');

    // Away and back: the note comes back from the session.
    await _tap(tester, find.byKey(const ValueKey('room-row-2')));
    expect(tester.widget<TextField>(_notesField).controller!.text, isEmpty);
    await _tap(tester, find.byKey(const ValueKey('room-row-8')));
    expect(tester.widget<TextField>(_notesField).controller!.text,
        'Ash wraiths in the alcoves');
  });

  testWidgets('Players view hides the loot sentence and DM notes',
      (tester) async {
    final session = await _pump(tester);
    session.selectRoom(8, openRoomsTab: true);
    await tester.pumpAndSettle();
    expect(_notesField, findsOneWidget);
    expect(find.text('DM notes'), findsOneWidget);
    final sentence =
        RoomDetail.lootSentence(session.dungeon.loot.itemsInRoom(8));
    expect(find.text(sentence), findsOneWidget);

    session.setView(MapView.players);
    await tester.pumpAndSettle();
    expect(_notesField, findsNothing);
    expect(find.text('DM notes'), findsNothing);
    expect(find.text(sentence), findsNothing);
    expect(find.byType(RoomRow), findsNWidgets(8));
  });

  for (final width in [340.0, 760.0]) {
    testWidgets('no overflow at width $width', (tester) async {
      final session = await _pump(tester, width: width);
      expect(tester.takeException(), isNull, reason: 'Loot tab');
      session.selectRoom(8, openRoomsTab: true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Rooms tab');
      session.setView(MapView.players);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Players view');
    });
  }

  testWidgets('scrolls itself when its height is bounded', (tester) async {
    final session = await _pump(tester, height: 500);
    expect(find.byKey(Inspector.scrollKey), findsOneWidget);
    session.selectRoom(8, openRoomsTab: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final pos = tester
        .state<ScrollableState>(find
            .descendant(
                of: find.byKey(Inspector.scrollKey),
                matching: find.byType(Scrollable))
            .first)
        .position;
    expect(pos.maxScrollExtent, greaterThan(0));
  });
}
