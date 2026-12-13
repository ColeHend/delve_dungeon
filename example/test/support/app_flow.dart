import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/map_pane.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/phone/floor_sheet.dart';
import 'package:delve_dungeon_example/phone/loot_sheet.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:delve_dungeon_example/phone/room_sheet.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/gestures.dart';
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

// ---------------------------------------------------------------------------
// Shared helpers for the share-code and map export steps.

/// An in-memory system clipboard: answers Clipboard.setData / getData on
/// the platform channel (every other platform call gets null). [install]
/// removes it again at the end of the test.
class FakeClipboard {
  FakeClipboard._();

  /// What the clipboard holds.
  String? text;

  /// Installs a fake clipboard holding [text] for the current test.
  static FakeClipboard install(WidgetTester tester, {String? text}) {
    final clip = FakeClipboard._()..text = text;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clip.text = (call.arguments as Map)['text'] as String?;
      }
      // An empty clipboard answers null, as the platforms do.
      if (call.method == 'Clipboard.getData') {
        return clip.text == null ? null : {'text': clip.text};
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return clip;
  }
}

/// Width and height from a PNG's IHDR chunk.
(int, int) pngSize(Uint8List png) {
  expect(png.sublist(1, 4), 'PNG'.codeUnits, reason: 'not a PNG');
  final data = ByteData.sublistView(png);
  return (data.getUint32(16), data.getUint32(20));
}

