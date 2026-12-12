import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/loot_sheet.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// One scripted pass through the example app's controls. Shared by the
// host-VM smoke test (fixed window sizes) and the integration test (the real
// Android and Linux builds), so both exercise exactly the same flow.
//
// [exerciseApp] picks the flow by window size, as the app does
// ([usesPhoneLayout]): on phone windows (narrower than kDesktopBreakpoint,
// or a phone in landscape) the phone flow (New dungeon form, map, room
// sheet, loot sheet), otherwise the desktop GeneratorScreen.
//
// Controls are found by semantics label, ValueKey or text, never by widget
// type, so the flow keeps working when a control's implementation changes.
// The session is read only to check what a control did.

/// Drives the app once, through the phone flow on a phone-sized window
/// ([usesPhoneLayout]) and through the desktop screen otherwise.
Future<void> exerciseApp(WidgetTester tester) async {
  final view = tester.view;
  if (usesPhoneLayout(view.physicalSize / view.devicePixelRatio)) {
    await exercisePhoneFlow(tester);
  } else {
    await exerciseDesktopFlow(tester);
  }
}

// ---------------------------------------------------------------------------
// Phone flow (Phone-Generate -> Phone-Map -> Phone-Room / Phone-Loot).

final _phoneFlow = find.byType(PhoneFlow);
final _phoneMap = find.byType(PhoneMapScreen);
final _phoneBody = find.byKey(NewDungeonScreen.bodyKey);

DungeonSession _phoneSession(WidgetTester tester) =>
    DungeonScope.read(tester.element(_phoneFlow));

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Scrolls the New dungeon body until [finder] is visible, then taps it.
Future<void> _tapInForm(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 120,
      scrollable: find
          .descendant(of: _phoneBody, matching: find.byType(Scrollable))
          .first);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Form -> Generate -> map -> a room -> close it -> loot sheet -> Reroll ->
/// system back twice (sheet, then map) -> the form -> Close -> the map.
Future<void> exercisePhoneFlow(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  expect(_phoneFlow, findsOneWidget);
  final session = _phoneSession(tester);

  // A session that has already shown a dungeon opens on the map; start
  // from the form either way.
  if (_phoneMap.evaluate().isNotEmpty) {
    await tester.tap(find.bySemanticsLabel('Back to settings'));
    await tester.pumpAndSettle();
  }
  expect(_phoneMap, findsNothing);
  expect(find.text('New dungeon'), findsOneWidget);

  // The form edits a draft: the stepper and footer follow, the session
  // does not.
  final start = session.params;
  await _tapInForm(tester, find.bySemanticsLabel('Raise challenge rating'));
  expect(session.params, start);
  expect(
      find.semantics
          .byPredicate(
              (n) => n.label == 'Challenge rating' && n.value.isNotEmpty)
          .evaluate()
          .single
          .value,
      '${start.cr + 1}');
  expect(find.bySemanticsLabel(RegExp(r'^Loot preview: score \d+')),
      findsOneWidget);

  // Generate: a new seed with the draft's settings, and the map.
  await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
  await tester.pumpAndSettle();
  expect(_phoneMap, findsOneWidget);
  expect(session.started, isTrue);
  expect(session.params.cr, start.cr + 1);
  expect(session.params.seed, isNot(start.seed));
  expect(find.text(session.dungeon.name), findsOneWidget);
  expect(find.text(session.dungeon.summary), findsOneWidget);

  // A room's semantics node opens its details (the sheet in portrait, the
  // side column in landscape).
  final roomNode =
      find.semantics.byLabel(RegExp(r'^Room \d+, ')).evaluate().first;
  final number =
      int.parse(RegExp(r'^Room (\d+),').firstMatch(roomNode.label)!.group(1)!);
  tester.semantics.tap(find.semantics.byLabel(roomNode.label));
  await tester.pumpAndSettle();
  expect(session.selectedRoom, number);
  final room = session.dungeon.layout.roomByNumber(number);
  expect(
      find.textContaining('${room.width}×${room.height} sq'), findsOneWidget);
  await tester.tap(find.bySemanticsLabel('Close room').last);
  await tester.pumpAndSettle();
  expect(session.selectedRoom, isNull);

  // The loot peek opens the loot sheet; Reroll keeps the seed.
  await tester.tap(find.bySemanticsLabel('Open loot sheet'));
  await tester.pumpAndSettle();
  expect(find.byType(LootSheet), findsOneWidget);
  final beforeReroll = session.params;
  // The sheet's body scrolls; on a landscape phone Reroll starts below it.
  final reroll = find.bySemanticsLabel(RegExp(r'^Reroll')).last;
  await tester.ensureVisible(reroll);
  await tester.pumpAndSettle();
  await tester.tap(reroll);
  await tester.pumpAndSettle();
  expect(session.params.seed, beforeReroll.seed);
  expect(session.params.lootNonce, beforeReroll.lootNonce + 1);

  // System back: the sheet, then the map, leaving the form with Close.
  await _systemBack(tester);
  expect(find.byType(LootSheet), findsNothing);
  expect(_phoneMap, findsOneWidget);
  await _systemBack(tester);
  expect(_phoneMap, findsNothing);
  expect(find.text('New dungeon'), findsOneWidget);
  final params = session.params;
  await tester.tap(find.bySemanticsLabel('Close'));
  await tester.pumpAndSettle();
  expect(_phoneMap, findsOneWidget);
  expect(session.params, params);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}

