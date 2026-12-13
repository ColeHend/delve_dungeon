import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/generator_panel.dart';
import 'package:delve_dungeon_example/desktop/inspector.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../a11y/a11y_support.dart';
import '../landing/landing_support.dart';

// Phase 5: the desktop editor edits. Floor tabs, the Floors stepper, live
// tools on the map, the inspector's edit card and its door, trap and
// stairs cards, Add room and Renumber, refusals, the map check, the seed
// chip, Export's "Save all floors", the landing's Blank map and the Rules
// page's Floors field.

Future<DungeonSession> _pump(WidgetTester tester,
    {Size size = const Size(1440, 940), DungeonSession? session}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = session ?? DungeonSession(started: true);
  addTearDown(s.dispose);
  // A fresh app each time (DelveDemo keeps the session it started with).
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(DelveDemo(session: s));
  await tester.pumpAndSettle();
  expect(find.byType(EditorScreen), findsOneWidget);
  return s;
}

DungeonSession _floors(int n) {
  final s = DungeonSession(started: true);
  s.apply(s.params.copyWith(floors: n));
  return s;
}

/// The centre of cell ([x], [y]) of the map on screen, in global
/// coordinates.
Offset _cell(WidgetTester tester, num x, num y) {
  final map = tester.widget<DungeonMap>(find.byKey(MapPane.mapKey));
  final origin = tester.getTopLeft(find.byKey(MapPane.mapKey));
  return origin +
      Offset(DungeonMap.gutterLeft + (x + 0.5) * map.cellSize,
          DungeonMap.gutterTop + (y + 0.5) * map.cellSize);
}

Future<void> _mouseDrag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  const steps = 6;
  for (var i = 1; i <= steps; i++) {
    await g.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump();
  }
  await g.up();
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _label(String label) => find.bySemanticsLabel(label);

