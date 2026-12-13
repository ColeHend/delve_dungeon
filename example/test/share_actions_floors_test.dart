import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/app/undo_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

// Phase 3 of floors and editing: share codes that carry a map, the rules
// dialog's "Keep mine" for them, per-floor and all-floor PNGs, and the
// cleared-work SnackBar's text and lifetime.

/// House rules that roll different loot from the defaults.
final _theirRules =
    HouseRules.defaults().copyWith(goldPerCrPerRoom: 100, topPrizes: 2);

bool _sameFloors(List<DungeonLayout>? a, List<DungeonLayout>? b) =>
    a != null &&
    b != null &&
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i].sameAs(b[i])].every((x) => x);

/// An edited dungeon built with [rules].
DungeonSession _edited({HouseRules? rules, int floors = 1}) =>
    DungeonSession(rules: rules, params: DungeonParams(floors: floors))
      ..edit(const DeleteRoom(4));

class _Harness {
  _Harness(this.session, this.exporter, this.clip, this.context);

  final DungeonSession session;
  final FakeMapExporter exporter;
  final FakeClipboard clip;
  final BuildContext context;
}

/// A bare app with Save and Save all buttons, inside the cleared-work
/// SnackBar's listener.
Future<_Harness> _pump(WidgetTester tester, DungeonSession s) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(s.dispose);
  final exporter = FakeMapExporter();
  final clip = FakeClipboard.install(tester);
  late BuildContext context;
  await tester.pumpWidget(DungeonScope(
    session: s,
    child: MapExporterScope(
      exporter: exporter,
      child: MaterialApp(
        theme: delveTheme(density: DelveDensity.desktop),
        home: Scaffold(
          body: UndoNotesSnackBar(
            child: Builder(builder: (c) {
              context = c;
              return Column(children: [
                DelveRaisedButton(
                    label: 'Save', onPressed: () => saveMapPng(c, s)),
                DelveRaisedButton(
                    label: 'Save all', onPressed: () => saveAllFloorsPng(c, s)),
              ]);
            }),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return _Harness(s, exporter, clip, context);
}

/// Runs [action] (which may wait for the rules dialog) and settles.
Future<T> _run<T>(WidgetTester tester, Future<T> Function() action) async {
  final result = action();
  await tester.pumpAndSettle();
  return result;
}

void main() {
  setUpAll(loadBundledFonts);

  group('copy', () {
    testWidgets('an edited map copies a DELVE2 code with the map and says so',
        (tester) async {
      final h = await _pump(tester, _edited());
      await _run(tester, () => copyShareCode(h.context, h.session));
      expect(find.text(kShareCodeCopiedWithMap), findsOneWidget);
      expect(h.clip.text, startsWith(ShareCode.prefix2));
      final parsed = ShareCode.parse(h.clip.text!)! as ShareCodeContent;
      expect(_sameFloors(parsed.floors, h.session.dungeon.floors), isTrue);
    });

    testWidgets('a generated map copies as before', (tester) async {
      final h = await _pump(tester, DungeonSession());
      await _run(tester, () => copyShareCode(h.context, h.session));
      expect(find.text(kShareCodeCopied), findsOneWidget);
      expect(h.clip.text, ShareCode.encode(h.session.params, h.session.rules));
    });
  });

  group('paste a map', () {
    testWidgets('with the same rules: loadShared with the floors',
        (tester) async {
      final source = _edited();
      addTearDown(source.dispose);
      final h = await _pump(tester, DungeonSession());
      h.clip.text = ShareCode.encode(source.params, source.rules,
          floors: source.dungeon.floors);
      expect(await _run(tester, () => pasteShareCode(h.context, h.session)),
          PasteOutcome.loaded);
      expect(h.session.custom, isTrue);
      expect(
          _sameFloors(h.session.dungeon.floors, source.dungeon.floors), isTrue);
      h.session.undo();
      expect(h.session.custom, isFalse);
    });

    testWidgets('"Keep mine" keeps the pasted map under my rules',
        (tester) async {
      final source = _edited(rules: _theirRules);
      addTearDown(source.dispose);
      final h = await _pump(tester, DungeonSession());
      final mine = h.session.rules;
      h.clip.text = ShareCode.encode(source.params, source.rules,
          floors: source.dungeon.floors);
      final pending = pasteShareCode(h.context, h.session);
      await tester.pumpAndSettle();
      expect(find.text(kRulesDialogBodyMap), findsOneWidget);
      expect(find.text(kRulesDialogBody), findsNothing);
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(await pending, PasteOutcome.loaded);
      expect(h.session.rules, same(mine));
      expect(
          _sameFloors(h.session.dungeon.floors, source.dungeon.floors), isTrue);
      expect(
          h.session.dungeon.loot.gold,
          DungeonGenerator(rules: mine)
              .build(source.params, floors: source.dungeon.floors)
              .loot
              .gold);
      expect(h.session.dungeon.loot.gold, isNot(source.dungeon.loot.gold));
    });

    testWidgets('a code without a map keeps the old dialog body',
        (tester) async {
      final source = DungeonSession(rules: _theirRules)..generate();
      addTearDown(source.dispose);
      final h = await _pump(tester, DungeonSession());
      h.clip.text = ShareCode.encode(source.params, source.rules);
      final pending = pasteShareCode(h.context, h.session);
      await tester.pumpAndSettle();
      expect(find.text(kRulesDialogBody), findsOneWidget);
      await tester.tap(find.text('Use its rules'));
      await tester.pumpAndSettle();
      expect(await pending, PasteOutcome.loaded);
    });

    testWidgets(
        'with a library, "Keep mine" opens the map as a new entry '
        'under my rules', (tester) async {
      final source = _edited(rules: _theirRules);
      addTearDown(source.dispose);
      final h = await _pump(tester, DungeonSession());
      final library = await DungeonLibrary.load(store: MemoryPrefsStore());
      addTearDown(library.dispose);
      final mine = HouseRules.defaults();
      h.clip.text = ShareCode.encode(source.params, source.rules,
          floors: source.dungeon.floors);
      final pending = openSharedFromClipboard(h.context,
          session: h.session, library: library, rules: mine);
      await tester.pumpAndSettle();
      expect(find.text(kRulesDialogBodyMap), findsOneWidget);
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(await pending, PasteOutcome.loaded);
      expect(h.session.rules, same(mine));
      expect(h.session.params, source.params, reason: 'never clamped');
      expect(
          _sameFloors(h.session.dungeon.floors, source.dungeon.floors), isTrue);
      expect(library.entries, hasLength(1));
      expect(_sameFloors(library.entries.single.floors, source.dungeon.floors),
          isTrue);
      await library.flush();
    });
  });

  group('PNG', () {
    testWidgets(
        'one floor keeps its name; several save the floor on screen '
        'as -floor-N', (tester) async {
      final h = await _pump(
          tester, DungeonSession(params: const DungeonParams(floors: 3)));
      final d = h.session.dungeon;
      h.session.setFloor(1);
      await tester.pump();
      await tapAndWaitForExport(tester, find.text('Save'), h.exporter);
      final call = h.exporter.calls.last;
      expect(call.suggestedName, mapFileName(d.name, suffix: '-floor-2'));
      expect(call.suggestedName, endsWith('-floor-2.png'));
      expect(pngSize(call.bytes),
          (d.floors[1].width * 48, d.floors[1].height * 48));

      h.session.apply(h.session.params.copyWith(floors: 1));
      await tester.pumpAndSettle();
      await tapAndWaitForExport(tester, find.text('Save'), h.exporter);
      expect(h.exporter.calls.last.suggestedName, mapFileName(d.name));
    });

    testWidgets(
        'all floors: one image as tall as every floor plus its '
        'heading', (tester) async {
      final h = await _pump(
          tester,
          DungeonSession(
              params: const DungeonParams(
                  floors: 3, gridWidth: 20, gridHeight: 22)));
      final d = h.session.dungeon;
      await tapAndWaitForExport(tester, find.text('Save all'), h.exporter);
      final call = h.exporter.calls.last;
      expect(call.suggestedName, mapFileName(d.name, suffix: '-all-floors'));
      const heading = (kFloorHeadingHeight * 2);
      expect(pngSize(call.bytes), (20 * 48, (3 * (22 * 48 + heading)).round()));
      expect(find.text(kMapSaved), findsOneWidget);
    });

    test('floor headings', () {
      final d = DungeonGenerator().generate(const DungeonParams(floors: 2));
      final numbers = [for (final r in d.floors[1].rooms) r.number]..sort();
      expect(floorHeading(d.floors[1], 1),
          'Floor 2 · rooms ${numbers.first}–${numbers.last}');
      expect(
          floorHeading(DungeonLayout.blank(20, 20), 0), 'Floor 1 · no rooms');
    });
  });

  group('cleared-work SnackBar', () {
    test('text for each case', () {
      expect(
          clearedWorkText(const ClearedWork(notes: true)), 'DM notes cleared');
      expect(
          clearedWorkText(const ClearedWork(edits: true)), 'Map edits cleared');
      expect(clearedWorkText(const ClearedWork(edits: true, notes: true)),
          'Map edits and DM notes cleared');
      expect(clearedWorkText(const ClearedWork(floor: 3)), 'Floor 3 removed');
      expect(clearedWorkText(const ClearedWork(floor: 3, toFloor: 5)),
          'Floors 3–5 removed');
      expect(clearedWorkText(const ClearedWork(notes: true, room: 4)),
          'Room 4 and its notes deleted');
    });

    testWidgets('shows what went, and Undo brings it back', (tester) async {
      final h = await _pump(
          tester, DungeonSession(params: const DungeonParams(floors: 3)));
      final s = h.session;

      s.setNote(4, 'bones');
      s.edit(const DeleteRoom(4));
      await tester.pumpAndSettle();
      expect(find.text('Room 4 and its notes deleted'), findsOneWidget);
      expect(find.bySemanticsLabel('Undo, restore room 4'), findsOneWidget);
      await tester.tap(find.byKey(UndoNotesSnackBar.undoKey));
      await tester.pumpAndSettle();
      expect(s.notes, {4: 'bones'});
      expect(find.text('Room 4 and its notes deleted'), findsNothing);

      s.setFloor(2);
      s.edit(const RemoveFloor());
      await tester.pumpAndSettle();
      expect(find.text('Floor 3 removed'), findsOneWidget);

      s.apply(s.params.copyWith(floors: 3));
      s.apply(s.params.copyWith(floors: 1));
      await tester.pumpAndSettle();
      expect(find.text('Floors 2–3 removed'), findsOneWidget);

      s.apply(s.params.copyWith(seed: s.params.seed + 1));
      await tester.pumpAndSettle();
      expect(find.text('Map edits and DM notes cleared'), findsOneWidget);
      s.undo();
      await tester.pumpAndSettle();
      expect(find.text('Map edits and DM notes cleared'), findsNothing);
      s.redo();
      s.edit(const DeleteRoom(2));
      s.apply(s.params.copyWith(seed: s.params.seed + 1));
      await tester.pumpAndSettle();
      expect(find.text('Map edits cleared'), findsOneWidget);
    });

    testWidgets('a later edit closes it, so its Undo cannot pop that edit',
        (tester) async {
      final h = await _pump(tester, DungeonSession());
      final s = h.session;
      s.setNote(4, 'bones');
      s.setNote(5, 'kept');
      s.edit(const DeleteRoom(4));
      await tester.pumpAndSettle();
      expect(find.text('Room 4 and its notes deleted'), findsOneWidget);
      // Another edit, even one that clears nothing.
      s.edit(const DeleteRoom(6));
      await tester.pumpAndSettle();
      expect(find.text('Room 4 and its notes deleted'), findsNothing);
      expect(find.byKey(UndoNotesSnackBar.undoKey), findsNothing);
      expect(s.dungeon.roomByNumber(6), isNull);
      expect(s.notes, {5: 'kept'});
    });
  });
}