/// Taps [finder], which starts a map export, and waits until [exporter]
/// has been called, then settles.
///
/// Rendering the PNG needs the engine (see renderDungeonMapPng): the tap
/// and the app's code stay in the test's fake-async zone, and between
/// frames the real clock runs for a moment so the engine can finish
/// Picture.toImage and the PNG encoding.
Future<void> tapAndWaitForExport(
    WidgetTester tester, Finder finder, FakeMapExporter exporter) async {
  final before = exporter.calls.length;
  await tester.tap(finder);
  for (var i = 0; i < 200 && exporter.calls.length == before; i++) {
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  expect(exporter.calls.length, before + 1, reason: 'no export call');
  await tester.pumpAndSettle();
}

/// The [FakeMapExporter] the app under [of] uses, or null when it uses a
/// real one (the integration test), whose save dialog the flows skip.
FakeMapExporter? _fakeExporter(WidgetTester tester, Finder of) {
  final exporter = MapExporterScope.of(tester.element(of));
  return exporter is FakeMapExporter ? exporter : null;
}

bool _phoneWindow(WidgetTester tester) =>
    usesPhoneLayout(tester.view.physicalSize / tester.view.devicePixelRatio);

/// Drives the app once, through the phone flow on a phone-sized window
/// ([usesPhoneLayout]) and through the desktop editor otherwise, then
/// through the map editing flow ([exerciseEditing]).
Future<void> exerciseApp(WidgetTester tester) async {
  if (_phoneWindow(tester)) {
    await exercisePhoneFlow(tester);
  } else {
    await exerciseDesktopFlow(tester);
  }
  await exerciseEditing(tester);
}

/// Drives the floors and hand editing controls of the layout the window
/// calls for ([exercisePhoneEditing] or [exerciseDesktopEditing]). Starts
/// on the map (or the desktop editor) of a one-floor generated dungeon.
Future<void> exerciseEditing(WidgetTester tester) async {
  if (_phoneWindow(tester)) {
    await exercisePhoneEditing(tester);
  } else {
    await exerciseDesktopEditing(tester);
  }
}

// ---------------------------------------------------------------------------
// House rules (Rules.dc.html), from either layout.

final _rulesScreen = find.byType(HouseRulesScreen);

/// Opens House rules: the desktop nav tab, or on the phone the map's More
/// menu row (the New dungeon form's header link when the form is showing).
Future<void> openHouseRulesPage(WidgetTester tester) async {
  if (find.byType(EditorScreen).evaluate().isNotEmpty) {
    await tester.tap(find.bySemanticsLabel('House rules'));
  } else if (find.byType(PhoneMapScreen).evaluate().isNotEmpty) {
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('more-house-rules'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
  } else {
    await tester.tap(find.byKey(const ValueKey('new-dungeon-house-rules')));
  }
  await tester.pumpAndSettle();
  expect(_rulesScreen, findsOneWidget);
}

/// Leaves House rules by its Dungeons tab (desktop) or Back (phone).
Future<void> leaveHouseRulesPage(WidgetTester tester) async {
  final tab = find.bySemanticsLabel('Dungeons');
  await tester
      .tap(tab.evaluate().isNotEmpty ? tab : find.bySemanticsLabel('Back'));
  await tester.pumpAndSettle();
}

/// Scrolls the House rules body to [finder] and taps it.
Future<void> tapOnRulesPage(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Types [text] into the House rules field labelled [label].
Future<void> enterOnRulesPage(
    WidgetTester tester, String label, String text) async {
  final field = find.bySemanticsLabel(label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

/// The gold [d] should hold under [goldPerCrPerRoom].
int expectedGold(Dungeon d, int goldPerCrPerRoom, HouseRules rules) =>
    d.params.cr *
    d.layout.placedRooms *
    goldPerCrPerRoom *
    (d.params.deadEnd ? rules.deadEndGoldMultiplier : 1);

/// House rules round trip: Gold per CR per room 40, Save, back to the
/// dungeon (same seed and summary, gold follows), then Reset to defaults
/// and Save again so the session ends on the default rules.
Future<void> exerciseHouseRules(
    WidgetTester tester, DungeonSession session) async {
  final params = session.params;
  final summary = session.dungeon.summary;
  await openHouseRulesPage(tester);
  await enterOnRulesPage(tester, 'Gold per CR per room', '40');
  await tapOnRulesPage(tester, find.text('Save rules'));
  expect(find.text(kRulesSaved), findsOneWidget);
  expect(session.rules.goldPerCrPerRoom, 40);
  await leaveHouseRulesPage(tester);
  expect(_rulesScreen, findsNothing);
  expect(session.params.seed, params.seed);
  expect(session.dungeon.summary, summary);
  expect(session.dungeon.loot.gold,
      expectedGold(session.dungeon, 40, session.rules));

  await openHouseRulesPage(tester);
  await tapOnRulesPage(tester, find.text('Reset to defaults'));
  await tapOnRulesPage(tester, find.text('Save rules'));
  expect(session.rules, HouseRules.defaults());
  await leaveHouseRulesPage(tester);
  expect(_rulesScreen, findsNothing);
  expect(session.dungeon.loot.gold,
      expectedGold(session.dungeon, 25, session.rules));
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
/// system back twice (sheet, then map) -> the form -> Close -> the map ->
/// the More menu's share-code round trip, (with a [FakeMapExporter]) the
/// map image, and the House rules round trip ([exerciseHouseRules]).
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

  await _phoneExport(tester, session);
  await exerciseHouseRules(tester, session);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}

/// More menu: Copy share code, a new dungeon, Paste share code brings the
/// copied one back (one undo step), and Save map PNG / Share map image
/// when the app runs with a [FakeMapExporter].
Future<void> _phoneExport(WidgetTester tester, DungeonSession session) async {
  final clip = FakeClipboard.install(tester);
  Future<void> openMore() async {
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
  }

  // Each row sits in the sheet's scroll view (short on a landscape phone).
  Future<void> tapRow(String key) async {
    final row = find.byKey(ValueKey(key));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  final copied = session.params;
  final summary = session.dungeon.summary;
  await openMore();
  await tapRow('more-copy-share-code');
  expect(find.text(kShareCodeCopied), findsOneWidget);
  final parsed = ShareCode.parse(clip.text!) as ShareCodeContent;
  expect(parsed.params, copied);

  await tester.tap(find.bySemanticsLabel('Regenerate'));
  await tester.pumpAndSettle();
  expect(session.params, isNot(copied));

  await openMore();
  await tapRow('more-paste-share-code');
  expect(find.text(kDungeonLoaded), findsOneWidget);
  expect(session.params, copied);
  expect(session.dungeon.summary, summary);
  expect(find.text(session.dungeon.name), findsOneWidget);

  final fake = _fakeExporter(tester, _phoneFlow);
  if (fake != null) {
    await openMore();
    final row = find.byKey(const ValueKey('more-save-map'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tapAndWaitForExport(tester, row, fake);
    expect(fake.calls.last.suggestedName, mapFileName(session.dungeon.name));
    final layout = session.dungeon.layout;
    expect(pngSize(fake.calls.last.bytes),
        (layout.width * 48, layout.height * 48));
    expect(find.text(kMapSaved), findsOneWidget);
  }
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
/// Undo / Redo and Generate, checking the meta line after each change; then
/// the Export menu's share-code round trip, (with a [FakeMapExporter])
/// Save map PNG, and the House rules round trip ([exerciseHouseRules]).
Future<void> exerciseDesktopFlow(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  expect(_editor, findsOneWidget);
  final session = _session(tester);
  final rules = session.rules;
  _expectMeta(tester);
  final start = _params(tester);
  expect(find.bySemanticsLabel(SeedChip.semanticLabelFor(start.seed)),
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
        // The row, not the room card's "Room N, <title>" header.
        matching: find.semantics.byLabel(RegExp('^Room $n, .* squares')),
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
  final clip = FakeClipboard.install(tester);
  final seed = _params(tester).seed;
  await _tapLabel(tester, SeedChip.semanticLabelFor(seed));
  expect(clip.text, formatSeed(seed));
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
      find.bySemanticsLabel(SeedChip.semanticLabelFor(seed)), findsOneWidget);

  // Generate rolls a new seed, keeps the settings and clears the selection.
  await _tapLabel(tester, 'Generate dungeon');
  final generated = _params(tester);
  expect(generated.seed, isNot(seed));
  expect(generated.copyWith(seed: seed, lootNonce: paramsBeforeUndo.lootNonce),
      paramsBeforeUndo);
  expect(_session(tester).selectedRoom, isNull);
  _expectMeta(tester);
  expect(find.bySemanticsLabel(SeedChip.semanticLabelFor(generated.seed)),
      findsOneWidget);

  // Export > Copy share code, a new dungeon, Export > Paste share code: the
  // copied dungeon is back, and one Undo returns to the new one.
  Future<void> exportItem(Key key) async {
    await _tap(tester, find.text('Export'));
    expect(find.byKey(key), findsOneWidget);
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  final shared = _params(tester);
  final sharedMeta = _meta(tester);
  await exportItem(ExportMenu.copyKey);
  expect(find.text(kShareCodeCopied), findsOneWidget);
  expect((ShareCode.parse(clip.text!) as ShareCodeContent).params, shared);
  await _tapLabel(tester, 'Generate dungeon');
  final other = _params(tester);
  expect(other, isNot(shared));
  await exportItem(ExportMenu.pasteKey);
  expect(find.text(kDungeonLoaded), findsOneWidget);
  expect(_params(tester), shared);
  expect(_meta(tester), sharedMeta);
  _expectMeta(tester);
  await _tapLabel(tester, 'Undo');
  expect(_params(tester), other);
  await _tapLabel(tester, 'Redo');
  expect(_params(tester), shared);

  // Export > Save map PNG, with a fake exporter only.
  final fake = _fakeExporter(tester, _editor);
  if (fake != null) {
    await _tap(tester, find.text('Export'));
    await tapAndWaitForExport(tester, find.byKey(ExportMenu.saveKey), fake);
    final layout = _session(tester).dungeon.layout;
    expect(pngSize(fake.calls.last.bytes),
        (layout.width * 48, layout.height * 48));
    expect(fake.calls.last.suggestedName,
        mapFileName(_session(tester).dungeon.name));
    expect(find.text(kMapSaved), findsOneWidget);
  }

  await exerciseHouseRules(tester, session);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}

// ---------------------------------------------------------------------------
// The landing screen and saved dungeons (DelveDemo with a library), from
// either layout, at whatever window size the host gives.

/// Landing -> New dungeon -> (phone: Generate dungeon) -> a DM note on room
/// 1 -> back to the landing -> the entry is listed -> reopen it -> the note
/// is there -> the editing flow ([exerciseEditing]; on desktop it ends by
/// reopening the entry with its map edits). Starts on the landing with an
/// empty [library]; returns the note.
Future<String> exerciseLandingFlow(
    WidgetTester tester, DungeonLibrary library) async {
  const note = 'Ogre den behind the east door';
  final semantics = tester.ensureSemantics();
  final phone =
      usesPhoneLayout(tester.view.physicalSize / tester.view.devicePixelRatio);
  expect(find.byType(LandingScreen), findsOneWidget);
  expect(library.entries, isEmpty);

  // New dungeon. The phone shows the form first; the desktop opens the
  // editor on a fresh dungeon.
  await tester.tap(find.byKey(LandingScreen.newDungeonKey));
  await tester.pumpAndSettle();
  if (phone) {
    await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
    await tester.pumpAndSettle();
  }
  final session = DungeonScope.read(tester.element(find.byType(DelveShell)));
  expect(find.byType(LandingScreen), findsNothing);

  await _typeRoomNote(tester, session, note);

  // Back to the landing.
  await _backToLanding(tester, phone: phone, session: session);
  expect(find.byType(LandingScreen), findsOneWidget);
  expect(library.entries, hasLength(1));
  final id = library.entries.single.id;
  expect(library.entries.single.notes[1], note);

  // Put the session in a different state, so the reopen below must restore
  // the note from the saved entry rather than find it left over.
  session.reset(params: const DungeonParams(seed: 1), rules: session.rules);
  expect(session.notes, isEmpty);

  // The entry is listed: scroll it into view, then open it.
  final row = find.byKey(DungeonCard.openKey(id));
  expect(row, findsOneWidget);
  await _show(tester, row);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byType(DelveShell), findsOneWidget);
  expect(session.notes[1], note);

  // The note is back in the room's field.
  session.selectRoom(1, openRoomsTab: true);
  await tester.pumpAndSettle();
  final notes = find.bySemanticsLabel(RegExp(r'^DM notes'));
  await _show(tester, notes);
  expect(find.text(note), findsOneWidget);
  semantics.dispose();

  // The editing flow, which with a library also checks the map edits were
  // autosaved into the entry.
  await exerciseEditing(tester);
  return note;
}

Future<void> _typeRoomNote(
    WidgetTester tester, DungeonSession session, String note) async {
  session.selectRoom(1, openRoomsTab: true);
  await tester.pumpAndSettle();
  final notes = find.bySemanticsLabel(RegExp(r'^DM notes'));
  await _show(tester, notes);
  await tester.enterText(notes, note);
  await tester.pumpAndSettle();
  expect(session.notes[1], note);
  _unfocus(tester);
  await tester.pumpAndSettle();
}

/// The way back the layout offers: the Dungeons tab on the desktop; on a
/// phone, close the room sheet, then More > All dungeons.
Future<void> _backToLanding(WidgetTester tester,
    {required bool phone, required DungeonSession session}) async {
  if (!phone) {
    await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
    await tester.pumpAndSettle();
    return;
  }
  session.selectRoom(null);
  await tester.pumpAndSettle();
  await _tapLabel(tester, 'More actions');
  await _tap(tester, find.byKey(MoreMenu.allDungeonsKey));
}

// ---------------------------------------------------------------------------
// Floors and hand editing (Main-Floors / Phone-Edit), from either layout.

/// Drags a mouse from [from] to [to] in a few steps, then settles.
Future<void> _mouseDrag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  for (var i = 1; i <= 6; i++) {
    await g.moveTo(Offset.lerp(from, to, i / 6)!);
    await tester.pump();
  }
  await g.up();
  await tester.pumpAndSettle();
}

/// Drags one finger from [from] to [to] in a few steps, then settles.
Future<void> _fingerDrag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 6; i++) {
    await g.moveTo(Offset.lerp(from, to, i / 6)!);
    await tester.pump();
  }
  await g.up();
  await tester.pumpAndSettle();
}

/// The point at ([x], [y]) in cells (0.5 is a cell's centre) on the desktop
/// map, in global coordinates. Fails unless a press there reaches the map
/// editor: the well clips a map bigger than itself (at 1280x720 the right
/// columns of a 25-wide grid are scrolled out of view), and a press on a
/// hidden square would land on whatever is beside the well. Use
/// [_revealDeskCells] first.
Offset _deskPoint(WidgetTester tester, double x, double y) {
  final f = find.byKey(MapPane.mapKey);
  final cell = tester.widget<DungeonMap>(f).cellSize;
  final p = tester.getTopLeft(f) +
      Offset(DungeonMap.gutterLeft + x * cell, DungeonMap.gutterTop + y * cell);
  final hit = HitTestResult();
  tester.binding.hitTestInView(hit, p, tester.view.viewId);
  final editor = tester.renderObject(find.byKey(MapPane.editorKey));
  expect(hit.path.any((e) => e.target == editor), isTrue,
      reason: 'square ($x, $y) of the map is not visible at $p');
  return p;
}

/// Scrolls the desktop map's well (and anything around it) so that the
/// squares of [r], plus a square of margin where the grid has one, are on
/// screen, then settles.
Future<void> _revealDeskCells(WidgetTester tester, GridRect r) async {
  final f = find.byKey(MapPane.mapKey);
  final cell = tester.widget<DungeonMap>(f).cellSize;
  tester.renderObject(f).showOnScreen(
        rect: Rect.fromLTWH(
          DungeonMap.gutterLeft + (r.x - 1) * cell,
          DungeonMap.gutterTop + (r.y - 1) * cell,
          (r.width + 2) * cell,
          (r.height + 2) * cell,
        ),
      );
  await tester.pumpAndSettle();
}

/// The centre of cell ([x], [y]) of the phone map, in global coordinates
/// (through the viewer's zoom).
Offset _phoneCell(WidgetTester tester, int x, int y) {
  final f = find.byKey(PhoneMapScreen.dungeonMapKey);
  final map = tester.widget<DungeonMap>(f);
  final box = tester.renderObject<RenderBox>(f);
  final gutter = map.showCoordinates
      ? const Offset(DungeonMap.gutterLeft, DungeonMap.gutterTop)
      : Offset.zero;
  return box.localToGlobal(
      gutter + Offset((x + 0.5) * map.cellSize, (y + 0.5) * map.cellSize));
}

/// A neighbour of [r] just outside its wall that is on the grid of [l] and
/// not inside a room: (outside square, the room square beside it).
(GridPoint, GridPoint) _outsideWall(DungeonLayout l, GridRect r) {
  final midX = r.x + r.width ~/ 2;
  final midY = r.y + r.height ~/ 2;
  for (final (out, inside) in [
    (GridPoint(r.right, midY), GridPoint(r.right - 1, midY)),
    (GridPoint(r.x - 1, midY), GridPoint(r.x, midY)),
    (GridPoint(midX, r.bottom), GridPoint(midX, r.bottom - 1)),
    (GridPoint(midX, r.y - 1), GridPoint(midX, r.y)),
  ]) {
    if (out.x >= 0 &&
        out.y >= 0 &&
        out.x < l.width &&
        out.y < l.height &&
        l.roomAt(out.x, out.y) == null) {
      return (out, inside);
    }
  }
  fail('no square outside room $r');
}

/// Desktop editing: Floors 2 (floor tabs, "2 floors"), Floor 2 and back,
/// Draw room dragged over a free 3×3 (a new room, selected, one undo
/// step), the top bar's Undo and Redo, a corridor square by its wall (C)
/// and a door on that wall (D), Export > Copy share code (a DELVE2 code),
/// and, when the app has a library, the landing and back: the room and its
/// door were autosaved.
Future<void> exerciseDesktopEditing(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  expect(_editor, findsOneWidget);
  final session = _session(tester);
  expect(session.dungeon.floors, hasLength(1));

  // Floors 2: the floor tabs appear and the summary counts the floors.
  await _tapLabel(tester, 'More floors');
  expect(session.params.floors, 2);
  expect(session.dungeon.floors, hasLength(2));
  final tabs = find.byKey(MapPane.floorTabsKey);
  expect(tabs, findsOneWidget);
  expect(_meta(tester), contains('2 floors'));
  Finder tab(String label) =>
      find.descendant(of: tabs, matching: find.text(label));
  await _tap(tester, tab('Floor 2'));
  expect(session.floorIndex, 1);
  await _tap(tester, tab('Floor 1'));
  expect(session.floorIndex, 0);

  // Draw room: a drag over free squares adds a room, selected, in one step.
  await _tapLabel(tester, DelveTool.drawRoom.label);
  expect(session.tool, DelveTool.drawRoom);
  await _show(tester, find.byKey(MapPane.mapKey));
  // The seed is random, so the free squares can be anywhere, including
  // columns the well has scrolled out of view: scroll them in.
  final spot = firstFreeRect(session.dungeon.layout, 3, 3)!;
  await _revealDeskCells(tester, spot);
  final rooms = session.dungeon.totalRooms;
  await _mouseDrag(tester, _deskPoint(tester, spot.x + 0.5, spot.y + 0.5),
      _deskPoint(tester, spot.right - 0.5, spot.bottom - 0.5));
  expect(session.dungeon.totalRooms, rooms + 1);
  final added = session.dungeon.layout.roomAt(spot.x + 1, spot.y + 1)!;
  expect(added.rect, spot);
  expect(session.selectedRoom, added.number);
  expect(session.custom, isTrue);

  // Undo takes it away in one step; Redo puts it back. The top bar's
  // buttons, not Ctrl+Z / Ctrl+Shift+Z: on a real Linux window the
  // embedder re-syncs modifier state from any real input event, which can
  // drop a simulated Shift mid-chord (the shortcuts themselves are covered
  // in desktop_flow_test and keyboard_test).
  await _tap(tester, find.byTooltip('Undo'));
  expect(session.dungeon.totalRooms, rooms);
  expect(session.dungeon.layout.roomAt(spot.x + 1, spot.y + 1), isNull);
  expect(session.custom, isFalse);
  await _tap(tester, find.byTooltip('Redo'));
  expect(session.dungeon.totalRooms, rooms + 1);
  expect(session.dungeon.layout.roomAt(spot.x + 1, spot.y + 1)?.rect, spot);

  // A corridor square outside one wall (C, the map has focus), then a
  // door in that wall (D).
  final (out, inside) = _outsideWall(session.dungeon.layout, spot);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
  await tester.pumpAndSettle();
  expect(session.tool, DelveTool.drawCorridor);
  await _revealDeskCells(tester, spot);
  await tester.tapAt(_deskPoint(tester, out.x + 0.5, out.y + 0.5));
  await tester.pumpAndSettle();
  expect(
      session.dungeon.layout.cellAt(out.x, out.y), DungeonLayout.corridorCell);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
  await tester.pumpAndSettle();
  expect(session.tool, DelveTool.placeDoor);
  // Inside the room square, a third of a square towards the wall.
  final toWall = Offset((out.x - inside.x) / 3, (out.y - inside.y) / 3);
  await tester.tapAt(_deskPoint(
      tester, inside.x + 0.5 + toWall.dx, inside.y + 0.5 + toWall.dy));
  await tester.pumpAndSettle();
  final edge = GridEdge.between(inside, out);
  expect(session.dungeon.layout.openings[edge.key]?.type, DoorType.door);

  // Export > Copy share code: an edited map travels in a DELVE2 code.
  final clip = FakeClipboard.install(tester);
  await _tap(tester, find.text('Export'));
  await tester.tap(find.byKey(ExportMenu.copyKey));
  await tester.pumpAndSettle();
  expect(clip.text, startsWith('DELVE2.'));

  // With a library: the landing and back into the entry, which kept the
  // room, its door and both floors.
  final library = DungeonLibraryScope.read(tester.element(_editor));
  if (library != null) {
    final id = library.openId!;
    await _tap(tester, find.byKey(const ValueKey('nav-tab-current')));
    expect(find.byType(LandingScreen), findsOneWidget);
    final card = find.byKey(DungeonCard.openKey(id));
    await _tap(tester, card);
    expect(_editor, findsOneWidget);
    final d = _session(tester).dungeon;
    expect(d.floors, hasLength(2));
    expect(d.layout.roomAt(spot.x + 1, spot.y + 1)?.rect, spot);
    expect(d.layout.openings[edge.key]?.type, DoorType.door);
  }

  expect(tester.takeException(), isNull);
  semantics.dispose();
}

/// Phone editing: Floors 2 on the form and Generate; the floor chip's
/// Floors sheet switches floor; Draw room in the dock and a one-finger
/// drag adds a room; Done returns to Select; tapping the room opens it
/// with Edit room; Delete room; then system back closes the room, leaves
/// Draw room and pops to the form, in that order, and Close returns.
Future<void> exercisePhoneEditing(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  final session = _phoneSession(tester);
  expect(_phoneMap, findsOneWidget);
  final open = find.byTooltip('Back to map');
  if (open.evaluate().isNotEmpty) {
    await tester.tap(open);
    await tester.pumpAndSettle();
  }

  // Floors 2 on the form, then Generate.
  await tester.tap(find.bySemanticsLabel('Back to settings'));
  await tester.pumpAndSettle();
  await _tapInForm(tester, find.bySemanticsLabel('More floors'));
  await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
  await tester.pumpAndSettle();
  expect(_phoneMap, findsOneWidget);
  expect(session.dungeon.floors, hasLength(2));

  // The floor chip opens the Floors sheet, whose row switches floor.
  final chip = find.byKey(PhoneMapScreen.floorChipKey);
  expect(find.text('Floor 1 of 2'), findsOneWidget);
  await tester.tap(chip);
  await tester.pumpAndSettle();
  expect(find.byType(FloorSheet), findsOneWidget);
  await tester.tap(find.byKey(FloorSheet.rowKey(1)));
  await tester.pumpAndSettle();
  expect(find.byType(FloorSheet), findsNothing);
  expect(session.floorIndex, 1);
  expect(find.text('Floor 2 of 2'), findsOneWidget);

  // Draw room in the dock; one finger draws it, and it opens.
  await tester.tap(find.bySemanticsLabel(DelveTool.drawRoom.label));
  await tester.pumpAndSettle();
  expect(session.tool, DelveTool.drawRoom);
  expect(find.byKey(PhoneMapScreen.editBarKey), findsOneWidget);
  final floor = session.dungeon.floors[1];
  final spot = firstFreeRect(floor, 3, 3)!;
  final rooms = session.dungeon.totalRooms;
  await _fingerDrag(tester, _phoneCell(tester, spot.x, spot.y),
      _phoneCell(tester, spot.right - 1, spot.bottom - 1));
  expect(session.dungeon.totalRooms, rooms + 1);
  final added = session.dungeon.floors[1].roomAt(spot.x + 1, spot.y + 1)!;
  expect(added.rect, spot);
  expect(session.selectedRoom, added.number);
  await tester.tap(find.bySemanticsLabel('Close room').last);
  await tester.pumpAndSettle();
  expect(session.selectedRoom, isNull);

  // Done goes back to Select.
  await tester.tap(find.byKey(PhoneMapScreen.doneKey));
  await tester.pumpAndSettle();
  expect(session.tool, DelveTool.select);
  expect(find.byKey(PhoneMapScreen.editBarKey), findsNothing);

  // A tap on the new room opens it with its Edit room section; Delete room
  // takes it away.
  await tester.tapAt(_phoneCell(tester, spot.x + 1, spot.y + 1));
  await tester.pumpAndSettle();
  expect(session.selectedRoom, added.number);
  expect(find.byKey(PhoneRoomEditSection.sectionKey), findsOneWidget);
  final delete = find.byKey(PhoneRoomEditSection.deleteKey);
  await tester.ensureVisible(delete);
  await tester.pumpAndSettle();
  await tester.tap(delete);
  await tester.pumpAndSettle();
  expect(session.dungeon.roomByNumber(added.number), isNull);
  expect(session.dungeon.totalRooms, rooms);
  expect(session.selectedRoom, isNull);

  // Back: the open room first, then the drawing tool, then the map.
  await tester.tap(find.bySemanticsLabel(DelveTool.drawRoom.label));
  await tester.pumpAndSettle();
  final roomNode =
      find.semantics.byLabel(RegExp(r'^Room \d+, ')).evaluate().first;
  tester.semantics.tap(find.semantics.byLabel(roomNode.label));
  await tester.pumpAndSettle();
  expect(session.selectedRoom, isNotNull);
  expect(session.tool, DelveTool.drawRoom);
  await _systemBack(tester);
  expect(session.selection, isNull);
  expect(session.tool, DelveTool.drawRoom);
  expect(_phoneMap, findsOneWidget);
  await _systemBack(tester);
  expect(session.tool, DelveTool.select);
  expect(_phoneMap, findsOneWidget);
  await _systemBack(tester);
  expect(_phoneMap, findsNothing);
  expect(_phoneBody, findsOneWidget);
  await tester.tap(find.bySemanticsLabel('Close'));
  await tester.pumpAndSettle();
  expect(_phoneMap, findsOneWidget);

  expect(tester.takeException(), isNull);
  semantics.dispose();
}