// ---------------------------------------------------------------------------
// Desktop flow: everything lives in one ListView, so each step scrolls its
// target into view first: widgets past the cache extent are not built at all
// (at 1280x720 the loot panel is not built until it is scrolled near).

final _list = find.byKey(GeneratorScreen.listKey);
final _scrollable =
    find.descendant(of: _list, matching: find.byType(Scrollable)).first;

DungeonSession _session(WidgetTester tester) =>
    DungeonScope.read(tester.element(_list));

DungeonParams _params(WidgetTester tester) => _session(tester).params;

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

Future<void> _tapLabel(WidgetTester tester, Pattern label) =>
    _tap(tester, find.bySemanticsLabel(label));

/// The meta line: "CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)".
Future<String> _meta(WidgetTester tester) async {
  await _toTop(tester);
  return tester.widget<Text>(find.byKey(const ValueKey('dungeon-meta'))).data!;
}

SemanticsFlags _flags(SemanticsNode node) =>
    node.getSemanticsData().flagsCollection;

/// The semantics node of a modifier switch row (label = its title).
SemanticsNode _switchNode(String title) => find.semantics
    .byPredicate(
        (n) => n.label == title && _flags(n).isToggled.toBoolOrNull() != null)
    .evaluate()
    .single;

bool _toggled(String title) =>
    _flags(_switchNode(title)).isToggled.toBoolOrNull()!;

bool _enabled(String title) =>
    _flags(_switchNode(title)).isEnabled.toBoolOrNull() ?? true;

/// The number a stepper shows (its value box: label + value).
Future<int> _stepperValue(WidgetTester tester, String key, String label) async {
  await _reveal(tester, find.byKey(ValueKey(key)));
  return int.parse(find.semantics
      .byPredicate((n) => n.label == label && n.value.isNotEmpty)
      .evaluate()
      .single
      .value);
}

Future<void> _toggle(WidgetTester tester, String key, String title) async {
  final row = find.byKey(ValueKey(key));
  await _reveal(tester, row);
  final before = _toggled(title);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(_toggled(title), !before, reason: '$title should flip');
}

