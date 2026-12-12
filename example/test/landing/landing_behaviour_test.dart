import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/app/undo_snack_bar.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../support/app_flow.dart'
    show FakeClipboard, enterOnRulesPage, tapAndWaitForExport;
import 'landing_support.dart';

// Phase 3 of the landing screen: what changes inside a saved dungeon when
// the app has a library. The undo SnackBar after a new map drops notes,
// the House rules page editing the saved rules (new dungeons only), paste
// opening a new entry, and the entry's title in the map headers and the
// PNG file name.

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

final _map = find.byType(PhoneMapScreen);
final _editor = find.byType(EditorScreen);
final _rulesPage = find.byType(HouseRulesScreen);
final _snack = find.text(kNotesCleared);

/// Rules other than the saved (default) ones.
final _oldRules = HouseRules.defaults().copyWith(goldPerCrPerRoom: 90);

/// A dungeon saved with [_oldRules] and a note.
final _old = SavedDungeon(
  id: 'old',
  created: DateTime(2026, 11, 1),
  updated: kNow.subtract(const Duration(minutes: 30)),
  params: const DungeonParams(seed: 555, cr: 4),
  rules: _oldRules,
  notes: const {1: 'Old bones'},
);

/// Opens the saved dungeon [id] from the landing.
Future<void> _open(WidgetTester tester, String id) async {
  final row = find.byKey(DungeonCard.openKey(id));
  await tester.scrollUntilVisible(row, 100,
      scrollable: find.descendant(
          of: find.byKey(LandingScreen.scrollKey),
          matching: find.byType(Scrollable)));
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// The phone map's More menu row with [key], scrolled into view and
/// tapped.
Future<void> _moreRow(WidgetTester tester, Key key) async {
  await tester.tap(find.bySemanticsLabel('More actions'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// The desktop Export menu's row with [key].
Future<void> _exportRow(WidgetTester tester, Key key) async {
  await tester.tap(find.text('Export'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// Opens House rules from inside the dungeon route.
Future<void> _openRules(WidgetTester tester, Size size) async {
  if (usesPhoneLayout(size)) {
    await _moreRow(tester, const ValueKey('more-house-rules'));
  } else {
    await tester.tap(find.bySemanticsLabel('House rules').first);
    await tester.pumpAndSettle();
  }
  expect(_rulesPage, findsOneWidget);
}

/// Taps "Generate with these rules" on the House rules page.
Future<void> _generateWithRules(WidgetTester tester) async {
  final generate = find.text('Generate with these rules');
  await tester.ensureVisible(generate);
  await tester.pumpAndSettle();
  await tester.tap(generate);
  await tester.pumpAndSettle();
}

/// What is saved in the store for [id], read back from it.
Future<SavedDungeon?> _stored(Landing l, String id) async {
  await l.library.flush();
  final all = await SavedDungeonStore(l.store).load();
  for (final e in all) {
    if (e.id == id) return e;
  }
  return null;
}

/// A new map in place: the phone map's Regenerate or the desktop
/// generator's Generate dungeon.
Future<void> _regenerate(WidgetTester tester, Size size) async {
  final button = find.bySemanticsLabel(
      usesPhoneLayout(size) ? 'Regenerate' : 'Generate dungeon');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  group('undo SnackBar', () {
    for (final size in const [_phone, _desktop]) {
      final name = sizeName(size);

      testWidgets(
          '$name: a new map that drops notes offers Undo, which '
          'brings them back and saves them', (tester) async {
        final l = await pumpLanding(tester, size);
        await _open(tester, 'a');
        final s = l.session(tester);
        final before = s.params;
        expect(s.notes, Saved.a.notes);

        await _regenerate(tester, size);
        expect(s.params, isNot(before));
        expect(s.notes, isEmpty);
        expect(_snack, findsOneWidget);
        expect(find.bySemanticsLabel(kUndoNotesSemanticLabel), findsOneWidget);
        // The autosave writes the emptied entry first.
        await tester.pump(const Duration(milliseconds: 600));
        expect(l.library.entry('a')!.notes, isEmpty);

        await tester.tap(find.byKey(UndoNotesSnackBar.undoKey));
        await tester.pumpAndSettle();
        expect(s.params, before);
        expect(s.notes, Saved.a.notes);
        expect(_snack, findsNothing);

        await tester.pump(const Duration(milliseconds: 500));
        expect(l.library.hasPendingSave, isFalse);
        expect(l.library.entry('a')!.notes, Saved.a.notes);
        expect(l.library.entry('a')!.params, before);
        expect((await _stored(l, 'a'))!.notes, Saved.a.notes);
      });

      testWidgets('$name: Undo right away leaves the entry with its notes',
          (tester) async {
        final l = await pumpLanding(tester, size);
        await _open(tester, 'a');
        await _regenerate(tester, size);
        expect(_snack, findsOneWidget);
        await tester.tap(find.byKey(UndoNotesSnackBar.undoKey));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 500));
        final saved = l.library.entry('a')!;
        expect(saved.params, Saved.a.params);
        expect(saved.notes, Saved.a.notes);
        expect((await _stored(l, 'a'))!.notes, Saved.a.notes);
      });

      testWidgets('$name: no SnackBar when there were no notes',
          (tester) async {
        final l = await pumpLanding(tester, size);
        await _open(tester, 'c');
        expect(l.session(tester).notes, isEmpty);
        await _regenerate(tester, size);
        expect(_snack, findsNothing);
        await tester.pump(const Duration(milliseconds: 500));
      });
    }

    testWidgets('phone: the SnackBar floats above the loot peek',
        (tester) async {
      await pumpLanding(tester, _phone);
      await _open(tester, 'a');
      await _regenerate(tester, _phone);
      // The SnackBar's card (the widget itself includes its margin).
      final bar = tester.getRect(find
          .descendant(
              of: find.byType(SnackBar), matching: find.byType(Material))
          .first);
      final peek =
          tester.getRect(find.byKey(const ValueKey('phone-loot-peek')));
      expect(bar.bottom, lessThanOrEqualTo(peek.top - 10 + 0.5));
      expect(bar.left, 15);
      // At least 48 tall, the action at least 36.
      expect(bar.height, greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byKey(UndoNotesSnackBar.undoKey)).height,
          greaterThanOrEqualTo(36));
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('desktop: Ctrl+Z restores the notes and closes the SnackBar',
        (tester) async {
      final l = await pumpLanding(tester, _desktop);
      await _open(tester, 'a');
      final s = l.session(tester);
      await _regenerate(tester, _desktop);
      expect(_snack, findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(s.notes, Saved.a.notes);
      expect(_snack, findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('leaving the dungeon closes the SnackBar', (tester) async {
      await pumpLanding(tester, _desktop);
      await _open(tester, 'a');
      await _regenerate(tester, _desktop);
      expect(_snack, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
      await tester.pumpAndSettle();
      expect(find.byType(LandingScreen), findsOneWidget);
      expect(_snack, findsNothing);
    });

    testWidgets(
        'desktop: the action has its own spoken label and no stock '
        'button', (tester) async {
      await pumpLanding(tester, _desktop);
      await _open(tester, 'a');
      await _regenerate(tester, _desktop);
      expect(_snack, findsOneWidget);
      // The top bar's Undo stays the only control read as just "Undo".
      expect(find.bySemanticsLabel('Undo'), findsOneWidget);
      expect(find.bySemanticsLabel(kUndoNotesSemanticLabel), findsOneWidget);
      expect(find.byType(SnackBarAction), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
    });

    for (final size in const [Size(360, 640), Size(844, 390), _desktop]) {
      testWidgets(
          'text scale 2.0: the SnackBar and the rules notice fit at '
          '${sizeName(size)}', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpLanding(tester, size, entries: [_old]);
        await _open(tester, 'old');
        await _regenerate(tester, size);
        expect(_snack, findsOneWidget);
        expect(tester.getSize(find.byKey(UndoNotesSnackBar.undoKey)).height,
            greaterThanOrEqualTo(36));
        await tester.tap(find.byKey(UndoNotesSnackBar.undoKey));
        await tester.pumpAndSettle();
        await _openRules(tester, size);
        final notice = find.byKey(HouseRulesScreen.keptRulesNoticeKey);
        await tester.ensureVisible(notice);
        await tester.pumpAndSettle();
        expect(notice, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
      });
    }

    testWidgets('without a library a new map shows no SnackBar',
        (tester) async {
      setWindow(tester, _desktop);
      final session = DungeonSession(started: true);
      addTearDown(session.dispose);
      await tester.pumpWidget(DelveDemo(session: session));
      await tester.pumpAndSettle();
      session.setNote(1, 'A note');
      await tester.pump();
      await _regenerate(tester, _desktop);
      expect(session.notes, isEmpty);
      expect(session.notesClearedCount, 1);
      expect(_snack, findsNothing);
    });
  });

  group('House rules with a library', () {
    for (final size in const [_phone, _desktop]) {
      final name = sizeName(size);

      testWidgets(
          '$name: inside an old-rules entry the page edits the saved rules '
          'and says the entry keeps its own', (tester) async {
        final l = await pumpLanding(tester, size, entries: [_old, Saved.a]);
        await _open(tester, 'old');
        final s = l.session(tester);
        expect(s.rules, _oldRules);
        await _openRules(tester, size);
        expect(find.byKey(HouseRulesScreen.keptRulesNoticeKey), findsOneWidget);
        expect(find.text(kKeptRulesNotice), findsOneWidget);
        expect(find.byKey(HouseRulesScreen.sharedNoticeKey), findsNothing);
        expect(find.text('Use my saved rules'), findsNothing);
        expect(find.text('Save them'), findsNothing);

        // The draft is the saved rules, not the entry's: leaving at once
        // asks nothing.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(kDiscardTitle), findsNothing);
        expect(_rulesPage, findsNothing);

        // Edit and save: prefs change, the entry and its snapshot do not.
        await _openRules(tester, size);
        await enterOnRulesPage(tester, 'Gold per CR per room', '40');
        final save = find.text('Save rules').last;
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text(kRulesSaved), findsOneWidget);
        expect(l.prefs.rules.goldPerCrPerRoom, 40);
        expect((await DelvePrefs.load(l.store)).rules.goldPerCrPerRoom, 40);
        expect(s.rules, _oldRules);
        expect(s.params, _old.params);
        // Still the entry's notice (its rules differ from the new saved
        // ones too), and nothing left to save.
        expect(find.byKey(HouseRulesScreen.keptRulesNoticeKey), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(kDiscardTitle), findsNothing);
        expect(usesPhoneLayout(size) ? _map : _editor, findsOneWidget);
        expect(l.library.openId, 'old');
        expect(l.library.entry('old'), _old);
        expect(await _stored(l, 'old'), _old);
      });

      testWidgets('$name: an entry on the saved rules shows no notice',
          (tester) async {
        await pumpLanding(tester, size);
        await _open(tester, 'a');
        await _openRules(tester, size);
        expect(find.byKey(HouseRulesScreen.keptRulesNoticeKey), findsNothing);
        expect(find.byKey(HouseRulesScreen.sharedNoticeKey), findsNothing);
      });

      testWidgets(
          '$name: Generate with these rules inside an entry opens a new '
          'entry and keeps the old one', (tester) async {
        final l = await pumpLanding(tester, size, entries: [_old, Saved.a]);
        await _open(tester, 'old');
        await _openRules(tester, size);
        await _generateWithRules(tester);

        expect(_rulesPage, findsNothing);
        expect(usesPhoneLayout(size) ? _map : _editor, findsOneWidget);
        expect(find.byType(DelveShell), findsOneWidget);
        expect(l.library.entries, hasLength(3));
        final made = l.library.openEntry!;
        expect(made.id, isNot('old'));
        final s = l.session(tester);
        expect(sameHouseRules(s.rules, l.prefs.rules), isTrue);
        expect(sameHouseRules(made.rules, l.prefs.rules), isTrue);
        expect(s.params.seed, isNot(_old.params.seed));
        expect(s.canUndo, isFalse);
        expect(s.notes, isEmpty);
        expect(_snack, findsNothing);
        expect(l.library.entry('old'), _old);
        expect(await _stored(l, 'old'), _old);
      });

      testWidgets(
          '$name: from the landing, no notice; Generate with these rules '
          'makes exactly one entry, with one history step', (tester) async {
        final l = await pumpLanding(tester, size, entries: [_old]);
        await tester.tap(usesPhoneLayout(size)
            ? find.byKey(LandingScreen.houseRulesKey)
            : find.bySemanticsLabel('House rules').first);
        await tester.pumpAndSettle();
        expect(_rulesPage, findsOneWidget);
        expect(find.byKey(HouseRulesScreen.keptRulesNoticeKey), findsNothing);
        expect(find.byKey(HouseRulesScreen.sharedNoticeKey), findsNothing);

        await _generateWithRules(tester);
        expect(usesPhoneLayout(size) ? _map : _editor, findsOneWidget);
        expect(l.library.entries, hasLength(2));
        final s = l.session(tester);
        expect(l.library.openId, l.library.entries.first.id);
        expect(l.library.openEntry!.params, s.params);
        expect(s.canUndo, isFalse);
        expect(l.library.entry('old'), _old);
        await tester.pump(const Duration(milliseconds: 500));
      });
    }

    testWidgets('the discard dialog still guards unsaved edits',
        (tester) async {
      final l = await pumpLanding(tester, _desktop, entries: [_old]);
      await _open(tester, 'old');
      await _openRules(tester, _desktop);
      await enterOnRulesPage(tester, 'Gold per CR per room', '41');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(kDiscardTitle), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rules-discard')));
      await tester.pumpAndSettle();
      expect(_rulesPage, findsNothing);
      expect(l.prefs.rules, HouseRules.defaults());
      expect(l.session(tester).rules, _oldRules);
    });
  });

  group('paste inside a dungeon with a library', () {
    testWidgets('desktop Export: a new entry; the open one keeps its notes',
        (tester) async {
      final l = await pumpLanding(tester, _desktop);
      await _open(tester, 'a');
      const params = DungeonParams(seed: 4242, cr: 9);
      FakeClipboard.install(tester,
          text: ShareCode.encode(params, HouseRules.defaults()));
      await _exportRow(tester, ExportMenu.pasteKey);

      expect(find.text(kDungeonLoaded), findsOneWidget);
      expect(_editor, findsOneWidget);
      expect(l.library.entries, hasLength(4));
      expect(l.library.openId, isNot('a'));
      final s = l.session(tester);
      expect(s.params, params);
      expect(s.canUndo, isFalse);
      expect(_snack, findsNothing);
      expect(l.library.entry('a'), Saved.a);
      expect(await _stored(l, 'a'), Saved.a);
    });

    testWidgets(
        'desktop Export: the code is compared with the saved rules, '
        'and Keep mine means them', (tester) async {
      final l = await pumpLanding(tester, _desktop, entries: [_old]);
      await _open(tester, 'old');
      // The open entry's own rules: pasting into it would ask nothing, but
      // they are not the saved ones.
      const params = DungeonParams(seed: 31337, cr: 2);
      FakeClipboard.install(tester, text: ShareCode.encode(params, _oldRules));
      await _exportRow(tester, ExportMenu.pasteKey);
      expect(find.text(kRulesDialogTitle), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rules-keep-mine')));
      await tester.pumpAndSettle();
      final s = l.session(tester);
      expect(sameHouseRules(s.rules, l.prefs.rules), isTrue);
      expect(s.params, params.withSize(params.size, l.prefs.rules));
      expect(l.library.entries, hasLength(2));
      expect(l.library.entry('old'), _old);
    });

    testWidgets(
        'phone More: a new entry on the map; a code on the saved rules '
        'asks nothing inside an old-rules entry', (tester) async {
      final l = await pumpLanding(tester, _phone, entries: [_old]);
      await _open(tester, 'old');
      const params = DungeonParams(seed: 8080, cr: 5);
      FakeClipboard.install(tester,
          text: ShareCode.encode(params, HouseRules.defaults()));
      await _moreRow(tester, const ValueKey('more-paste-share-code'));

      expect(find.text(kRulesDialogTitle), findsNothing);
      expect(find.text(kDungeonLoaded), findsOneWidget);
      expect(_map, findsOneWidget);
      final s = l.session(tester);
      expect(s.params, params);
      expect(sameHouseRules(s.rules, HouseRules.defaults()), isTrue);
      expect(l.library.entries, hasLength(2));
      expect(l.library.openId, isNot('old'));
      expect(l.library.entry('old'), _old);
      expect((await _stored(l, 'old'))!.notes, _old.notes);
    });

    testWidgets('phone More: a bare seed uses the settings and saved rules',
        (tester) async {
      final l = await pumpLanding(tester, _phone, entries: [_old]);
      await _open(tester, 'old');
      FakeClipboard.install(tester, text: formatSeed(9999));
      await _moreRow(tester, const ValueKey('more-paste-share-code'));
      final s = l.session(tester);
      expect(s.params.seed, 9999);
      expect(s.params.cr, _old.params.cr);
      expect(sameHouseRules(s.rules, l.prefs.rules), isTrue);
      expect(l.library.entries, hasLength(2));
      expect(l.library.entry('old'), _old);
    });
  });

  group('displayName', () {
    testWidgets('phone: a named entry shows its title in the map header',
        (tester) async {
      final l = await pumpLanding(tester, _phone);
      await _open(tester, 'b');
      final title =
          tester.widget<Text>(find.byKey(const ValueKey('phone-map-title')));
      expect(title.data, Saved.b.title);
      expect(l.session(tester).displayName, Saved.b.title);
      expect(find.text(l.session(tester).dungeon.name), findsNothing);
    });

    testWidgets(
        'desktop: a named entry shows its title, and the PNG is named '
        'after it', (tester) async {
      setWindow(tester, _desktop);
      final store = await storeWith(Saved.all);
      final library = await loadLibrary(tester, store);
      final exporter = FakeMapExporter();
      await tester.pumpWidget(DelveDemo(
          library: library, prefs: DelvePrefs(store), exporter: exporter));
      await tester.pumpAndSettle();
      await _open(tester, 'b');
      final title =
          tester.widget<Text>(find.byKey(const ValueKey('dungeon-name')));
      expect(title.data, Saved.b.title);

      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      await tapAndWaitForExport(
          tester, find.byKey(ExportMenu.saveKey), exporter);
      expect(
          exporter.calls.single.suggestedName, 'Session 12 Goblin warren.png');
      expect(exporter.calls.single.suggestedName, mapFileName(Saved.b.title!));
    });

    testWidgets('an unnamed entry shows the generated name', (tester) async {
      final l = await pumpLanding(tester, _desktop);
      await _open(tester, 'c');
      final title =
          tester.widget<Text>(find.byKey(const ValueKey('dungeon-name')));
      expect(title.data, l.session(tester).dungeon.name);
    });
  });
}
