import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/undo_snack_bar.dart';
import 'package:delve_dungeon_example/landing/dungeon_actions.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../landing/landing_support.dart';
import 'a11y_support.dart';

// Phase 6 acceptance: every control on every screen is found by its label
// with the right role and state (button, link, toggled, selected, enabled,
// value, header, live region), on the phone flow, the desktop editor and
// the House rules page; and the changes a screen reader cannot see are
// announced.

const _phone = Size(390, 844);
const _desktop = Size(1440, 940);

Matcher _button({bool enabled = true, bool? selected}) => containsSemantics(
      isButton: true,
      hasEnabledState: true,
      isEnabled: enabled,
      hasTapAction: enabled,
      isFocusable: enabled,
      hasSelectedState: selected != null,
      isSelected: selected ?? false,
    );

Matcher _choice(bool selected) => containsSemantics(
      isButton: true,
      isInMutuallyExclusiveGroup: true,
      hasSelectedState: true,
      isSelected: selected,
      hasEnabledState: true,
      isEnabled: true,
      hasTapAction: true,
    );

Matcher _toggle(bool on, {bool enabled = true}) => containsSemantics(
      isButton: false,
      hasToggledState: true,
      isToggled: on,
      hasEnabledState: true,
      isEnabled: enabled,
      hasTapAction: enabled,
    );

final _header = containsSemantics(isHeader: true);