/// Drives every control of the desktop [GeneratorScreen] once and checks
/// what each one is documented to do.
Future<void> exerciseDesktopFlow(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  final rules = _session(tester).rules;

  expect(
      find.semantics.byLabel(RegExp(r'^Dungeon map, ')).evaluate(), isNotEmpty);
  final start = _params(tester);
  final startMeta = await _meta(tester);
  expect(find.bySemanticsLabel('Copy seed ${formatSeed(start.seed)}'),
      findsOneWidget);

  // Challenge rating steps by one and is restored.
  await _tapLabel(tester, 'Raise challenge rating');
  expect(await _meta(tester), contains('CR ${start.cr + 1} '));
  expect(await _stepperValue(tester, 'stepper-cr', 'Challenge rating'),
      start.cr + 1);
  await _tapLabel(tester, 'Lower challenge rating');
  expect(_params(tester).cr, start.cr);
  expect(await _meta(tester), startMeta);

  // Rooms: more then fewer gets the very same dungeon back.
  await _tapLabel(tester, 'More rooms');
  expect(_params(tester).rooms, start.rooms + 1);
  expect(
      await _stepperValue(tester, 'stepper-rooms', 'Rooms'), start.rooms + 1);
  await _tapLabel(tester, 'Fewer rooms');
  expect(_params(tester), start);
  expect(await _meta(tester), startMeta);

  // The dice rolls within the size's [minRooms, maxRooms], never into the
  // stepper-only overflow.
  final band = rules.band(start.size);
  for (var i = 0; i < 6; i++) {
    await _tapLabel(tester, 'Roll a room count in range');
    final rooms = _params(tester).rooms;
    expect(rooms, inInclusiveRange(band.minRooms, band.maxRooms));
    expect(await _stepperValue(tester, 'stepper-rooms', 'Rooms'), rooms);
  }

  // Every size cell: summary, caption and room clamp follow it.
  for (final size in DungeonSize.values) {
    await _tapLabel(tester, SizePicker.semanticLabelFor(size, rules));
    final p = _params(tester);
    final b = rules.band(size);
    expect(p.size, size);
    expect(p.rooms, inInclusiveRange(b.minRooms, b.stepperMaxRooms));
    expect(await _meta(tester), contains(size.label));
    final caption = find.byKey(const ValueKey('size-caption'));
    await _reveal(tester, caption);
    expect(tester.widget<Text>(caption).data,
        '${size.label} · ${b.roomsLabel} rooms · ${b.itemsLabel} items');
  }

  // Every danger pill: summary and blurb follow it.
  for (final danger in Danger.values) {
    await _tap(tester, find.byKey(ValueKey('danger-${danger.name}')));
    expect(_params(tester).danger, danger);
    expect(await _meta(tester), contains(danger.label));
    final blurb = find.byKey(const ValueKey('danger-blurb'));
    await _reveal(tester, blurb);
    expect(tester.widget<Text>(blurb).data, danger.blurb);
  }

  // Modifiers. With a fighting danger, No combat is disabled and ignores
  // taps; Dead end and Boss flip.
  await _tap(tester, find.byKey(const ValueKey('danger-horde')));
  final noCombatRow = find.byKey(const ValueKey('modifier-no-combat'));
  await _reveal(tester, noCombatRow);
  expect(_enabled('No combat'), isFalse);
  expect(find.textContaining('Puzzle or Traps only'), findsOneWidget);
  await tester.tap(noCombatRow, warnIfMissed: false);
  await tester.pumpAndSettle();
  expect(_params(tester).noCombatApplies, isFalse);
  expect(_toggled('No combat'), isFalse);

  await _toggle(tester, 'modifier-dead-end', 'Dead end');
  expect(_params(tester).deadEnd, isTrue);
  await _toggle(tester, 'modifier-dead-end', 'Dead end');
  expect(_params(tester).deadEnd, isFalse);
  await _toggle(tester, 'modifier-boss', 'Boss in ending room');
  await _toggle(tester, 'modifier-boss', 'Boss in ending room');

  // Puzzle allows No combat; while it is on, Boss is off and disabled.
  await _tap(tester, find.byKey(const ValueKey('danger-puzzle')));
  await _reveal(tester, noCombatRow);
  expect(_enabled('No combat'), isTrue);
  await _toggle(tester, 'modifier-no-combat', 'No combat');
  expect(_params(tester).noCombatApplies, isTrue);
  expect(_enabled('Boss in ending room'), isFalse);
  expect(_toggled('Boss in ending room'), isFalse);
  expect(find.text('Off while No combat is on'), findsOneWidget);
  final bossBefore = _params(tester).boss;
  await tester.tap(find.byKey(const ValueKey('modifier-boss')),
      warnIfMissed: false);
  await tester.pumpAndSettle();
  expect(_params(tester).boss, bossBefore);
  await _toggle(tester, 'modifier-no-combat', 'No combat');
  expect(_enabled('Boss in ending room'), isTrue);
  expect(_toggled('Boss in ending room'), _params(tester).bossApplies);

  // Grid: we are at Gargantuan, so a 10×10 grid is crowded and the callout
  // offers the suggested size. Out-of-range input changes nothing.
  final width = find.byKey(const ValueKey('grid-width'));
  final height = find.byKey(const ValueKey('grid-height'));
  await _reveal(tester, width);
  await tester.enterText(width, '5');
  await tester.pumpAndSettle();
  expect(_params(tester).gridWidth, start.gridWidth);
  await tester.enterText(width, '10');
  await tester.pumpAndSettle();
  await tester.enterText(height, '10');
  await tester.pumpAndSettle();
  expect(_params(tester).gridWidth, 10);
  expect(_params(tester).gridHeight, 10);
  expect(await _meta(tester), contains('10×10'));
  final layout = _session(tester).dungeon.layout;
  expect(layout.crowded, isTrue);
  final suggested = suggestedGridSize(layout.requestedRooms);
  final message = find.text('Only ${layout.placedRooms} of '
      '${layout.requestedRooms} rooms fit on this grid.');
  await _reveal(tester, message);
  expect(message, findsOneWidget);
  await _tap(tester, find.text('Use $suggested×$suggested'));
  expect(_params(tester).gridWidth, suggested);
  expect(_params(tester).gridHeight, suggested);
  expect(find.byKey(const ValueKey('crowded-callout')), findsNothing);
  await _reveal(tester, width);
  expect(find.descendant(of: width, matching: find.text('$suggested')),
      findsOneWidget);
  tester.binding.focusManager.primaryFocus?.unfocus();
  await tester.pumpAndSettle();

  // Back to a Medium dungeon on a grid that fits a phone-width map, so every
  // room is on screen.
  await _tapLabel(
      tester, SizePicker.semanticLabelFor(DungeonSize.medium, rules));
  await _reveal(tester, width);
  await tester.enterText(width, '20');
  await tester.enterText(height, '20');
  await tester.pumpAndSettle();
  tester.binding.focusManager.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  expect(_params(tester).gridWidth, 20);

  // Tapping a room's semantics node selects it and opens its detail.
  await _toTop(tester);
  final roomNode =
      find.semantics.byLabel(RegExp(r'^Room \d+, ')).evaluate().first;
  final number =
      int.parse(RegExp(r'^Room (\d+),').firstMatch(roomNode.label)!.group(1)!);
  tester.semantics.tap(find.semantics.byLabel(roomNode.label));
  await tester.pumpAndSettle();
  expect(_session(tester).selectedRoom, number);
  expect(
      _flags(find.semantics.byLabel(roomNode.label).evaluate().single)
          .isSelected
          .toBoolOrNull(),
      isTrue);
  final room = _session(tester).dungeon.layout.roomByNumber(number);
  final dims = find.textContaining('${room.width}×${room.height} sq');
  await _reveal(tester, dims);
  expect(dims, findsOneWidget);

  // DM notes are stored per room in the session.
  final notes = find.text('DM notes');
  await _reveal(tester, notes);
  expect(notes, findsOneWidget);
  await tester.enterText(find.bySemanticsLabel(RegExp(r'^DM notes')), 'Ogre');
  await tester.pumpAndSettle();
  expect(_session(tester).notes[number], 'Ogre');
  tester.binding.focusManager.primaryFocus?.unfocus();
  await tester.pumpAndSettle();

  // Players view hides the DM details; DM view brings them back.
  await _tapLabel(tester, 'Players');
  expect(_session(tester).view, MapView.players);
  expect(find.text('DM notes'), findsNothing);
  expect(find.text(MapLegend.dmNote), findsNothing);
  await _tapLabel(tester, 'DM view');
  expect(_session(tester).view, MapView.dm);
  await _reveal(tester, notes);
  expect(notes, findsOneWidget);

  // Closing the room clears the selection.
  await _tapLabel(tester, 'Close room');
  expect(_session(tester).selectedRoom, isNull);
  expect(dims, findsNothing);

  // Reroll keeps the map and seed, and changes the loot nonce.
  final beforeReroll = _params(tester);
  final metaBeforeReroll = await _meta(tester);
  await _tapLabel(tester, RegExp(r'^Reroll'));
  expect(_params(tester).seed, beforeReroll.seed);
  expect(_params(tester).lootNonce, beforeReroll.lootNonce + 1);
  expect(await _meta(tester), metaBeforeReroll);

  // The header dice and the Generate button each roll a new seed, and the
  // seed chip follows.
  final seed1 = _params(tester).seed;
  await tester.tap(find.bySemanticsLabel('Generate'));
  await tester.pumpAndSettle();
  final seed2 = _params(tester).seed;
  expect(seed2, isNot(seed1));
  expect(_params(tester).lootNonce, 0);
  await _tapLabel(tester, 'Generate dungeon');
  final seed3 = _params(tester).seed;
  expect(seed3, isNot(seed2));
  await _toTop(tester);
  expect(
      find.bySemanticsLabel('Copy seed ${formatSeed(seed3)}'), findsOneWidget);

  // Copy seed puts it on the clipboard and confirms with a snack bar.
  String? clipboard;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      clipboard = (call.arguments as Map)['text'] as String?;
    }
    if (call.method == 'Clipboard.getData') return {'text': clipboard};
    return null;
  });
  addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  await _tapLabel(tester, 'Copy seed ${formatSeed(seed3)}');
  expect(clipboard, formatSeed(seed3));
  expect(find.text('Seed copied'), findsOneWidget);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}
