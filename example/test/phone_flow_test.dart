import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/loot_sheet.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';

// Phase 2 acceptance: the whole phone flow through the real app (DelveDemo
// with its shell and density theme), in portrait and in landscape.
//
// New dungeon (Phone-Generate) -> Generate -> map (Phone-Map) -> room sheet
// (Phone-Room) -> another room -> close -> loot sheet (Phone-Loot) ->
// Reroll -> system back (sheet) -> More menu seed -> system back (map) ->
// the form, now with Close.

final _map = find.byType(PhoneMapScreen);
final _body = find.byKey(NewDungeonScreen.bodyKey);
final _score = find.byKey(NewDungeonScreen.scoreKey);

String _text(WidgetTester tester, Finder f) => tester.widget<Text>(f).data!;

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Scrolls the form body to [finder] and taps it.
Future<void> _tapInForm(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 120,
      scrollable:
          find.descendant(of: _body, matching: find.byType(Scrollable)).first);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapRoom(WidgetTester tester, int n) async {
  tester.semantics.tap(find.semantics.byLabel(RegExp('^Room $n, ')));
  await tester.pumpAndSettle();
}

/// The value the challenge rating stepper shows.
int _cr() => int.parse(find.semantics
    .byPredicate((n) => n.label == 'Challenge rating' && n.value.isNotEmpty)
    .evaluate()
    .single
    .value);

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [Size(360, 800), Size(844, 390)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('phone flow end to end at $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final session = DungeonSession();
      addTearDown(session.dispose);
      final rules = session.rules;

      await tester.pumpWidget(DelveDemo(session: session));
      await tester.pumpAndSettle();

      // A fresh session opens on the New dungeon form, without Close.
      expect(find.byType(PhoneFlow), findsOneWidget);
      expect(_map, findsNothing);
      expect(find.text('New dungeon'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsNothing);
      final start = session.params;

      // The footer preview follows the draft after every change.
      var draft = start;
      final scores = <String>{};
      void expectPreview() {
        final preview = session.generator.previewLoot(draft);
        expect(_text(tester, _score), '${preview.score}');
        expect(
            find.bySemanticsLabel(
                RegExp('^Loot preview: score ${preview.score}, ')),
            findsOneWidget);
        scores.add(_text(tester, _score));
        // Nothing reaches the session until Generate.
        expect(session.params, start);
      }

      expectPreview();

      // Size: Medium.
      await _tapInForm(
          tester,
          find.bySemanticsLabel(
              SizePicker.semanticLabelFor(DungeonSize.medium, rules)));
      draft = draft.withSize(DungeonSize.medium, rules);
      expect(_text(tester, find.byKey(const ValueKey('size-caption'))),
          startsWith('Medium · '));
      expectPreview();

      // Challenge rating to 5.
      while (_cr() != 5) {
        await _tapInForm(
            tester,
            find.bySemanticsLabel(_cr() > 5
                ? 'Lower challenge rating'
                : 'Raise challenge rating'));
      }
      draft = draft.copyWith(cr: 5);
      expectPreview();

      // Danger: Puzzle.
      await _tapInForm(tester, find.byKey(const ValueKey('danger-puzzle')));
      draft = draft.copyWith(danger: Danger.puzzle);
      expect(_text(tester, find.byKey(const ValueKey('danger-blurb'))),
          Danger.puzzle.blurb);
      expectPreview();

      // No combat on (Puzzle allows it); Boss turns off with its note.
      await _tapInForm(
          tester, find.byKey(const ValueKey('modifier-no-combat')));
      draft = draft.copyWith(noCombat: true);
      expect(draft.noCombatApplies, isTrue);
      expect(find.text('Off while No combat is on'), findsOneWidget);
      expectPreview();
      expect(scores.length, greaterThan(1),
          reason: 'the preview score should have changed');

      // Generate dungeon: the draft with a new seed, and the map.
      await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
      await tester.pumpAndSettle();
      expect(_map, findsOneWidget);
      final p = session.params;
      expect(p.size, DungeonSize.medium);
      expect(p.cr, 5);
      expect(p.danger, Danger.puzzle);
      expect(p.noCombatApplies, isTrue);
      expect(p.seed, isNot(start.seed));
      final d = session.dungeon;
      expect(find.text(d.name), findsOneWidget);
      expect(find.text(d.summary), findsOneWidget);
      expect(d.summary, startsWith('CR 5 · Medium · '));

      // A room with locked or secret doors (the ending room always has a
      // locked one).
      final layout = d.layout;
      final doorRoom = layout.placedRooms > 0
          ? [
              for (var n = 1; n <= layout.placedRooms; n++)
                layout.roomByNumber(n)
            ].firstWhere((r) => RoomDetail.notableDoors(d, r).isNotEmpty)
          : null;
      expect(doorRoom, isNotNull);
      final room = doorRoom!;
      await _tapRoom(tester, room.number);
      expect(session.selectedRoom, room.number);
      expect(
          find.byKey(ValueKey('room-detail-${room.number}')), findsOneWidget);
      expect(find.textContaining('${room.width}×${room.height} sq'),
          findsOneWidget);
      expect(find.text('Doors'), findsOneWidget);
      for (final o in RoomDetail.notableDoors(d, room)) {
        expect(
            find.text('${DoorChip.typeLabel(o.type)}, ${o.sideOf(room).label}'),
            findsWidgets);
      }
      // The loot peek is out of the way while a room is open.
      expect(find.semantics.byLabel('Open loot sheet').evaluate(), isEmpty);

      // Another room switches the details.
      final other = room.number == 1 ? 2 : 1;
      await _tapRoom(tester, other);
      expect(session.selectedRoom, other);
      expect(find.byKey(ValueKey('room-detail-$other')), findsOneWidget);
      expect(find.byKey(ValueKey('room-detail-${room.number}')), findsNothing);

      // Close it.
      await tester.tap(find.bySemanticsLabel('Close room').last);
      await tester.pumpAndSettle();
      expect(session.selectedRoom, isNull);
      expect(find.byWidgetPredicate((w) => w is RoomDetail), findsNothing);

      // The loot peek opens the loot sheet; Reroll keeps the seed and
      // rolls new items.
      await tester.tap(find.bySemanticsLabel('Open loot sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(LootSheet), findsOneWidget);
      final before = session.params;
      final reroll = find.bySemanticsLabel(RegExp(r'^Reroll')).last;
      await tester.ensureVisible(reroll);
      await tester.pumpAndSettle();
      await tester.tap(reroll);
      await tester.pumpAndSettle();
      expect(session.params.seed, before.seed);
      expect(session.params.lootNonce, before.lootNonce + 1);
      expect(find.byType(LootSheet), findsOneWidget);

      // System back closes the sheet, not the map.
      await _systemBack(tester);
      expect(find.byType(LootSheet), findsNothing);
      expect(_map, findsOneWidget);

      // The More menu still shows the dungeon's seed.
      await tester.tap(find.bySemanticsLabel('More actions'));
      await tester.pumpAndSettle();
      expect(find.byType(MoreMenu), findsOneWidget);
      expect(find.bySemanticsLabel(SeedChip.semanticLabelFor(before.seed)),
          findsOneWidget);
      await _systemBack(tester);
      expect(find.byType(MoreMenu), findsNothing);
      expect(_map, findsOneWidget);

      // System back on the map: the form, which can now close.
      await _systemBack(tester);
      expect(_map, findsNothing);
      expect(find.text('New dungeon'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      // It shows the generated dungeon's settings.
      expect(_text(tester, _score),
          '${session.generator.previewLoot(session.params).score}');

      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