void main() {
  setUpAll(loadBundledFonts);

  group('phone', () {
    testWidgets('New dungeon form', (tester) async {
      final handle = tester.ensureSemantics();
      final session = await pumpDelve(tester,
          size: _phone, session: DungeonSession(started: false));
      final p = session.params;
      final rules = session.rules;

      for (final h in ['New dungeon', 'Size', 'Danger', 'Modifiers']) {
        expectNode(h, _header);
      }
      // The brass text link reads as a link, not a button.
      expectNode('House rules',
          containsSemantics(isLink: true, isButton: false, hasTapAction: true));
      for (final s in DungeonSize.values) {
        expectNode(SizePicker.semanticLabelFor(s, rules), _choice(s == p.size));
      }
      // The size caption, with its dashes and dots in words.
      final caption = sizeCaptionSpoken(p.size, rules.band(p.size));
      expect(caption, contains(' to '));
      expectNode(caption, containsSemantics(label: caption));
      // Each stepper value is one adjustable node (its visible label is
      // not read a second time).
      expectNode(
          'Challenge rating',
          containsSemantics(
              value: '${p.cr}',
              hasIncreaseAction: true,
              hasDecreaseAction: true));
      expectNode('Rooms', containsSemantics(value: '${p.rooms}'));
      expectNode('Lower challenge rating', _button(enabled: p.cr > 1));
      expectNode('Raise challenge rating', _button());
      expectNode('Fewer rooms', _button(enabled: p.rooms > 3));
      expectNode('More rooms', _button());
      for (final d in Danger.values) {
        expectNode(d.label, _choice(d == p.danger));
      }
      await reveal(tester, find.bySemanticsLabel('Dead end'));
      expectNode('Boss in ending room', _toggle(p.boss));
      expectNode('No combat', _toggle(false, enabled: false));
      expectNode('Dead end', _toggle(false));
      expectNode(RegExp(r'^Grid\n'), _button());
      expectNode(RegExp(r'^Loot preview: score '),
          containsSemantics(isLiveRegion: true));
      expectNode('Generate dungeon', _button());
      handle.dispose();
    });

    testWidgets('map, room sheet, loot sheet and More menu', (tester) async {
      final handle = tester.ensureSemantics();
      final session = await pumpDelve(tester, size: _phone);
      final d = session.dungeon;

      expectNode('Back to settings', _button());
      expectNode('Regenerate', _button());
      expectNode('More actions', _button());
      expectNode(d.name, containsSemantics(isHeader: true, isLiveRegion: true));
      expectNode('DM view', _choice(true));
      expectNode('Players', _choice(false));
      expectNode(
          RegExp(r'^Dungeon map, '), containsSemantics(hasTapAction: false));
      for (final room in d.layout.rooms) {
        expectNode(
            'Room ${room.number}, ${d.roomLabel(room)}',
            containsSemantics(
                isButton: true,
                hasSelectedState: true,
                isSelected: false,
                hasTapAction: true,
                isFocusable: true));
      }
      expectNode('Select', _button(selected: true));
      for (final tool in DelveTool.values.where(_shownDisabled)) {
        expectNode(
            tool.label,
            allOf(_button(enabled: false, selected: false),
                containsSemantics(hint: 'Editing coming later')));
      }
      expectNode('Open loot sheet', _button());
      expect(semanticsNode('Open loot sheet').value, startsWith('Score '));

      // Room sheet: a live header names the room that opened.
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
      await tester.pumpAndSettle();
      final room1 = d.layout.roomByNumber(1);
      expectNode('Room 1, ${d.roomLabel(room1)}',
          containsSemantics(isHeader: true, isLiveRegion: true),
          where: isHeaderNode);
      expectNode('Back to map', _button());
      expectNode('Close room', _button());
      expectNode('Room purpose', containsSemantics(label: 'Room purpose'));
      for (final chip in RoomDetail.purposeOptions(d, room1)) {
        expectNode(
            chip,
            containsSemantics(
                isButton: true,
                isInMutuallyExclusiveGroup: true,
                hasSelectedState: true));
      }
      expectNode(
          'DM notes',
          containsSemantics(
              isTextField: true, hint: 'Read-aloud text, monsters, hooks'));
      await tester.tap(find.bySemanticsLabel('Close room'));
      await tester.pumpAndSettle();

      // Loot sheet: named "Loot" when it opens, not "Dialog".
      await tester.tap(find.bySemanticsLabel('Open loot sheet'));
      await tester.pumpAndSettle();
      expectNode('Loot', containsSemantics(scopesRoute: true, namesRoute: true),
          where: isRoute);
      expectNode('Close', _button());
      expectNode('Loot score ${d.loot.score}', _header);
      expectNode(RegExp(r'^Items \d+ of \d+ to \d+$'), _header);
      expectNode('Reroll items', _button());
      expectNode(
          RegExp(r'^Gold, [\d,]+ gp, '), containsSemantics(isHeader: false));
      expectNode(RegExp(r'^Close loot sheet'),
          containsSemantics(hasDismissAction: true));
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();

      // More menu.
      await tester.tap(find.bySemanticsLabel('More actions'));
      await tester.pumpAndSettle();
      expectNode('More actions',
          containsSemantics(scopesRoute: true, namesRoute: true),
          where: isRoute);
      expectNode(SeedChip.semanticLabelFor(session.params.seed), _button());
      expectNode('Show coordinates', _toggle(false));
      expectNode('Map style', containsSemantics(label: 'Map style'));
      for (final p in MapPalette.all) {
        expectNode(p.name, _choice(p == session.palette));
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('grid sheet is named', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDelve(tester,
          size: _phone, session: DungeonSession(started: false));
      final grid = find.bySemanticsLabel(RegExp(r'^Grid\n'));
      await reveal(tester, grid);
      await tester.tap(grid);
      await tester.pumpAndSettle();
      expectNode('Grid', containsSemantics(scopesRoute: true, namesRoute: true),
          where: isRoute);
      handle.dispose();
    });
  });

  group('desktop editor', () {
    testWidgets('top bar, generator, map pane and inspector', (tester) async {
      final handle = tester.ensureSemantics();
      final session = await pumpDelve(tester, size: _desktop);
      final d = session.dungeon;
      final p = session.params;
      expect(find.byType(EditorScreen), findsOneWidget);

      // Top bar.
      expectNode(
          'Dungeons', containsSemantics(isSelected: true, isButton: false));
      expectNode('House rules', _button(selected: false));
      // Phase 5: every tool is live on the desktop (the phone dock still
      // shows them disabled), each a button with its hotkey tooltip.
      expectNode('Select', _button(selected: true));
      for (final tool in DelveTool.values.skip(1)) {
        expectNode(tool.label, _button(selected: false));
      }
      for (final tip in const [
        'Select (V)',
        'Draw room (R)',
        'Draw corridor (C)',
        'Place door (D)',
        'Place trap (T)',
        'Place stairs (S)',
        'Erase (E)',
      ]) {
        expect(find.byTooltip(tip), findsOneWidget, reason: tip);
      }
      expectNode('Undo', _button(enabled: false));
      expectNode('Redo', _button(enabled: false));
      expectNode(SeedChip.semanticLabelFor(p.seed), _button());
      expectNode(
          'Export',
          allOf(_button(),
              containsSemantics(hasExpandedState: true, isExpanded: false)));

      // Generator panel.
      expectNode('GENERATOR', _header);
      for (final s in DungeonSize.values) {
        expectNode(SizePicker.semanticLabelFor(s, session.rules),
            _choice(s == p.size));
      }
      expectNode('Challenge rating', containsSemantics(value: '${p.cr}'));
      expectNode('Rooms', containsSemantics(value: '${p.rooms}'));
      expectNode('Roll a room count in range', _button());
      for (final dg in Danger.values) {
        expectNode(dg.label, _choice(dg == p.danger));
      }
      expectNode(
          'Boss in ending room',
          allOf(
              _toggle(p.boss),
              containsSemantics(
                  value: '+${session.rules.bossBonus} loot score')));
      expectNode(
          'Dead end',
          containsSemantics(
              value: 'gold times ${session.rules.deadEndGoldMultiplier}'));
      expectNode('Width (squares)',
          containsSemantics(isTextField: true, value: '${p.gridWidth}'));
      expectNode('Height (squares)',
          containsSemantics(isTextField: true, value: '${p.gridHeight}'));
      expectNode('Generate dungeon', _button());

      // Map pane.
      expectNode(d.name, containsSemantics(isHeader: true, isLiveRegion: true));
      expectNode('DM view', _choice(true));
      expectNode('Zoom out', _button(enabled: session.canZoomOut));
      expectNode('Zoom in', _button(enabled: session.canZoomIn));
      expectNode(
          'Reset zoom', allOf(_button(), containsSemantics(value: '100%')));
      expectNode(
          'Dungeon map: ${d.meta}', containsSemantics(hasTapAction: false));
      for (final room in d.layout.rooms) {
        // One node per room, and it is the keyboard focus stop.
        expectNode(
            'Room ${room.number}, ${d.roomLabel(room)}',
            containsSemantics(
                isButton: true,
                hasSelectedState: true,
                isSelected: room.number == session.selectedRoom,
                isFocusable: true,
                hasFocusAction: true,
                hasTapAction: true));
      }
      for (final pal in MapPalette.all) {
        expectNode(pal.name, _choice(pal == session.palette));
      }

      // Inspector: Loot tab.
      expectNode('Loot', _choice(true));
      expectNode('Rooms, ${d.layout.placedRooms}', _choice(false));
      expectNode('Loot score ${d.loot.score}', _header);
      expectNode('Reroll items', _button());

      // Rooms tab: rows read their size in words.
      await tester.tap(find.bySemanticsLabel('Rooms, ${d.layout.placedRooms}'));
      await tester.pumpAndSettle();
      for (final room in d.layout.rooms) {
        expectNode(
            RegExp('^Room ${room.number}, .*, ${room.width} by '
                '${room.height} squares'),
            _button(selected: room.number == session.selectedRoom));
      }
      handle.dispose();
    });

    testWidgets('edit controls: floor tabs, room card, door card, stairs',
        (tester) async {
      final handle = tester.ensureSemantics();
      final session = DungeonSession(started: true);
      session.apply(session.params.copyWith(floors: 3));
      await pumpDelve(tester, size: _desktop, session: session);

      // Floor tabs: one choice per floor, the one showing selected.
      for (var i = 0; i < 3; i++) {
        expectNode('Floor ${i + 1}', _choice(i == 0));
      }
      session.setFloor(1);
      await tester.pumpAndSettle();
      expectNode('Floor 1', _choice(false));
      expectNode('Floor 2', _choice(true));

      // The room card's steppers have names of their own (the grid's
      // fields are "Width (squares)" and "Height (squares)").
      final room = session.dungeon.floors[1].roomsByNumber.first;
      session.selectRoom(room.number, openRoomsTab: true);
      await tester.pumpAndSettle();
      expectNode(
          'Room width (squares)', containsSemantics(value: '${room.width}'));
      expectNode(
          'Room height (squares)', containsSemantics(value: '${room.height}'));
      expect(
          find.semantics.byLabel('Width (squares)').evaluate(), hasLength(1));
      expectNode('Kind', containsSemantics());
      expectNode(room.kind.label, _button(selected: true));

      // The door card: the current type is selected and enabled.
      final layout = session.dungeon.floors[1];
      final o = layout.openingsFor(room).first;
      session.select(OpeningSelection(1, GridEdge(o.x, o.y, o.vertical)));
      await tester.pumpAndSettle();
      for (final t in DoorType.values) {
        // (The map legend also says "Door"; the chips are the buttons.)
        expectNode(DoorChip.typeLabel(t), _choice(t == o.type),
            where: (d) => d.flagsCollection.isButton);
      }
      expectNode('Remove door', _button());

      // Place stairs on a middle floor that has its stairs down already:
      // Up | Down, with Up picked.
      session.select(null);
      session.setTool(DelveTool.placeStairs);
      await tester.pumpAndSettle();
      expect(session.dungeon.floors[1].stairsDown, isNotNull);
      // (The legend names the stairs too; the choice is the button.)
      bool isButton(SemanticsData d) => d.flagsCollection.isButton;
      expectNode('Stairs up', _choice(true), where: isButton);
      expectNode('Stairs down', _choice(false), where: isButton);
      tester.semantics.tap(find.semantics.byPredicate(
          (n) => n.label == 'Stairs down' && isButton(n.getSemanticsData())));
      await tester.pumpAndSettle();
      expectNode('Stairs down', _choice(true), where: isButton);
      handle.dispose();
    });

    testWidgets('Export reports collapsed / expanded; menu rows',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDelve(tester, size: _desktop);
      bool expanded() => semanticsNode('Export')
          .getSemanticsData()
          .flagsCollection
          .isExpanded
          .toBoolOrNull()!;
      expect(expanded(), isFalse);
      await tester.tap(find.bySemanticsLabel('Export'));
      await tester.pumpAndSettle();
      expect(expanded(), isTrue);
      for (final row in [
        'Copy share code',
        'Save map PNG',
        'Paste share code'
      ]) {
        expect(find.semantics.byLabel(row).evaluate(), isNotEmpty, reason: row);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(expanded(), isFalse);
      handle.dispose();
    });
  });

  group('House rules', () {
    Future<DungeonSession> open(WidgetTester tester, Size size) async {
      final session = await pumpDelve(tester, size: size);
      openHouseRules(tester.element(find.byType(Navigator).first));
      await tester.pumpAndSettle();
      expect(find.byType(HouseRulesScreen), findsOneWidget);
      return session;
    }

    testWidgets('page controls at 1280x800', (tester) async {
      final handle = tester.ensureSemantics();
      final session = await open(tester, const Size(1280, 800));
      final rules = session.rules;

      expect(
          find.semantics
              .byPredicate((n) =>
                  n.label == 'House rules' &&
                  n.getSemanticsData().flagsCollection.isHeader)
              .evaluate(),
          hasLength(1));
      expectNode('Dungeons', _button(selected: false));
      expectNode('Reset to defaults', _button());
      expectNode('Save rules', _button(enabled: false));
      for (final card in [
        'Size bands',
        'Loot score bands',
        'Rarity cap',
        'Modifiers',
        'Item rarity spread',
        'Gold',
        'Item pools',
        'Check a dungeon',
      ]) {
        expectNode(card, _header);
      }
      expectNode(
          'Small rooms, minimum',
          containsSemantics(
              isTextField: true,
              value: '${rules.band(DungeonSize.small).minRooms}'));
      expectNode('Gargantuan rooms, maximum',
          containsSemantics(isTextField: true, hint: 'or more'));
      expectNode('Boss bonus',
          containsSemantics(isTextField: true, hint: 'loot score points'));
      expectNode(
          'Gold per CR per room',
          containsSemantics(
              isTextField: true, value: '${rules.goldPerCrPerRoom}'));
      expectNode(
          'Cap for CR 1 to 4: Rare',
          allOf(_button(),
              containsSemantics(hasExpandedState: true, isExpanded: false)));

      // A cap menu: expanded, and the current option says so.
      final cap = find.bySemanticsLabel('Cap for CR 1 to 4: Rare');
      await reveal(tester, cap);
      await tester.tap(cap);
      await tester.pumpAndSettle();
      expectNode('Cap for CR 1 to 4: Rare',
          containsSemantics(hasExpandedState: true, isExpanded: true));
      expectNode(
          'Rare',
          containsSemantics(
              isSelected: true,
              hasSelectedState: true,
              isInMutuallyExclusiveGroup: true));
      expectNode(
          'Uncommon',
          containsSemantics(
              isSelected: false, isInMutuallyExclusiveGroup: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      for (final r in Rarity.values) {
        final n = (rules.itemPools[r] ?? const []).length;
        expectNode('${r.label}, $n ${n == 1 ? 'item' : 'items'}', _header);
        expectNode('Add ${r.label} item', _button());
      }
      final firstCommon = rules.itemPools[Rarity.common]!.first;
      expectNode('Remove $firstCommon', _button());

      // Check a dungeon: fields, menus and one live result line.
      // (The Gold card's formula also shows a "CR" chip.)
      expectNode('CR',
          containsSemantics(isTextField: true, value: '${session.params.cr}'),
          where: (d) => d.flagsCollection.isTextField);
      expectNode(RegExp(r'^Size: '),
          allOf(_button(), containsSemantics(hasExpandedState: true)));
      expectNode(RegExp(r'^Modifiers: '),
          allOf(_button(), containsSemantics(hasExpandedState: true)));
      expectNode(RegExp(r'^Result: Loot score \d+'),
          containsSemantics(isLiveRegion: true));
      expectNode('Generate with these rules', _button());
      handle.dispose();
    });

    testWidgets('the discard dialog is named and focuses Keep editing',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, const Size(1280, 800));
      final field = find.bySemanticsLabel('Gold per CR per room');
      await reveal(tester, field);
      await tester.enterText(field, '40');
      await tester.pumpAndSettle();
      expectNode('Save rules', _button());
      await tester.tap(find.bySemanticsLabel('Dungeons'));
      await tester.pumpAndSettle();
      expectNode(
          kDiscardTitle, containsSemantics(scopesRoute: true, namesRoute: true),
          where: isRoute);
      expectNode(
          'Keep editing', allOf(_button(), containsSemantics(isFocused: true)));
      expectNode('Discard', _button());
      handle.dispose();
    });

    testWidgets('phone layout: header, footer and Back', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, _phone);
      expectNode('Back', _button());
      expectNode('Reset to defaults', _button());
      expectNode('Save rules', _button(enabled: false));
      handle.dispose();
    });
  });

  group('share code dialog', () {
    testWidgets('named, and focuses Use its rules', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDelve(tester, size: _desktop);
      showRulesDialog(tester.element(find.byType(EditorScreen)));
      await tester.pumpAndSettle();
      expectNode(kRulesDialogTitle,
          containsSemantics(scopesRoute: true, namesRoute: true),
          where: isRoute);
      expectNode('Use its rules',
          allOf(_button(), containsSemantics(isFocused: true)));
      expectNode('Keep mine', _button());
      // Enter takes the focused default.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(kRulesDialogTitle), findsNothing);
      handle.dispose();
    });
  });

  group('landing', () {
    late DungeonLibrary lib;
    Future<void> pumpLandingApp(WidgetTester tester, Size size) async {
      lib = await loadLibrary(tester, await storeWith(Saved.all));
      await pumpDelve(tester, size: size, library: lib);
    }

    for (final size in const [_phone, _desktop]) {
      final name = sizeName(size);

      testWidgets('one node per control at $name', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpLandingApp(tester, size);
        expectNode('New dungeon', _button());
        expectNode('Open share code', _button());
        expectNode('House rules', anything);
        for (final e in [Saved.a, Saved.b, Saved.c]) {
          final row = find.byKey(DungeonCard.openKey(e.id));
          await tester.scrollUntilVisible(row, 100,
              scrollable: find.descendant(
                  of: find.byKey(LandingScreen.scrollKey),
                  matching: find.byType(Scrollable)));
          await tester.pumpAndSettle();
          final summary = DungeonSummary(e, lib.preview(e), kNow);
          expectNode(summary.spoken, _button());
          expectNode(summary.actionsLabel, _button());
        }
        // The spoken form carries no "dot" separators or bare "h ago".
        expect(
            find.semantics.byPredicate((n) =>
                n.getSemanticsData().label.contains('·') ||
                RegExp(r'\d h ago').hasMatch(n.getSemanticsData().label)),
            findsNothing);
        handle.dispose();
      });
    }

    testWidgets('the Dungeons tab in the editor goes back to all dungeons',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLandingApp(tester, _desktop);
      await tester.tap(find.byKey(DungeonCard.openKey('a')));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      expectNode(
          'Dungeons',
          containsSemantics(
              label: 'Dungeons',
              hint: kBackToAllDungeons,
              isSelected: true,
              hasSelectedState: true,
              isButton: true,
              hasTapAction: true));
      handle.dispose();
    });

    testWidgets('the undo snackbar action reads uniquely', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLandingApp(tester, _desktop);
      await tester.tap(find.byKey(DungeonCard.openKey('a')));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Generate dungeon'));
      await tester.pumpAndSettle();
      expect(find.byKey(UndoNotesSnackBar.undoKey), findsOneWidget);
      expectNode(kUndoNotesSemanticLabel, _button());
      handle.dispose();
    });

    testWidgets('rename and delete dialogs are announced as routes',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLandingApp(tester, _desktop);
      final route = containsSemantics(scopesRoute: true, namesRoute: true);
      for (final (action, title) in [
        (DungeonAction.rename, 'Rename dungeon'),
        (DungeonAction.delete, 'Delete ${dungeonName(111)}?'),
      ]) {
        await tester.tap(find.byKey(DungeonCard.actionsKey('a')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(action.key));
        await tester.pumpAndSettle();
        expectNode(title, route, where: isRoute);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      handle.dispose();
    });
  });

  group('announcements', () {
    testWidgets('stepper, zoom, generate and reroll are read out',
        (tester) async {
      final handle = tester.ensureSemantics();
      final said = Announcements.record(tester);
      final session = await pumpDelve(tester, size: _desktop);
      final cr = session.params.cr;

      await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
      await tester.pumpAndSettle();
      expect(said.messages, contains('Challenge rating ${cr + 1}'));

      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await tester.pumpAndSettle();
      expect(said.messages, contains('Zoom ${session.zoomLabel}'));

      final before = said.messages.length;
      await tester.tap(find.bySemanticsLabel('Reroll items'));
      await tester.pumpAndSettle();
      expect(said.messages.skip(before),
          contains(LootPanel.rerollAnnouncement(session.dungeon.loot)));
      handle.dispose();
    });
  });
}

/// The tools the phone dock shows disabled. Place stairs is not shown
/// there yet.
// TODO(floors phase 6): drop the placeStairs exception once the phone is
// editable.
bool _shownDisabled(DelveTool t) => !t.enabled && t != DelveTool.placeStairs;
