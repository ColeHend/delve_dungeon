import 'package:delve_dungeon/src/core/dungeon_generator.dart';
import 'package:delve_dungeon/src/core/house_rules.dart';
import 'package:delve_dungeon/src/core/models.dart';
import 'package:delve_dungeon/src/ui/controls/pill.dart';
import 'package:delve_dungeon/src/ui/delve_theme.dart';
import 'package:delve_dungeon/src/ui/dungeon_map.dart' show MapView;
import 'package:delve_dungeon/src/ui/loot_panel.dart';
import 'package:delve_dungeon/src/ui/rarity_widgets.dart';
import 'package:delve_dungeon/src/ui/room_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

final rules = HouseRules.defaults();
final generator = DungeonGenerator(rules: rules);

/// The Phone-Loot / Phone-Room artboards' dungeon: CR 4, Medium, 5 rooms,
/// Mixed, no boss. Score 9, Uncommon top prize, Rare cap, 500 gp.
Dungeon artboardDungeon({bool deadEnd = false}) =>
    generator.generate(DungeonParams(
      cr: 4,
      size: DungeonSize.medium,
      rooms: 5,
      danger: Danger.mixed,
      boss: false,
      deadEnd: deadEnd,
      seed: 2237996292,
    ));

/// A dungeon and room whose walls hold both a locked and a secret door.
(Dungeon, Room) roomWithLockedAndSecret() {
  for (var seed = 1; seed < 2000; seed++) {
    final d = generator.generate(DungeonParams(seed: seed));
    for (final r in d.layout.rooms) {
      final types = {for (final o in d.layout.openingsFor(r)) o.type};
      if (types.contains(DoorType.locked) && types.contains(DoorType.secret)) {
        return (d, r);
      }
    }
  }
  throw StateError('no seed with a locked and a secret door');
}

