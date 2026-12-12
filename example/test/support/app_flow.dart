import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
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
// sheet, loot sheet), otherwise the desktop EditorScreen (Main.dc.html).
//
// Controls are found by semantics label, ValueKey or text, never by widget
// type, so the flow keeps working when a control's implementation changes.
// The session is read only to check what a control did.

/// Drives the app once, through the phone flow on a phone-sized window
/// ([usesPhoneLayout]) and through the desktop editor otherwise.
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
// Desktop editor (Main.dc.html): top bar, settings column, map pane and
// inspector, each in its own scroll view (or the map and inspector sharing
// one below 1280 px). Every widget is built up front, so each step only
// scrolls its target into view before tapping it.

final _editor = find.byType(EditorScreen);
final _metaText = find.byKey(const ValueKey('dungeon-meta'));

DungeonSession _session(WidgetTester tester) =>
    DungeonScope.read(tester.element(_editor));

DungeonParams _params(WidgetTester tester) => _session(tester).params;

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapLabel(WidgetTester tester, Pattern label) =>
    _tap(tester, find.bySemanticsLabel(label));

/// The meta line: "CR 6 · Large · 8 rooms · Horde · 25×25 (125×125 ft)".
String _meta(WidgetTester tester) => tester.widget<Text>(_metaText).data!;

/// The meta line for [d] built from its parameters (rooms: the ones placed,
/// fewer than asked for on a crowded grid), as Dungeon.meta words it.
String _metaFor(Dungeon d) => _metaOf(d.params, d.layout.placedRooms);

String _metaOf(DungeonParams p, int rooms) =>
    'CR ${p.cr} · ${p.size.label} · $rooms rooms · ${p.danger.label} · '
    '${p.gridWidth}×${p.gridHeight} '
    '(${p.gridWidth * 5}×${p.gridHeight * 5} ft)';

