import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../support/app_flow.dart';

// The phone map screen (Phone-Map.dc.html) with its room sheet
// (Phone-Room.dc.html), loot sheet (Phone-Loot.dc.html) and More menu, on
// the artboards' sample dungeon: seed 2237996292, Medium, CR 4, 5 rooms,
// Mixed.

const _params = DungeonParams(
  seed: 2237996292,
  size: DungeonSize.medium,
  cr: 4,
  rooms: 5,
  danger: Danger.mixed,
  boss: false,
);

class _Harness {
  late DungeonSession session;
  final exporter = FakeMapExporter();
  int backs = 0;
}

Future<_Harness> _pump(WidgetTester tester, Size size,
    {DungeonParams params = _params}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final h = _Harness()..session = DungeonSession(params: params, started: true);
  addTearDown(h.session.dispose);
  await tester.pumpWidget(DungeonScope(
    session: h.session,
    child: MapExporterScope(
      exporter: h.exporter,
      child: MaterialApp(
        theme: delveTheme(),
        home: PhoneMapScreen(onBack: () => h.backs++),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return h;
}

Future<void> _tapRoom(WidgetTester tester, int n) async {
  tester.semantics.tap(find.semantics.byLabel(RegExp('^Room $n, ')));
  await tester.pumpAndSettle();
}

Future<void> _tapLabel(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label).last);
  await tester.pumpAndSettle();
}

final _roomDetail =
    find.byWidgetPredicate((w) => w is RoomDetail, skipOffstage: false);

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [Size(390, 844), Size(360, 800)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('header, view toggle and map at $name', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester, size);
      final d = h.session.dungeon;

      expect(find.text(d.name), findsOneWidget);
      expect(find.text('CR 4 · Medium · 5 rooms · Mixed'), findsOneWidget);
      expect(find.text('${d.layout.width} × ${d.layout.height} · 5 ft'),
          findsOneWidget);
      expect(
          find.text('Tap a room to open it. Pinch to zoom.'), findsOneWidget);
      expect(find.bySemanticsLabel('Open loot sheet'), findsOneWidget);
      expect(find.bySemanticsLabel('Map tools'), findsOneWidget);

      // The map is a square no wider than the screen less 2 x 20 px.
      final map = tester.getSize(find.byKey(PhoneMapScreen.mapKey));
      expect(map.width, map.height);
      expect(map.width, lessThanOrEqualTo(size.width - 40));
      if (size.width == 390) expect(map.width, 350);

      // DM view | Players drives the session.
      expect(h.session.view, MapView.dm);
      await tester.tap(find.text('Players'));
      await tester.pumpAndSettle();
      expect(h.session.view, MapView.players);
      await tester.tap(find.text('DM view'));
      await tester.pumpAndSettle();
      expect(h.session.view, MapView.dm);

      // Back to settings.
      await _tapLabel(tester, 'Back to settings');
      expect(h.backs, 1);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('room sheet opens, switches and closes at $name',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester, size);

      expect(_roomDetail, findsNothing);
      await _tapRoom(tester, 5);
      expect(h.session.selectedRoom, 5);
      expect(find.byKey(const ValueKey('room-detail-5')), findsOneWidget);
      // Title and the first purpose chip both read "Final vault".
      expect(find.text('Final vault'), findsWidgets);
      expect(find.textContaining('3×7 sq'), findsOneWidget);
      // Phone-Room shows no peek (it keeps its space, hidden).
      expect(find.semantics.byLabel('Open loot sheet').evaluate(), isEmpty);
      // The sheet is 376 px tall and pinned to the bottom.
      final sheetRect = tester.getRect(find
          .ancestor(of: _roomDetail, matching: find.byType(DelveSheetSurface))
          .first);
      expect(sheetRect.bottom, size.height);
      expect(sheetRect.height, closeTo(375, 1)); // 376 less the 1 px edge
      // The map above it stays tappable: room 3 switches the sheet.
      await _tapRoom(tester, 3);
      expect(h.session.selectedRoom, 3);
      expect(find.byKey(const ValueKey('room-detail-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('room-detail-5')), findsNothing);

      // Close room.
      await _tapLabel(tester, 'Close room');
      expect(h.session.selectedRoom, isNull);
      expect(_roomDetail, findsNothing);
      expect(find.bySemanticsLabel('Open loot sheet'), findsOneWidget);

      // System back closes the sheet first and does not leave the screen.
      await _tapRoom(tester, 5);
      expect(h.session.selectedRoom, 5);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(h.session.selectedRoom, isNull);
      expect(_roomDetail, findsNothing);
      expect(find.byType(PhoneMapScreen), findsOneWidget);

      // Swiping the sheet's top down closes it too.
      await _tapRoom(tester, 5);
      await tester.drag(
          find.bySemanticsLabel('Close room'), const Offset(0, 250),
          warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(h.session.selectedRoom, isNull);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('loot sheet and regenerate at $name', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester, size);
      final seed = h.session.params.seed;

      await _tapLabel(tester, 'Open loot sheet');
      expect(find.text('Loot'), findsWidgets);
      expect(find.text('LOOT SCORE'), findsOneWidget);
      final sheet = tester.getRect(find
          .ancestor(
              of: find.text('LOOT SCORE'),
              matching: find.byType(DelveSheetSurface))
          .first);
      // 712 of 844, less the 1 px top edge.
      expect(sheet.height, closeTo(size.height * 712 / 844 - 1, 1));
      expect(sheet.bottom, size.height);

      // Reroll keeps the seed and bumps the loot nonce, in place.
      await tester.ensureVisible(find.text('Reroll'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reroll'));
      await tester.pumpAndSettle();
      expect(h.session.params.seed, seed);
      expect(h.session.params.lootNonce, 1);
      final after = h.session.dungeon.loot.items.map((i) => i.name).toList();
      expect(find.text('LOOT SCORE'), findsOneWidget);
      for (final name in after.toSet()) {
        expect(find.text(name), findsWidgets, reason: '$name after reroll');
      }

      // Close.
      await _tapLabel(tester, 'Close');
      expect(find.text('LOOT SCORE'), findsNothing);

      // System back closes it as well.
      await _tapLabel(tester, 'Open loot sheet');
      expect(find.text('LOOT SCORE'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('LOOT SCORE'), findsNothing);
      expect(find.byType(PhoneMapScreen), findsOneWidget);

      // Regenerate rolls a new seed.
      await _tapLabel(tester, 'Regenerate');
      expect(h.session.params.seed, isNot(seed));
      expect(find.text(h.session.dungeon.name), findsOneWidget);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('More menu at $name', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester, size);
      final seedText = formatSeed(h.session.params.seed);

      String? clipboard;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      // Copy seed.
      await _tapLabel(tester, 'More actions');
      await _tapLabel(tester, SeedChip.semanticLabelFor(h.session.params.seed));
      expect(clipboard, seedText);
      expect(find.text('Seed copied'), findsOneWidget);
      expect(find.text('Map style'), findsNothing);

      // Map style.
      await _tapLabel(tester, 'More actions');
      expect(find.text('Map style'), findsOneWidget);
      await tester.tap(find.text('Night'));
      await tester.pumpAndSettle();
      expect(h.session.palette, MapPalette.night);
      await tester.tap(find.text('Parchment'));
      await tester.pumpAndSettle();
      expect(h.session.palette, MapPalette.parchment);

      // Show coordinates: the map keeps its square, the cells shrink.
      final cellBefore = tester.widget<DungeonMap>(find.byType(DungeonMap));
      expect(cellBefore.showCoordinates, isFalse);
      await _tapLabel(tester, 'Show coordinates');
      expect(h.session.phoneCoordinates, isTrue);
      final on = tester.widget<DungeonMap>(find.byType(DungeonMap));
      expect(on.showCoordinates, isTrue);
      expect(on.cellSize, lessThan(cellBefore.cellSize));
      final mapSize = tester.getSize(find.byType(DungeonMap));
      final box = tester.getSize(find.byKey(PhoneMapScreen.mapKey));
      expect(mapSize.width, lessThanOrEqualTo(box.width));
      expect(mapSize.height, lessThanOrEqualTo(box.height));
      await _tapLabel(tester, 'Show coordinates');
      expect(h.session.phoneCoordinates, isFalse);

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  for (final size in const [
    Size(390, 844),
    Size(360, 640),
    Size(844, 390),
    Size(640, 360),
  ]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('no overflow at $name, room sheet open and closed',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester, size);
      expect(tester.takeException(), isNull);

      final map = tester.getRect(find.byKey(PhoneMapScreen.mapKey));
      expect(map.width, map.height);
      expect(map.width, lessThanOrEqualTo(size.width - 40));
      expect(map.bottom, lessThanOrEqualTo(size.height));
      // The tool dock and the peek do not overlap.
      final tools = tester.getRect(find.bySemanticsLabel('Map tools'));
      final peek = tester.getRect(find.bySemanticsLabel('Open loot sheet'));
      final landscape = size.width > size.height;
      if (landscape) {
        // Map on the left, the side column to its right.
        expect(tools.left, greaterThan(map.right));
        expect(peek.left, greaterThan(map.right));
      } else {
        expect(tools.bottom, lessThanOrEqualTo(peek.top));
        expect(tools.top, greaterThan(map.bottom));
      }

      await _tapRoom(tester, 5);
      expect(find.byKey(const ValueKey('room-detail-5')), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (landscape) {
        // The room replaces the side column's content; no bottom sheet.
        expect(find.byKey(const ValueKey('phone-room-column')), findsOneWidget);
        expect(
            find.ancestor(
                of: _roomDetail, matching: find.byType(DelveSheetSurface)),
            findsNothing);
      } else {
        // The sheet never covers the header.
        final sheet = tester.getRect(find
            .ancestor(of: _roomDetail, matching: find.byType(DelveSheetSurface))
            .first);
        expect(sheet.top, greaterThanOrEqualTo(PhoneMapScreen.headerHeight));
      }

      // The keyboard lifts the sheet; nothing overflows.
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (!landscape) {
        final lifted = tester.getRect(find
            .ancestor(of: _roomDetail, matching: find.byType(DelveSheetSurface))
            .first);
        expect(lifted.bottom, closeTo(size.height * 0.6, 0.5));
        expect(lifted.top, greaterThanOrEqualTo(PhoneMapScreen.headerHeight));
      }
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      await _tapLabel(tester, 'Close room');
      await _tapLabel(tester, 'Open loot sheet');
      expect(find.text('LOOT SCORE'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tapLabel(tester, 'More actions');
      expect(find.text('Map style'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(h.session.selectedRoom, isNull);
      semantics.dispose();
    });
  }

  testWidgets('DM notes keep focus and text when the keyboard opens',
      (tester) async {
    // On a device the keyboard opens after the tap: the inset arrives once
    // the field already has focus. The sheet must not remount the field.
    const size = Size(390, 844);
    final h = await _pump(tester, size);
    await _tapRoom(tester, 5);
    final field =
        find.descendant(of: _roomDetail, matching: find.byType(EditableText));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'Two ghouls');
    await tester.pump();
    final state = tester.state<EditableTextState>(field);
    expect(state.widget.focusNode.hasFocus, isTrue);

    tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    // The same field, still focused, still holding the text.
    expect(tester.state<EditableTextState>(field), same(state));
    expect(state.widget.focusNode.hasFocus, isTrue);
    expect(state.textEditingValue.text, 'Two ghouls');
    expect(h.session.notes[5], 'Two ghouls');
    expect(tester.takeException(), isNull);
  });

  testWidgets('More menu House rules row opens the page', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await _pump(tester, const Size(390, 844));
    await _tapLabel(tester, 'More actions');
    final row = find.byKey(const ValueKey('more-house-rules'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(find.text('House rules'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(MoreMenu), findsNothing);
    expect(find.byType(HouseRulesScreen), findsOneWidget);
    await _tapLabel(tester, 'Back');
    expect(find.byType(HouseRulesScreen), findsNothing);
    expect(find.byType(PhoneMapScreen), findsOneWidget);
    expect(h.backs, 0);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('More menu share rows at 390x844', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await _pump(tester, const Size(390, 844));
    final clip = FakeClipboard.install(tester);
    final start = h.session.params;
    final startSummary = h.session.dungeon.summary;

    Future<void> tapRow(String key) async {
      await _tapLabel(tester, 'More actions');
      final row = find.byKey(ValueKey(key));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    // Every row, the old ones kept, in order.
    await _tapLabel(tester, 'More actions');
    final rows = [
      'Copy seed',
      'Copy share code',
      'Paste share code',
      'Share map image',
      'Map style',
      'Show coordinates',
    ];
    for (final r in rows) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    for (var i = 1; i < rows.length; i++) {
      expect(tester.getTopLeft(find.text(rows[i])).dy,
          greaterThan(tester.getTopLeft(find.text(rows[i - 1])).dy));
    }
    for (final key in [
      'more-copy-share-code',
      'more-paste-share-code',
      'more-save-map'
    ]) {
      expect(tester.getSize(find.byKey(ValueKey(key))).height,
          greaterThanOrEqualTo(52));
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Copy share code closes the sheet and copies.
    await tapRow('more-copy-share-code');
    expect(find.text('Map style'), findsNothing);
    expect(find.text(kShareCodeCopied), findsOneWidget);
    expect((ShareCode.parse(clip.text!)! as ShareCodeContent).params, start);

    // A new dungeon, then Paste share code brings the copied one back.
    await _tapLabel(tester, 'Regenerate');
    expect(h.session.params, isNot(start));
    await tapRow('more-paste-share-code');
    expect(find.text(kDungeonLoaded), findsOneWidget);
    expect(h.session.params, start);
    expect(h.session.dungeon.summary, startSummary);
    expect(find.text(h.session.dungeon.name), findsOneWidget);

    // Garbage: the error, nothing changes.
    clip.text = 'not a code';
    await tapRow('more-paste-share-code');
    expect(find.text(kNotAShareCode), findsOneWidget);
    expect(h.session.params, start);

    // Share map image (Android): the sheet closes, the fake gets the PNG.
    h.exporter.outcome = ExportOutcome.shared;
    await _tapLabel(tester, 'More actions');
    final save = find.byKey(const ValueKey('more-save-map'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tapAndWaitForExport(tester, save, h.exporter);
    expect(find.text('Map style'), findsNothing);
    expect(find.text(kMapShared), findsOneWidget);
    final layout = h.session.dungeon.layout;
    expect(pngSize(h.exporter.calls.single.bytes),
        (layout.width * 48, layout.height * 48));
    expect(h.exporter.calls.single.suggestedName,
        mapFileName(h.session.dungeon.name));

    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('More menu says Save map PNG off Android and iOS',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await _pump(tester, const Size(390, 844));
      await _tapLabel(tester, 'More actions');
      expect(find.text('Save map PNG'), findsOneWidget);
      expect(find.text('Share map image'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(mapImageRowLabel(), 'Share map image');
    debugDefaultTargetPlatformOverride = null;
    expect(mapImageRowLabel(), 'Share map image', reason: 'tests: Android');
  });

  testWidgets('crowded grid shows the warning instead of the hint',
      (tester) async {
    final h = await _pump(tester, const Size(390, 844),
        params: _params.copyWith(
            rooms: 8,
            gridWidth: DungeonParams.minGrid,
            gridHeight: DungeonParams.minGrid));
    final layout = h.session.dungeon.layout;
    expect(layout.crowded, isTrue, reason: '8 rooms on a 10×10 grid');
    final n = suggestedGridSize(layout.requestedRooms);
    expect(
        find.text('Only ${layout.placedRooms} of ${layout.requestedRooms} '
            'rooms fit. Try a $n×$n grid.'),
        findsOneWidget);
    expect(find.text('Tap a room to open it. Pinch to zoom.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deeper floor short of rooms shows the warning',
      (tester) async {
    final h = await _pump(tester, const Size(390, 844),
        params: const DungeonParams(
            floors: 3, rooms: 10, gridWidth: 20, gridHeight: 20));
    final d = h.session.dungeon;
    expect(d.layout.crowded, isFalse);
    expect(d.crowded, isTrue);
    final n = suggestedGridSize(10);
    expect(find.text('Only ${d.totalRooms} of 30 rooms fit. Try a $n×$n grid.'),
        findsOneWidget);
    expect(find.text('Tap a room to open it. Pinch to zoom.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an open room swaps in the Phone-Room header', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await _pump(tester, const Size(390, 844));
    final d = h.session.dungeon;
    expect(find.bySemanticsLabel('Regenerate'), findsOneWidget);

    await _tapRoom(tester, 5);
    // Phone-Room.dc.html lines 20-32: Back to map, no Regenerate or More,
    // no grid label; the covered dock leaves the semantics tree.
    expect(find.bySemanticsLabel('Back to map'), findsOneWidget);
    expect(find.bySemanticsLabel('Regenerate'), findsNothing);
    expect(find.bySemanticsLabel('More actions'), findsNothing);
    expect(find.text('${d.layout.width} × ${d.layout.height} · 5 ft'),
        findsNothing);
    expect(find.semantics.byLabel('Draw room'), findsNothing);

    await _tapLabel(tester, 'Back to map');
    expect(h.session.selectedRoom, isNull);
    expect(h.backs, 0);
    expect(find.bySemanticsLabel('Regenerate'), findsOneWidget);
    semantics.dispose();
  });
}