Future<void> pump(
  WidgetTester tester,
  Widget child, {
  DelveDensity density = DelveDensity.phone,
  double width = 360,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: delveTheme(density: density),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(child: child),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  group('RarityLadder', () {
    testWidgets('marker sits at about 24.2 % for score 9', (tester) async {
      await pump(
        tester,
        RarityLadder(
          score: 9,
          topRarity: Rarity.uncommon,
          cap: Rarity.rare,
          rules: rules,
        ),
      );
      final paint = tester.widget<CustomPaint>(find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is RarityLadderPainter));
      final painter = paint.painter! as RarityLadderPainter;
      expect(painter.markerFraction, closeTo(0.242, 0.001));
      expect(find.bySemanticsLabel('Rarity ladder'), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel('Rarity ladder'));
      expect(node.value, 'Loot score 9, Uncommon');

      // Segment widths follow the band widths (7 6 6 7 5) with 3 px gaps.
      final rects = painter.segmentRects(const Size(310, 10));
      expect(rects.first.width, closeTo((310 - 12) * 7 / 31, 0.01));
      expect(rects[1].left - rects[0].right, closeTo(3, 0.01));
    });

    testWidgets('bands over the cap are hatched', (tester) async {
      final segments = RarityLadder.segmentsFor(
          rules: rules, topRarity: Rarity.uncommon, cap: Rarity.rare);
      expect(segments.map((s) => s.fill), [
        LadderSegmentFill.below,
        LadderSegmentFill.top,
        LadderSegmentFill.above,
        LadderSegmentFill.overCap,
        LadderSegmentFill.overCap,
      ]);
      expect(segments.map((s) => s.opacity), [0.45, 1, 0.18, 1, 1]);
      expect(
          RarityLadder.segmentsFor(rules: rules, topRarity: Rarity.veryRare)
              .where((s) => s.fill == LadderSegmentFill.overCap),
          isEmpty);

      await pump(
        tester,
        RarityLadder(
          score: 9,
          topRarity: Rarity.uncommon,
          cap: Rarity.rare,
          rules: rules,
        ),
      );
      final painter = tester
          .widget<CustomPaint>(find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is RarityLadderPainter))
          .painter! as RarityLadderPainter;
      expect(painter.segments.where((s) => s.fill == LadderSegmentFill.overCap),
          hasLength(2));
      // The top band's letter is in its colour, the rest muted.
      final u = tester.widget<Text>(find.text('U'));
      expect(u.style!.color, Rarity.uncommon.color);
      expect(
          tester.widget<Text>(find.text('VR')).style!.color, DelveColors.muted);
    });
  });

  group('LootPanel', () {
    testWidgets('shows score, terms, items and gold', (tester) async {
      final d = artboardDungeon();
      await pump(tester, LootPanel(dungeon: d, rules: rules, onReroll: () {}));
      expect(find.text('LOOT SCORE'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('CR'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Rooms'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(find.text('Modifiers'), findsOneWidget);
      expect(find.text('none'), findsOneWidget);
      expect(find.text('Top prize rarity'), findsOneWidget);
      expect(
          find.text('CR 1–4 cap is Rare, not reached. '
              'Hatched bands are over the cap.'),
          findsOneWidget);
      expect(find.text('Items 4 of 3–5', findRichText: true), findsOneWidget);
      expect(find.text('Reroll'), findsOneWidget);
      for (final item in d.loot.items) {
        expect(find.text(item.name), findsOneWidget);
        expect(find.text('R${item.roomNumber}'), findsOneWidget);
      }
      expect(find.text('Uncommon · top prize'), findsOneWidget);
      expect(find.text('GOLD'), findsOneWidget);
      expect(find.text('4 × 5 rooms × 25'), findsOneWidget);
      expect(find.text('500 gp'), findsOneWidget);

      // Top prize row first.
      final rows = tester.widgetList<LootItemRow>(find.byType(LootItemRow));
      expect(rows.first.item.isTopPrize, isTrue);
      expect(rows.skip(1).every((r) => !r.item.isTopPrize), isTrue);
    });

    testWidgets('modifiers replace "Modifiers none"', (tester) async {
      final d = generator.generate(const DungeonParams(boss: true));
      await pump(tester, LootPanel(dungeon: d, rules: rules, onReroll: () {}));
      expect(find.text('Boss'), findsOneWidget);
      expect(find.text('+3'), findsOneWidget);
      expect(find.text('Modifiers'), findsNothing);
    });

    test('cap note copy', () {
      final capped = generator.generate(const DungeonParams(
          cr: 4, size: DungeonSize.gargantuan, rooms: 20, boss: true));
      expect(capped.loot.capped, isTrue);
      expect(
          LootScoreCard.capNote(capped.loot, rules, 4, explainHatching: false),
          'Score ${capped.loot.score} lands in '
          '${capped.loot.scoreRarity.label}, capped to Rare (CR 1–4 limit).');
      final open = generator.generate(const DungeonParams(cr: 12));
      expect(LootScoreCard.capNote(open.loot, rules, 12),
          'CR 11+ has no rarity cap.');
    });

    testWidgets('dead end shows the placeholder and None (dead end)',
        (tester) async {
      final d = artboardDungeon(deadEnd: true);
      await pump(tester, LootPanel(dungeon: d, rules: rules, onReroll: () {}));
      expect(find.text('None (dead end)'), findsOneWidget);
      expect(find.text('No top prize'), findsOneWidget);
      expect(find.text('Dead end · Uncommon slot removed'), findsOneWidget);
      expect(find.text('Items 3 of 3–5', findRichText: true), findsOneWidget);
      expect(find.text('4 × 5 rooms × 25 × 2'), findsOneWidget);
      expect(find.text('1,000 gp'), findsOneWidget);
      // The placeholder comes before the remaining items.
      final placeholderY =
          tester.getTopLeft(find.byType(LootPlaceholderRow)).dy;
      final firstItemY = tester.getTopLeft(find.byType(LootItemRow).first).dy;
      expect(placeholderY, lessThan(firstItemY));
    });

    testWidgets('reroll button calls back on both densities', (tester) async {
      var rerolls = 0;
      final d = artboardDungeon();
      await pump(tester,
          LootPanel(dungeon: d, rules: rules, onReroll: () => rerolls++));
      await tester.tap(find.text('Reroll'));
      expect(rerolls, 1);

      await pump(
        tester,
        LootPanel(
            dungeon: d, rules: rules, onReroll: () => rerolls++, dense: true),
        density: DelveDensity.desktop,
      );
      expect(find.text('Modifiers'), findsNothing);
      expect(find.text('CR 1–4 cap is Rare, not reached.'), findsOneWidget);
      await tester.tap(find.text('Reroll items'));
      expect(rerolls, 2);
    });
  });

  group('LootPeek', () {
    testWidgets('opens on tap and on drag up', (tester) async {
      var opened = 0;
      final d = artboardDungeon();
      await pump(tester, LootPeek(dungeon: d, onOpen: () => opened++));
      expect(find.text('Loot'), findsOneWidget);
      expect(
          find.text('Score 9 · 4 items', findRichText: true), findsOneWidget);
      expect(find.text('+1 Weapon'), findsOneWidget);
      expect(find.text('Uncommon · top prize · room 5'), findsOneWidget);
      expect(find.text('500 gp'), findsOneWidget);
      expect(find.bySemanticsLabel('Open loot sheet'), findsOneWidget);

      await tester.tap(find.text('Loot'));
      expect(opened, 1);
      await tester.drag(find.text('+1 Weapon'), const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(opened, 2);
    });
  });

  group('RoomDetail', () {
    testWidgets('shows size and door chips with sides', (tester) async {
      final (d, room) = roomWithLockedAndSecret();
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: room,
          view: MapView.dm,
          notes: '',
          onNotesChanged: (_) {},
          onClose: () {},
        ),
      );
      expect(
          find.text('${room.kind.label} · ${room.width}×${room.height} sq · '
              '${room.widthFt}×${room.heightFt} ft'),
          findsOneWidget);
      expect(find.text(d.roomLabel(room)), findsWidgets);
      expect(find.text('Doors'), findsOneWidget);
      for (final o in RoomDetail.notableDoors(d, room)) {
        final type = o.type == DoorType.locked ? 'Locked' : 'Secret';
        expect(find.text('$type, ${o.sideOf(room).label}'), findsWidgets);
      }
      expect(find.byType(DoorChip),
          findsNWidgets(RoomDetail.notableDoors(d, room).length));
      expect(find.text('DM notes'), findsOneWidget);
      // Number and title are one live header node.
      expect(
          tester.getSemantics(find
              .bySemanticsLabel('Room ${room.number}, ${d.roomLabel(room)}')),
          containsSemantics(isHeader: true, isLiveRegion: true));
      expect(find.byTooltip('Close room'), findsOneWidget);
      for (final item in d.loot.itemsInRoom(room.number)) {
        expect(find.text(item.name), findsOneWidget);
      }
      if (d.loot.itemsInRoom(room.number).isNotEmpty) {
        expect(find.text('Loot here'), findsWidgets);
      }
    });

    testWidgets('players view hides loot, doors and notes', (tester) async {
      final (d, room) = roomWithLockedAndSecret();
      expect(d.loot.itemsInRoom(room.number), isNotEmpty);
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: room,
          view: MapView.players,
          notes: 'secret',
          onNotesChanged: (_) {},
        ),
      );
      expect(find.text('Loot here'), findsNothing);
      expect(find.byType(LootItemRow), findsNothing);
      expect(find.text('Doors'), findsNothing);
      expect(find.byType(DoorChip), findsNothing);
      expect(find.text('DM notes'), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: room,
          view: MapView.players,
          notes: '',
          onNotesChanged: (_) {},
          dense: true,
        ),
        density: DelveDensity.desktop,
      );
      expect(find.textContaining('Holds'), findsNothing);
      expect(find.text('DM notes'), findsNothing);
    });

    testWidgets('only the ending room offers Final vault and Boss lair',
        (tester) async {
      final d = artboardDungeon();
      final end = d.layout.endingRoom!;
      String? picked = 'unset';
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: end,
          view: MapView.dm,
          notes: '',
          onNotesChanged: (_) {},
          onPurposeChanged: (p) => picked = p,
        ),
      );
      for (final label in [
        'Boss lair',
        'Fight',
        'Trap',
        'Puzzle',
        'Treasure'
      ]) {
        expect(find.widgetWithText(GestureDetector, label), findsWidgets);
      }
      // Title and the selected chip both read Final vault.
      expect(find.text('Final vault'), findsNWidgets(2));
      expect(
          tester.getSemantics(find.text('Final vault').last),
          matchesSemantics(
              isButton: true,
              isSelected: true,
              hasSelectedState: true,
              isInMutuallyExclusiveGroup: true,
              isEnabled: true,
              hasEnabledState: true,
              isFocusable: true,
              hasFocusAction: true,
              hasTapAction: true,
              label: 'Final vault'));
      await tester.tap(find.text('Boss lair'));
      expect(picked, 'Boss lair');

      // An override shows as the title; picking the room's own label
      // clears it.
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: end,
          view: MapView.dm,
          purpose: 'Puzzle',
          notes: '',
          onNotesChanged: (_) {},
          onPurposeChanged: (p) => picked = p,
        ),
      );
      expect(find.text('Puzzle'), findsNWidgets(2));
      await tester.tap(find.text('Final vault'));
      expect(picked, isNull);

      final other = d.layout.rooms.firstWhere((r) => r.kind != RoomKind.end);
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: other,
          view: MapView.dm,
          notes: '',
          onNotesChanged: (_) {},
          onPurposeChanged: (_) {},
        ),
      );
      expect(find.text('Final vault'), findsNothing);
      expect(find.text('Boss lair'), findsNothing);
      expect(find.text('Treasure'), findsOneWidget);
      expect(RoomDetail.purposeOptions(d, other),
          ['Fight', 'Trap', 'Puzzle', 'Treasure']);
    });

    testWidgets('an override on a room with no matching chip can be cleared',
        (tester) async {
      Dungeon? found;
      Room? empty;
      for (var seed = 1; seed < 400 && empty == null; seed++) {
        final dd = DungeonGenerator().generate(DungeonParams(seed: seed));
        for (final r in dd.layout.rooms) {
          if (RoomDetail.defaultPurpose(dd, r) == null &&
              r.kind != RoomKind.end) {
            found = dd;
            empty = r;
            break;
          }
        }
      }
      expect(empty, isNotNull, reason: 'no room without a default purpose');
      String? picked = 'unset';
      await pump(
        tester,
        RoomDetail(
          dungeon: found!,
          room: empty!,
          view: MapView.dm,
          purpose: 'Fight',
          notes: '',
          onNotesChanged: (_) {},
          onPurposeChanged: (p) => picked = p,
        ),
      );
      await tester.tap(find.widgetWithText(DelvePill, 'Fight'));
      expect(picked, isNull);
    });

    testWidgets('notes report edits', (tester) async {
      final d = artboardDungeon();
      String? notes;
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: d.layout.endingRoom!,
          view: MapView.dm,
          notes: '',
          onNotesChanged: (v) => notes = v,
        ),
      );
      expect(find.text('Read-aloud text, monsters, hooks'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Two ghouls');
      expect(notes, 'Two ghouls');
    });

    testWidgets('dense card shows the loot sentence', (tester) async {
      final d = artboardDungeon();
      await pump(
        tester,
        RoomDetail(
          dungeon: d,
          room: d.layout.endingRoom!,
          view: MapView.dm,
          notes: '',
          onNotesChanged: (_) {},
          dense: true,
        ),
        density: DelveDensity.desktop,
      );
      expect(
          find.text('Holds +1 Weapon (Uncommon, top prize).'), findsOneWidget);
      final end = d.layout.endingRoom!;
      expect(
          find.text('${end.width}×${end.height} squares · '
              '${end.widthFt}×${end.heightFt} ft'),
          findsOneWidget);
      // Main shows no purpose chips unless a callback asks for them.
      expect(find.byType(DelvePill), findsNothing);
    });
  });

  group('RoomRow', () {
    testWidgets('selected row reports selection and taps', (tester) async {
      final d = artboardDungeon();
      final end = d.layout.endingRoom!;
      var taps = 0;
      await pump(
        tester,
        RoomRow(dungeon: d, room: end, selected: true, onTap: () => taps++),
        density: DelveDensity.desktop,
      );
      final label = 'Room ${end.number}, Final vault, '
          '${end.width} by ${end.height} squares, 1 item';
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel(label)),
          containsSemantics(isSelected: true, isButton: true));
      await tester.tap(find.bySemanticsLabel(label));
      expect(taps, 1);
      expect(find.byType(RarityDiamond), findsOneWidget);
    });
  });

  group('no overflow', () {
    for (final width in [360.0, 340.0]) {
      for (final dense in [false, true]) {
        testWidgets('${dense ? 'desktop' : 'phone'} at $width px',
            (tester) async {
          final density = dense ? DelveDensity.desktop : DelveDensity.phone;
          final (d, room) = roomWithLockedAndSecret();
          final dead = artboardDungeon(deadEnd: true);
          await pump(
            tester,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LootPanel(
                    dungeon: d, rules: rules, onReroll: () {}, dense: dense),
                LootPanel(
                    dungeon: dead, rules: rules, onReroll: () {}, dense: dense),
                LootPeek(dungeon: d, onOpen: () {}),
                LootPeek(dungeon: dead, onOpen: () {}),
                RoomDetail(
                  dungeon: d,
                  room: room,
                  view: MapView.dm,
                  notes: 'Long notes ' * 20,
                  onNotesChanged: (_) {},
                  onClose: () {},
                  onPurposeChanged: (_) {},
                  dense: dense,
                ),
                for (final r in d.layout.roomsByNumber)
                  RoomRow(
                      dungeon: d, room: r, selected: r == room, onTap: () {}),
              ],
            ),
            density: density,
            width: width,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