void main() {
  setUpAll(loadBundledFonts);

  group('floors', () {
    testWidgets('floor tabs: hidden for one floor, switch floors for three',
        (tester) async {
      final one = await _pump(tester);
      expect(find.byKey(MapPane.floorTabsKey), findsNothing);
      expect(one.dungeon.floors, hasLength(1));

      final s = await _pump(tester, session: _floors(3));
      expect(find.byKey(MapPane.floorTabsKey), findsOneWidget);
      expect(s.floorIndex, 0);
      await _tap(tester, find.text('Floor 2'));
      expect(s.floorIndex, 1);
      final editor =
          tester.widget<DungeonMapEditor>(find.byKey(MapPane.editorKey));
      expect(identical(editor.layout, s.dungeon.floors[1]), isTrue);
      expect(editor.floorIndex, 1);
      expect(editor.floorCount, 3);
      // The legend shows the floor's own stairs.
      expect(find.text('Stairs up'), findsOneWidget);
      expect(find.text('Stairs in'), findsNothing);
      await _tap(tester, find.text('Floor 3'));
      expect(s.floorIndex, 2);
      expect(find.text('Stairs down'), findsNothing);
    });

    testWidgets('the boss skull shows only on the final room\'s floor',
        (tester) async {
      final s = await _pump(tester, session: _floors(2));
      expect(s.params.showsBossMarker, isTrue);
      DungeonMap map() => tester.widget<DungeonMap>(find.byKey(MapPane.mapKey));
      // Floor 1 without its stairs down has no end room of its own.
      expect(
          s.edit(const RemoveStairs(StairsDirection.down)), isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(s.floorIndex, 0);
      expect(s.dungeon.floors[0].stairsDown, isNull);
      expect(map().showBossMarker, isFalse);
      expect(map().bossRoomNumber, isNull);
      await _tap(tester, find.text('Floor 2'));
      expect(map().showBossMarker, isTrue);
      expect(map().bossRoomNumber, s.dungeon.finalRoom!.number);
    });

    testWidgets('Floors stepper adds and removes floors, generated and custom',
        (tester) async {
      final s = await _pump(tester);
      expect(find.text('Rooms'), findsWidgets);
      await _tap(tester, _label('More floors'));
      expect(s.params.floors, 2);
      expect(s.dungeon.floors, hasLength(2));
      expect(s.custom, isFalse);
      // "Rooms per floor" with the total (Main-Floors.dc.html).
      expect(find.text('Rooms per floor'), findsOneWidget);
      expect(find.text('${s.params.rooms * 2} in all'), findsOneWidget);
      await _tap(tester, _label('Fewer floors'));
      expect(s.dungeon.floors, hasLength(1));
      expect(find.byKey(const ValueKey('rooms-total')), findsNothing);

      // A custom map keeps its edits and grows a floor at the bottom.
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      expect(s.edit(AddRoom(spot)), isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(s.custom, isTrue);
      final top = s.dungeon.floors.first;
      await _tap(tester, _label('More floors'));
      expect(s.dungeon.floors, hasLength(2));
      expect(s.custom, isTrue);
      expect(s.dungeon.floors.first.roomsByNumber.length,
          top.roomsByNumber.length);
      await _tap(tester, _label('Fewer floors'));
      expect(s.dungeon.floors, hasLength(1));
      expect(s.custom, isTrue);
      // Fewer floors is disabled at one.
      expect(tester.getSemantics(_label('Fewer floors')),
          containsSemantics(isEnabled: false));
    });
  });

  group('map tools', () {
    testWidgets('drawing a room with the mouse adds it, selected, in one step',
        (tester) async {
      final s = await _pump(tester);
      final before = s.dungeon.totalRooms;
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      await _tap(tester, _label('Draw room'));
      expect(s.tool, DelveTool.drawRoom);
      expect(find.byKey(MapPane.toolHintKey), findsOneWidget);
      expect(find.text(MapPane.toolHint(DelveTool.drawRoom)), findsOneWidget);
      await _mouseDrag(tester, _cell(tester, spot.x, spot.y),
          _cell(tester, spot.right - 1, spot.bottom - 1));
      expect(s.dungeon.totalRooms, before + 1);
      final added = s.dungeon.layout.roomAt(spot.x + 1, spot.y + 1)!;
      expect(added.rect, spot);
      expect(s.selectedRoom, added.number);
      expect(s.custom, isTrue);
      // One undo step takes it away again.
      s.undo();
      await tester.pumpAndSettle();
      expect(s.dungeon.totalRooms, before);
      expect(s.custom, isFalse);
    });

    testWidgets('the editor sets the cursor; no overlay regions are left',
        (tester) async {
      final s = await _pump(tester);
      final room = s.dungeon.layout.roomByNumber(2);
      final g =
          await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await g.addPointer(
          location: _cell(tester, room.x + room.width / 2 - 0.5,
              room.y + room.height / 2 - 0.5));
      addTearDown(g.removePointer);
      await tester.pump();
      expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click);
      s.setTool(DelveTool.drawRoom);
      await tester.pumpAndSettle();
      expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          isNot(SystemMouseCursors.click));
      // The per-room click regions over the map are gone: nothing in
      // the well forces the click cursor.
      expect(
          find.descendant(
              of: find.byType(MapWell),
              matching: find.byWidgetPredicate((w) =>
                  w is MouseRegion && w.cursor == SystemMouseCursors.click)),
          findsNothing);
    });

    testWidgets('refusals show a snack bar and are announced', (tester) async {
      final semantics = tester.ensureSemantics();
      final said = Announcements.record(tester);
      final s = await _pump(tester);
      final a = s.dungeon.layout.roomByNumber(1);
      s.setTool(DelveTool.drawRoom);
      await tester.pumpAndSettle();
      // A ghost dragged across room 1 is refused.
      await _mouseDrag(tester, _cell(tester, a.x, a.y),
          _cell(tester, a.x + a.width, a.y + a.height));
      expect(find.text(roomOverlapRefusal), findsOneWidget);
      expect(said.messages, contains(roomOverlapRefusal));
      expect(s.canUndo, isFalse);
      semantics.dispose();
    });

    testWidgets('Place stairs offers Up | Down, Down by default above a floor',
        (tester) async {
      final s = _floors(2);
      // Floor 1 has its stairs down; take them away.
      s.edit(const RemoveStairs(StairsDirection.down));
      await _pump(tester, session: s);
      s.setTool(DelveTool.placeStairs);
      await tester.pumpAndSettle();
      expect(find.byKey(MapPane.stairsDirectionKey), findsOneWidget);
      DungeonMapEditor editor() =>
          tester.widget<DungeonMapEditor>(find.byKey(MapPane.editorKey));
      expect(editor().stairsDirection, StairsDirection.down);
      // Placing the stairs down keeps Down for the next tap (it moves them
      // rather than the way in).
      final room = s.dungeon.layout.rooms.first;
      expect(s.edit(SetStairs(GridPoint(room.x, room.y), StairsDirection.down)),
          isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(s.dungeon.layout.stairsDown, isNotNull);
      expect(editor().stairsDirection, StairsDirection.down);
      await _tap(tester, find.text('Up'));
      expect(editor().stairsDirection, StairsDirection.up);
      // Floor 2, the bottom one, defaults to up.
      s.setFloor(1);
      await tester.pumpAndSettle();
      expect(editor().stairsDirection, StairsDirection.up);
    });
  });

  group('inspector', () {
    testWidgets('edit card steppers move, resize and delete the room',
        (tester) async {
      final s = await _pump(tester);
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      s.edit(AddRoom(spot));
      s.setInspectorTab(InspectorTab.rooms);
      await tester.pumpAndSettle();
      final n = s.selectedRoom!;
      expect(find.byKey(Inspector.editSectionKey), findsOneWidget);
      Room room() => s.dungeon.roomByNumber(n)!.room;
      expect(find.text(columnLabel(spot.x)), findsWidgets);

      await _tap(tester, _label('Wider'));
      expect(room().width, 4);
      await _tap(tester, _label('Taller'));
      expect(room().height, 4);
      await _tap(tester, _label('Shorter'));
      expect(room().height, 3);
      final x = room().x;
      final y = room().y;
      await _tap(tester, _label('Move down'));
      expect(room().y, y + 1);
      await _tap(tester, _label('Move right'));
      expect(room().x, x + 1);
      expect(room().width, 4, reason: 'a move keeps the size');
      // Each is one undo step.
      s.undo();
      await tester.pumpAndSettle();
      expect(room().x, x);
      await _tap(tester, find.byKey(Inspector.deleteRoomKey));
      expect(s.dungeon.roomByNumber(n), isNull);
      expect(s.selectedRoom, isNull);
      expect(find.text(Inspector.noSelection), findsOneWidget);
    });

    testWidgets('kind pills follow the floor rules and clear the purpose',
        (tester) async {
      final s = await _pump(tester, session: _floors(3));
      s.setInspectorTab(InspectorTab.rooms);
      Set<RoomKind> shown() => {
            for (final k in RoomKind.values)
              if (find.byKey(ValueKey('kind-${k.name}')).evaluate().isNotEmpty)
                k,
          };

      // Top floor: an empty room may be the entrance, not a landing or
      // the ending.
      final top = s.dungeon.floors[0].roomsByNumber.firstWhere(
          (r) => r.kind == RoomKind.empty || r.kind == RoomKind.combat);
      s.selectRoom(top.number);
      await tester.pumpAndSettle();
      expect(shown(), containsAll([RoomKind.entrance, RoomKind.descent]));
      expect(shown(), isNot(contains(RoomKind.landing)));
      expect(shown(), isNot(contains(RoomKind.end)));

      // Middle floor: landing and stairs down, no entrance or ending.
      final mid = s.dungeon.floors[1].roomsByNumber
          .firstWhere((r) => r.kind != RoomKind.landing);
      s.selectRoom(mid.number);
      await tester.pumpAndSettle();
      expect(s.floorIndex, 1);
      expect(shown(), containsAll([RoomKind.landing, RoomKind.descent]));
      expect(shown(), isNot(contains(RoomKind.entrance)));
      expect(shown(), isNot(contains(RoomKind.end)));

      // Bottom floor: the ending, never stairs down.
      final low = s.dungeon.floors[2].roomsByNumber
          .firstWhere((r) => r.kind != RoomKind.end);
      s.selectRoom(low.number);
      s.setPurpose(low.number, 'Treasure');
      await tester.pumpAndSettle();
      expect(shown(), contains(RoomKind.end));
      expect(shown(), isNot(contains(RoomKind.descent)));
      // The card names the floor.
      expect(find.text('Floor 3'), findsWidgets);
      final cleared = s.clearedCount;
      await _tap(tester, find.byKey(const ValueKey('kind-puzzle')));
      expect(s.dungeon.roomByNumber(low.number)!.room.kind, RoomKind.puzzle);
      expect(s.purposeOverrides[low.number], isNull);
      expect(s.clearedCount, cleared, reason: 'not cleared work');
      // One undo step brings back the kind and the purpose; redo drops it.
      s.undo();
      await tester.pumpAndSettle();
      expect(s.dungeon.roomByNumber(low.number)!.room.kind, low.kind);
      expect(s.purposeOverrides[low.number], 'Treasure');
      s.redo();
      await tester.pumpAndSettle();
      expect(s.dungeon.roomByNumber(low.number)!.room.kind, RoomKind.puzzle);
      expect(s.purposeOverrides[low.number], isNull);
    });

    testWidgets('door card: a door button in the room card, types, Remove',
        (tester) async {
      final s = await _pump(tester);
      final layout = s.dungeon.layout;
      final room = layout.roomsByNumber
          .firstWhere((r) => layout.openingsFor(r).isNotEmpty);
      final o = layout.openingsFor(room).first;
      s.selectRoom(room.number, openRoomsTab: true);
      await tester.pumpAndSettle();
      // The room card lists its doors as buttons: the keyboard way in.
      final name = '${DoorChip.typeLabel(o.type)}, '
          '${o.sideOf(room).label} wall';
      await _tap(tester, _label(name).first);
      expect(s.selection, OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      expect(find.byKey(Inspector.selectionCardKey), findsOneWidget);
      expect(find.textContaining('Door · room'), findsOneWidget);
      // The current type is an enabled, selected chip at full opacity.
      final current = find.byKey(ValueKey('door-type-${o.type.name}'));
      expect(
          tester.getSemantics(current),
          containsSemantics(
              label: DoorChip.typeLabel(o.type),
              isSelected: true,
              isEnabled: true,
              isFocusable: true));
      expect(
          find.ancestor(
              of: current,
              matching:
                  find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1)),
          findsNothing);
      expect(find.byTooltip('Close'), findsNothing,
          reason: 'no close button on the artboard');

      for (final t in [DoorType.locked, DoorType.secret, DoorType.arch]) {
        if (s.dungeon.layout.openings[o.key]!.type == t) continue;
        await _tap(tester, find.byKey(ValueKey('door-type-${t.name}')));
        expect(s.dungeon.layout.openings[o.key]!.type, t);
      }
      await _tap(tester, find.byKey(const ValueKey('remove-door')));
      expect(s.dungeon.layout.openings.containsKey(o.key), isFalse);
      expect(s.selection, isNull);
    });

    testWidgets(
        'the Players view only selects: no handles, drags, keys, type chips '
        'or Remove', (tester) async {
      final s = await _pump(tester);
      final layout = s.dungeon.layout;
      final room = layout.roomsByNumber
          .firstWhere((r) => layout.openingsFor(r).isNotEmpty);
      final n = room.number;
      // Select the room on the map (focusing it), then switch views.
      await tester.tapAt(_cell(tester, room.x + 1, room.y + 1),
          kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(s.selectedRoom, n);
      s.setView(MapView.players);
      await tester.pumpAndSettle();
      final overlay = tester
          .widgetList<CustomPaint>(find.descendant(
              of: find.byKey(MapPane.editorKey),
              matching: find.byType(CustomPaint)))
          .map((c) => c.painter)
          .whereType<EditOverlayPainter>()
          .single;
      expect(overlay.showHandles, isFalse);
      final rect = s.dungeon.roomByNumber(n)!.room.rect;
      await _mouseDrag(tester, _cell(tester, room.x + 1, room.y + 1),
          _cell(tester, room.x + 3, room.y + 1));
      expect(s.dungeon.roomByNumber(n)!.room.rect, rect);
      expect(s.canUndo, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(s.dungeon.roomByNumber(n)!.room.rect, rect);
      expect(s.canUndo, isFalse);

      // A door's card: what it is, but no type chips or Remove.
      final o =
          layout.openingsFor(room).firstWhere((o) => o.type != DoorType.secret);
      s.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
      await tester.pumpAndSettle();
      expect(find.byKey(Inspector.selectionCardKey), findsOneWidget);
      expect(find.byKey(ValueKey('door-type-${o.type.name}')), findsNothing);
      expect(find.byKey(const ValueKey('remove-door')), findsNothing);
    });

    testWidgets('trap card names the square; Remove trap', (tester) async {
      final s = await _pump(tester);
      final trap = s.dungeon.layout.traps.first;
      s.setInspectorTab(InspectorTab.rooms);
      s.select(TrapSelection(0, trap));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('Trap at ${columnLabel(trap.x)}${trap.y + 1} · '),
          findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('remove-trap')));
      expect(s.dungeon.layout.traps, isNot(contains(trap)));
    });

    testWidgets('a trap clicked on the map opens its card on the Rooms tab',
        (tester) async {
      final s = await _pump(tester);
      expect(s.inspectorTab, InspectorTab.loot);
      final trap = s.dungeon.layout.traps.first;
      await tester.tapAt(_cell(tester, trap.x, trap.y),
          kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(s.selection, TrapSelection(0, trap));
      expect(s.inspectorTab, InspectorTab.rooms);
      expect(find.byKey(Inspector.selectionCardKey), findsOneWidget);
      // Escape on the focused map clears it.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(s.selection, isNull);
      expect(find.text(Inspector.noSelection), findsOneWidget);
    });

    testWidgets('stairs card: Go to floor', (tester) async {
      final s = await _pump(tester, session: _floors(3));
      s.setInspectorTab(InspectorTab.rooms);
      s.select(const StairsSelection(0, StairsDirection.down));
      await tester.pumpAndSettle();
      expect(find.textContaining('Stairs down · '), findsOneWidget);
      expect(find.textContaining('→ floor 2'), findsOneWidget);
      await _tap(tester, find.text('Go to floor 2'));
      expect(s.floorIndex, 1);
      s.select(const StairsSelection(1, StairsDirection.up));
      await tester.pumpAndSettle();
      expect(find.text('Stairs up · from floor 1'), findsOneWidget);
      await _tap(tester, find.text('Go to floor 1'));
      expect(s.floorIndex, 0);
    });

    testWidgets('Add room and Renumber rooms; rooms grouped by floor',
        (tester) async {
      final s = await _pump(tester, session: _floors(2));
      s.setInspectorTab(InspectorTab.rooms);
      await tester.pumpAndSettle();
      expect(find.text('FLOOR 1 · ROOMS 1–8'), findsOneWidget);
      expect(find.text('FLOOR 2 · ROOMS 9–16'), findsOneWidget);
      expect(find.text('Rooms · 16'), findsOneWidget);

      await _tap(tester, find.byKey(Inspector.addRoomKey));
      expect(s.dungeon.totalRooms, 17);
      expect(s.selectedRoom, 17);
      expect(s.dungeon.floorOf(17), 0);
      expect(find.byKey(const ValueKey('room-row-17')), findsOneWidget);

      // The Rooms list is DM-only editing too: hidden in the players view.
      s.setView(MapView.players);
      await tester.pumpAndSettle();
      expect(find.byKey(Inspector.renumberKey), findsNothing);
      expect(find.byKey(Inspector.addRoomKey), findsNothing);
      s.setView(MapView.dm);

      s.edit(const DeleteRoom(3));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(Inspector.renumberKey));
      final numbers = [
        for (final f in s.dungeon.floors)
          for (final r in f.roomsByNumber) r.number,
      ];
      expect(numbers, [for (var i = 1; i <= 16; i++) i]);
    });

    testWidgets('floor headings: one room, no rooms', (tester) async {
      final s = DungeonSession(started: true)
        ..startBlank(const DungeonParams(floors: 3));
      s.edit(const AddRoom(GridRect(1, 1, 3, 3)));
      s.setFloor(1);
      s.edit(const AddRoom(GridRect(1, 1, 3, 3)));
      s.setInspectorTab(InspectorTab.rooms);
      await _pump(tester, session: s);
      // As the all-floors PNG's headings say.
      expect(find.text('FLOOR 1 · ROOM 1'), findsOneWidget);
      expect(find.text('FLOOR 2 · ROOM 2'), findsOneWidget);
      expect(find.text('FLOOR 3 · NO ROOMS'), findsOneWidget);
    });

    testWidgets('Add room says why when the floor is full', (tester) async {
      final s = DungeonSession(started: true)
        ..startBlank(const DungeonParams(gridWidth: 10, gridHeight: 10));
      s.edit(const AddRoom(GridRect(0, 0, 10, 10)));
      s.select(null);
      s.setInspectorTab(InspectorTab.rooms);
      await _pump(tester, session: s);
      await _tap(tester, find.byKey(Inspector.addRoomKey));
      expect(find.text(Inspector.noSpaceRefusal), findsOneWidget);
      expect(s.dungeon.totalRooms, 1);
    });

    testWidgets('loot names room and floor with several floors',
        (tester) async {
      final s = await _pump(tester, session: _floors(2));
      final item = s.dungeon.loot.items
          .firstWhere((it) => s.dungeon.floorOf(it.roomNumber) == 1);
      expect(
          find.textContaining(' · Room ${item.roomNumber} · Floor 2',
              findRichText: true),
          findsWidgets);
      expect(find.text('R${item.roomNumber}'), findsNothing);
    });

    testWidgets('a blank map asks for rooms before loot', (tester) async {
      final s = DungeonSession(started: true)
        ..startBlank(const DungeonParams());
      await _pump(tester, session: s);
      expect(find.text(LootPanel.noRoomsText), findsOneWidget);
    });
  });

  group('generator panel', () {
    testWidgets('custom captions and the grid minimum', (tester) async {
      final s = await _pump(tester);
      expect(find.text(GeneratorPanel.generateCaption), findsOneWidget);
      final spot = firstFreeRect(s.dungeon.layout, 3, 3)!;
      expect(s.edit(AddRoom(spot)), isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(find.text(GeneratorPanel.customGenerateCaption), findsOneWidget);
      expect(
          find.textContaining(GeneratorPanel.dangerCustomNote,
              findRichText: true),
          findsOneWidget);
      // The drawing reaches the 25 × 25 edge, so the grid can't shrink.
      expect(s.minGrid.width, greaterThan(DungeonParams.minGrid));
      expect(find.textContaining('keeps your drawing'), findsOneWidget);
      // Below the minimum, typed widths and heights don't apply.
      final grid = (s.params.gridWidth, s.params.gridHeight);
      for (final (key, min) in [
        (GeneratorPanel.gridWidthKey, s.minGrid.width),
        (GeneratorPanel.gridHeightKey, s.minGrid.height),
      ]) {
        final field = find.descendant(
            of: find.byKey(key), matching: find.byType(TextField));
        for (final v in [min - 1, DungeonParams.minGrid]) {
          await tester.ensureVisible(field);
          await tester.enterText(field, '$v');
          await tester.pumpAndSettle();
          expect((s.params.gridWidth, s.params.gridHeight), grid,
              reason: '$key $v');
        }
      }
    });

    testWidgets('map check callouts: Show room, Go to floor', (tester) async {
      final s = DungeonSession(started: true)
        ..startBlank(const DungeonParams(floors: 2));
      s.edit(const AddRoom(GridRect(1, 1, 3, 3)));
      s.edit(const AddRoom(GridRect(10, 10, 3, 3)));
      s.select(null);
      await _pump(tester, session: s);
      expect(find.byKey(GeneratorPanel.mapCheckKey), findsOneWidget);
      expect(find.text("Floor 1: room 2 can't be reached from the entrance"),
          findsOneWidget);
      await _tap(tester, find.text('Show room 2'));
      expect(s.selectedRoom, 2);
      expect(s.inspectorTab, InspectorTab.rooms);
      // Already selected, but the tabs moved to another floor: Show room
      // goes back to its floor.
      s.setFloor(1);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Show room 2'));
      expect(s.floorIndex, 0);
      // The same for its row in the Rooms list.
      s.setFloor(1);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('room-row-2')));
      expect(s.floorIndex, 0);
      expect(s.selectedRoom, 2);

      s.setFloor(1);
      await tester.pumpAndSettle();
      expect(find.text('Floor 1 has no stairs down'), findsOneWidget);
      await _tap(tester, find.text('Go to floor 1'));
      expect(s.floorIndex, 0);
    });
  });

  group('top bar', () {
    testWidgets('seed chip: as generated, edited, blank', (tester) async {
      final semantics = tester.ensureSemantics();
      final s = await _pump(tester,
          session: DungeonSession(
              started: true, params: const DungeonParams(seed: 0x77FBFDAE)));
      expect(_label('Copy seed 77FB FDAE'), findsOneWidget);
      expect(find.text('·\u00a0edited'), findsNothing);
      expect(s.edit(AddRoom(firstFreeRect(s.dungeon.layout, 3, 3)!)),
          isA<EditApplied>());
      await tester.pumpAndSettle();
      expect(_label('Copy seed 77FB FDAE, map edited'), findsOneWidget);
      expect(find.text('· edited'), findsOneWidget);
      expect(find.byTooltip(SeedChip.editedTooltip), findsOneWidget);

      s.startBlank(const DungeonParams());
      await tester.pumpAndSettle();
      expect(find.byType(CustomMapLabel), findsOneWidget);
      expect(find.text('Custom map'), findsOneWidget);
      expect(find.byType(SeedChip), findsNothing);
      semantics.dispose();
    });

    testWidgets('Export offers Save all floors only with several floors',
        (tester) async {
      final s = await _pump(tester);
      await _tap(tester, find.text('Export'));
      expect(find.byKey(ExportMenu.saveKey), findsOneWidget);
      expect(find.byKey(ExportMenu.saveAllKey), findsNothing);
      await tester.tapAt(const Offset(700, 500));
      await tester.pumpAndSettle();

      s.apply(s.params.copyWith(floors: 2));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Export'));
      expect(find.text('Save map PNG (this floor)'), findsOneWidget);
      expect(find.text('Save all floors (PNG)'), findsOneWidget);
    });
  });

  testWidgets('landing: Blank map opens the editor on an empty map',
      (tester) async {
    final landing = await pumpLanding(tester, const Size(1280, 800));
    final before = landing.library.entries.length;
    await tester.tap(find.byKey(LandingTopBar.blankMapKey));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);
    final s = DungeonScope.read(tester.element(find.byType(EditorScreen)));
    expect(s.blankOrigin, isTrue);
    expect(s.dungeon.totalRooms, 0);
    expect(find.text('Custom map'), findsOneWidget);
    expect(landing.library.entries.length, before + 1);
  });

  testWidgets('Rules: the Floors field counts every floor in the gold line',
      (tester) async {
    await _pump(tester, size: const Size(1440, 1200));
    await tester.tap(find.text('House rules'));
    await tester.pumpAndSettle();
    expect(find.byType(HouseRulesScreen), findsOneWidget);
    String gold() => tester
        .widget<RichText>(find.descendant(
            of: find.byKey(const ValueKey('check-step-5')),
            matching: find.byType(RichText)))
        .text
        .toPlainText();
    expect(gold(), '6 × 8 × 25 = 1,200 gp');
    await _tap(tester, _label('More floors'));
    expect(gold(), '6 × 16 × 25 = 2,400 gp');
    expect(find.text('Rooms per floor'), findsOneWidget);
    await _tap(tester, _label('More floors'));
    expect(gold(), '6 × 24 × 25 = 3,600 gp');
  });
}