/// Checks the meta line against the session's parameters, and that the map
/// carries the same text in its label.
void _expectMeta(WidgetTester tester) {
  final meta = _meta(tester);
  expect(meta, _metaFor(_session(tester).dungeon));
  expect(find.semantics.byLabel('Dungeon map: $meta').evaluate(), isNotEmpty);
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
int _stepperValue(String label) => int.parse(find.semantics
    .byPredicate((n) => n.label == label && n.value.isNotEmpty)
    .evaluate()
    .single
    .value);

Future<void> _toggle(WidgetTester tester, String key, String title) async {
  final before = _toggled(title);
  await _tap(tester, find.byKey(ValueKey(key)));
  expect(_toggled(title), !before, reason: '$title should flip');
}

Future<void> _enterGrid(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await _show(tester, field);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void _unfocus(WidgetTester tester) =>
    tester.binding.focusManager.primaryFocus?.unfocus();

/// Drives the desktop [EditorScreen] at the current window size: every
/// generator control, a map room and the inspector, zoom, the seed chip,
/// Undo / Redo and Generate, checking the meta line after each change.
Future<void> exerciseDesktopFlow(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  expect(_editor, findsOneWidget);
  final session = _session(tester);
  final rules = session.rules;
  _expectMeta(tester);
  final start = _params(tester);
  expect(find.bySemanticsLabel('Copy seed ${formatSeed(start.seed)}'),
      findsOneWidget);

  // Challenge rating steps by one each way.
  await _tapLabel(tester, 'Raise challenge rating');
  expect(_params(tester).cr, start.cr + 1);
  expect(_stepperValue('Challenge rating'), start.cr + 1);
  _expectMeta(tester);
  await _tapLabel(tester, 'Lower challenge rating');
  expect(_params(tester).cr, start.cr);
  _expectMeta(tester);

  // Rooms: more then fewer gets the very same dungeon back.
  final startMeta = _meta(tester);
  await _tapLabel(tester, 'More rooms');
  expect(_params(tester).rooms, start.rooms + 1);
  expect(_stepperValue('Rooms'), start.rooms + 1);
  _expectMeta(tester);
  await _tapLabel(tester, 'Fewer rooms');
  expect(_params(tester), start);
  expect(_meta(tester), startMeta);

  // The dice rolls within the size's [minRooms, maxRooms], never into the
  // stepper-only overflow.
  final band = rules.band(start.size);
  for (var i = 0; i < 6; i++) {
    await _tapLabel(tester, 'Roll a room count in range');
    final rooms = _params(tester).rooms;
    expect(rooms, inInclusiveRange(band.minRooms, band.maxRooms));
    expect(_stepperValue('Rooms'), rooms);
    _expectMeta(tester);
  }

  // Every size cell: meta, caption and room clamp follow it.
  for (final size in DungeonSize.values) {
    await _tapLabel(tester, SizePicker.semanticLabelFor(size, rules));
    final p = _params(tester);
    final b = rules.band(size);
    expect(p.size, size);
    expect(p.rooms, inInclusiveRange(b.minRooms, b.stepperMaxRooms));
    _expectMeta(tester);
    expect(tester.widget<Text>(find.byKey(const ValueKey('size-caption'))).data,
        '${size.label} · ${b.roomsLabel} rooms · ${b.itemsLabel} items');
  }

  // Every danger pill: meta and blurb follow it.
  for (final danger in Danger.values) {
    await _tap(tester, find.byKey(ValueKey('danger-${danger.name}')));
    expect(_params(tester).danger, danger);
    _expectMeta(tester);
    expect(tester.widget<Text>(find.byKey(const ValueKey('danger-blurb'))).data,
        danger.blurb);
  }

  // Modifiers leave the meta line alone. With a fighting danger No combat
  // is disabled; Dead end flips.
  await _tap(tester, find.byKey(const ValueKey('danger-horde')));
  final noCombatRow = find.byKey(const ValueKey('modifier-no-combat'));
  await _show(tester, noCombatRow);
  expect(_enabled('No combat'), isFalse);
  await tester.tap(noCombatRow, warnIfMissed: false);
  await tester.pumpAndSettle();
  expect(_params(tester).noCombatApplies, isFalse);
  final metaBeforeModifier = _meta(tester);
  await _toggle(tester, 'modifier-dead-end', 'Dead end');
  expect(_params(tester).deadEnd, isTrue);
  expect(_meta(tester), metaBeforeModifier);
  await _toggle(tester, 'modifier-dead-end', 'Dead end');
  expect(_params(tester).deadEnd, isFalse);

  // Puzzle allows No combat; while it is on, Boss is off and disabled.
  await _tap(tester, find.byKey(const ValueKey('danger-puzzle')));
  expect(_enabled('No combat'), isTrue);
  await _toggle(tester, 'modifier-no-combat', 'No combat');
  expect(_enabled('Boss in ending room'), isFalse);
  expect(_toggled('Boss in ending room'), isFalse);
  await _toggle(tester, 'modifier-no-combat', 'No combat');
  expect(_enabled('Boss in ending room'), isTrue);
  _expectMeta(tester);

  // Grid width: out-of-range input changes nothing, 30 applies. We are at
  // Gargantuan, so a 10×10 grid is crowded and the callout fixes it.
  final gridBefore = _params(tester).gridWidth;
  await _enterGrid(tester, 'grid-width', '5');
  expect(_params(tester).gridWidth, gridBefore);
  await _enterGrid(tester, 'grid-width', '30');
  expect(_params(tester).gridWidth, 30);
  _expectMeta(tester);
  await _enterGrid(tester, 'grid-width', '10');
  await _enterGrid(tester, 'grid-height', '10');
  _expectMeta(tester);
  final layout = _session(tester).dungeon.layout;
  expect(layout.crowded, isTrue);
  final suggested = suggestedGridSize(layout.requestedRooms);
  await _tap(tester, find.text('Use $suggested×$suggested'));
  expect(_params(tester).gridWidth, suggested);
  expect(_params(tester).gridHeight, suggested);
  expect(find.byKey(const ValueKey('crowded-callout')), findsNothing);
  _expectMeta(tester);
  _unfocus(tester);
  await tester.pumpAndSettle();

  // Back to the default Large 25×25 dungeon shape.
  await _tapLabel(
      tester, SizePicker.semanticLabelFor(DungeonSize.large, rules));
  await _enterGrid(tester, 'grid-width', '25');
  await _enterGrid(tester, 'grid-height', '25');
  _unfocus(tester);
  await tester.pumpAndSettle();
  _expectMeta(tester);

  // A pointer tap on a room selects it and opens the Rooms tab with its
  // card and its row highlighted. Take the room nearest the map's top
  // left corner, which is on screen at every desktop size.
  final mapFinder = find.byKey(MapPane.mapKey);
  await _show(tester, mapFinder);
  final map = tester.widget<DungeonMap>(mapFinder);
  final rooms = [..._session(tester).dungeon.layout.rooms]..sort((a, b) =>
      (a.x + a.y + (a.width + a.height) / 2)
          .compareTo(b.x + b.y + (b.width + b.height) / 2));
  final room = rooms.first;
  final cell = map.cellSize;
  await tester.tapAt(tester.getTopLeft(mapFinder) +
      Offset(DungeonMap.gutterLeft + (room.x + room.width / 2) * cell,
          DungeonMap.gutterTop + (room.y + room.height / 2) * cell));
  await tester.pumpAndSettle();
  final n = room.number;
  expect(_session(tester).selectedRoom, n);
  expect(_session(tester).inspectorTab, InspectorTab.rooms);
  expect(find.byKey(ValueKey('room-detail-$n')), findsOneWidget);
  expect(find.textContaining('${room.width}×${room.height} squares'),
      findsWidgets);
  final rowNode = find.semantics
      .descendant(
        of: find.semantics.byLabel('Loot and rooms'),
        matching: find.semantics.byLabel(RegExp('^Room $n, ')),
      )
      .evaluate()
      .single;
  expect(_flags(rowNode).isSelected.toBoolOrNull(), isTrue);

  // DM notes are stored per room.
  final notes = find.bySemanticsLabel(RegExp(r'^DM notes'));
  await _show(tester, notes);
  await tester.enterText(notes, 'Ogre');
  await tester.pumpAndSettle();
  expect(_session(tester).notes[n], 'Ogre');
  _unfocus(tester);
  await tester.pumpAndSettle();

  // Zoom in, out and back to 100%.
  final zoomIn = find.bySemanticsLabel('Zoom in');
  final zoomOut = find.bySemanticsLabel('Zoom out');
  await _tap(tester, zoomIn);
  expect(find.text('125%'), findsOneWidget);
  expect(tester.widget<DungeonMap>(mapFinder).cellSize, greaterThan(cell));
  await _tap(tester, zoomOut);
  await _tap(tester, zoomOut);
  expect(find.text('75%'), findsOneWidget);
  expect(tester.widget<DungeonMap>(mapFinder).cellSize, lessThan(cell));
  await _tapLabel(tester, 'Reset zoom');
  expect(find.text('100%'), findsOneWidget);
  expect(tester.widget<DungeonMap>(mapFinder).cellSize, cell);

  // Players view hides the DM notes; DM view brings them back.
  await _tap(tester, find.text('Players'));
  expect(_session(tester).view, MapView.players);
  expect(find.text('DM notes'), findsNothing);
  await _tap(tester, find.text('DM view'));
  expect(find.text('DM notes'), findsOneWidget);

  // The Loot tab and its Reroll: same map and seed, a new loot nonce.
  await _tap(tester, find.text('Loot'));
  final beforeReroll = _params(tester);
  await _tapLabel(tester, RegExp(r'^Reroll'));
  expect(_params(tester).seed, beforeReroll.seed);
  expect(_params(tester).lootNonce, beforeReroll.lootNonce + 1);
  _expectMeta(tester);

  // Copy seed puts it on the clipboard.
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
  final seed = _params(tester).seed;
  await _tapLabel(tester, 'Copy seed ${formatSeed(seed)}');
  expect(clipboard, formatSeed(seed));
  expect(find.text('Seed copied'), findsOneWidget);

  // Undo steps back one change, Redo returns the identical dungeon.
  final metaBeforeUndo = _meta(tester);
  final paramsBeforeUndo = _params(tester);
  await _tapLabel(tester, 'Undo');
  expect(_params(tester), isNot(paramsBeforeUndo));
  _expectMeta(tester);
  await _tapLabel(tester, 'Redo');
  expect(_params(tester), paramsBeforeUndo);
  expect(_meta(tester), metaBeforeUndo);
  expect(
      find.bySemanticsLabel('Copy seed ${formatSeed(seed)}'), findsOneWidget);

  // Generate rolls a new seed, keeps the settings and clears the selection.
  await _tapLabel(tester, 'Generate dungeon');
  final generated = _params(tester);
  expect(generated.seed, isNot(seed));
  expect(generated.copyWith(seed: seed, lootNonce: paramsBeforeUndo.lootNonce),
      paramsBeforeUndo);
  expect(_session(tester).selectedRoom, isNull);
  _expectMeta(tester);
  expect(find.bySemanticsLabel('Copy seed ${formatSeed(generated.seed)}'),
      findsOneWidget);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}
