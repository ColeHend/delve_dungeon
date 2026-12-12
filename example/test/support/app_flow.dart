import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// One scripted pass through the example app's controls. Shared by the
// host-VM smoke test (fixed window sizes) and the integration test (the real
// Android and Linux builds), so both exercise exactly the same flow.
//
// Everything lives in one ListView, so each step scrolls its target into view
// first: widgets past the cache extent are not built at all.

final _scrollable = find.byType(Scrollable).first;

Future<void> _toTop(WidgetTester tester) async {
  final position = tester.state<ScrollableState>(_scrollable).position;
  position.jumpTo(position.minScrollExtent);
  await tester.pump();
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await _toTop(tester);
  await tester.scrollUntilVisible(finder, 300, scrollable: _scrollable);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// "CR 4 · Medium · 5 rooms · Mixed · seed 77FB·FDAE"
Future<String> _summary(WidgetTester tester) async {
  await _toTop(tester);
  return tester.widget<Text>(find.textContaining(' · seed ')).data!;
}

int _cr(String s) => int.parse(RegExp(r'CR (\d+)').firstMatch(s)!.group(1)!);
int _rooms(String s) => int.parse(RegExp(r'(\d+) rooms').firstMatch(s)!.group(1)!);
String _seed(String s) => s.substring(s.indexOf('seed ') + 5);

Future<void> _toggle(WidgetTester tester, String title) async {
  final tile = find.widgetWithText(SwitchListTile, title);
  // Reveal first: a tile past the list's cache extent is not built, so it
  // cannot even be read until it has been scrolled near the viewport.
  await _reveal(tester, tile);
  final before = tester.widget<SwitchListTile>(tile).value;
  await tester.tap(tile);
  await tester.pumpAndSettle();
  expect(tester.widget<SwitchListTile>(tile).value, !before,
      reason: '$title should flip');
}

/// Drives every control once and checks what each one is documented to do.
Future<void> exerciseApp(WidgetTester tester) async {
  expect(find.byType(DungeonMap), findsOneWidget);
  final start = await _summary(tester);

  // Challenge rating steps by one and is restored.
  await _tap(tester, find.byTooltip('Raise Challenge rating'));
  expect(_cr(await _summary(tester)), _cr(start) + 1);
  await _tap(tester, find.byTooltip('Lower Challenge rating'));
  expect(_cr(await _summary(tester)), _cr(start));

  // Rooms: raising then lowering gets the very same dungeon back.
  await _tap(tester, find.byTooltip('Raise Rooms'));
  expect(_rooms(await _summary(tester)), greaterThanOrEqualTo(_rooms(start)));
  await _tap(tester, find.byTooltip('Lower Rooms'));
  expect(await _summary(tester), start);

  // Every danger chip and every size segment shows up in the summary.
  for (final danger in Danger.values) {
    await _tap(tester, find.widgetWithText(ChoiceChip, danger.label));
    expect(await _summary(tester), contains(danger.label));
  }
  for (final size in DungeonSize.values) {
    await _tap(tester, find.byTooltip(size.label));
    expect(await _summary(tester), contains(size.label));
  }

  // Switches flip (Boss is disabled while No combat is on, so only toggle it
  // when it is enabled).
  await _toggle(tester, 'Dead end');
  await _toggle(tester, 'Dead end');
  final boss = find.widgetWithText(SwitchListTile, 'Boss in ending room');
  await _reveal(tester, boss);
  if (tester.widget<SwitchListTile>(boss).onChanged != null) {
    await _toggle(tester, 'Boss in ending room');
  }

  // Reroll keeps the map and seed.
  final beforeReroll = await _summary(tester);
  await _tap(tester, find.text('Reroll items'));
  expect(await _summary(tester), beforeReroll);

  // Players view hides the DM details and the tooltip flips.
  await _tap(tester, find.byTooltip('Show players view'));
  expect(find.byTooltip('Show DM view'), findsOneWidget);
  await _tap(tester, find.byTooltip('Show DM view'));
  expect(find.byTooltip('Show players view'), findsOneWidget);

  // Tapping the topmost room opens its card.
  await _reveal(tester, find.byType(DungeonMap));
  final map = tester.widget<DungeonMap>(find.byType(DungeonMap));
  final room = map.layout.rooms
      .reduce((a, b) => a.centerY <= b.centerY ? a : b);
  final left = map.showCoordinates ? DungeonMap.gutterLeft : 0.0;
  final top = map.showCoordinates ? DungeonMap.gutterTop : 0.0;
  await tester.tapAt(tester.getTopLeft(find.byType(DungeonMap)) +
      Offset(left + (room.centerX + 0.5) * map.cellSize,
          top + (room.centerY + 0.5) * map.cellSize));
  await tester.pumpAndSettle();
  final card = find.textContaining('${room.width}×${room.height} squares');
  await tester.scrollUntilVisible(card, 300, scrollable: _scrollable);
  expect(card, findsOneWidget);

  // Generate rolls a new seed.
  final seedBefore = _seed(await _summary(tester));
  await _tap(tester, find.byTooltip('Generate'));
  expect(_seed(await _summary(tester)), isNot(seedBefore));

  expect(tester.takeException(), isNull);
}
