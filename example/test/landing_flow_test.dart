import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'landing/landing_support.dart';
import 'support/app_flow.dart' show exerciseLandingFlow;

// The whole saved-dungeon round trip on a phone: create a dungeon, add a
// DM note, go back to the list, reopen it and find the note; then restart
// the app over the same store and find it still there.

Future<void> _openRoom1AndType(WidgetTester tester, String note) async {
  tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
  await tester.pumpAndSettle();
  final notes = find.bySemanticsLabel(RegExp(r'^DM notes'));
  await tester.ensureVisible(notes);
  await tester.pumpAndSettle();
  await tester.enterText(notes, note);
  await tester.pump();
}

Future<void> _allDungeons(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('More actions'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(MoreMenu.allDungeonsKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('create, note, back, reopen; the entry survives a restart',
      (tester) async {
    setWindow(tester, const Size(390, 844));
    final semantics = tester.ensureSemantics();
    final store = MemoryPrefsStore();
    final prefs = DelvePrefs(store);
    final library = await loadLibrary(tester, store);
    await tester.pumpWidget(DelveDemo(library: library, prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text(LandingScreen.emptyText), findsOneWidget);

    // Create.
    await tester.tap(find.byKey(LandingScreen.newDungeonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneMapScreen), findsOneWidget);
    final session =
        DungeonScope.read(tester.element(find.byType(PhoneMapScreen)));
    final name = session.dungeon.name;

    // Add a note, close the room, back to the list.
    await _openRoom1AndType(tester, 'Ogre den');
    expect(session.notes[1], 'Ogre den');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(session.selectedRoom, isNull);
    await _allDungeons(tester);
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text(name), findsOneWidget);
    expect(find.text('1 saved'), findsOneWidget);
    final id = library.entries.single.id;
    expect(library.entries.single.notes, {1: 'Ogre den'});

    // Reopen: the note is back.
    await tester.tap(find.byKey(DungeonCard.openKey(id)));
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
    await tester.pumpAndSettle();
    expect(find.text('Ogre den'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _allDungeons(tester);

    // Restart over the same store: the writes land first (close() queued
    // them; the old app's dispose flushes anything left).
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.values[SavedDungeonStore.keyFor(id)], contains('Ogre den'));
    final restarted = await DungeonLibrary.load(store: store, now: () => kNow);
    addTearDown(restarted.dispose);
    await tester.pumpWidget(DelveDemo(
        key: UniqueKey(),
        library: restarted,
        prefs: await DelvePrefs.load(store)));
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    expect(restarted.entries.single.notes, {1: 'Ogre den'});
    await tester.tap(find.byKey(DungeonCard.openKey(id)));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Room 1, ')));
    await tester.pumpAndSettle();
    expect(find.text('Ogre den'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('opening and leaving an entry never rewrites the map style',
      (tester) async {
    final l = await pumpLanding(tester, const Size(1280, 800));
    await l.prefs.setPalette(MapPalette.night);
    // Entry b is parchment: opening it changes the session's style only.
    await tester.tap(find.byKey(DungeonCard.openKey('b')));
    await tester.pumpAndSettle();
    expect(l.session(tester).palette, MapPalette.parchment);
    await tester.pump(const Duration(milliseconds: 600));
    expect(l.prefs.palette, MapPalette.night);
    expect(l.store.values[DelvePrefs.paletteKey], 'Night');
    // Choosing a style inside the dungeon does save it as the default.
    l.session(tester).setPalette(MapPalette.classicBlue);
    await tester.pump(const Duration(milliseconds: 600));
    expect(l.prefs.palette, MapPalette.classicBlue);
    await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
    await tester.pumpAndSettle();
    expect(l.library.entry('b')!.palette, MapPalette.classicBlue);
  });

  testWidgets('leaving the app flushes the pending autosave', (tester) async {
    final l = await pumpLanding(tester, const Size(1280, 800));
    await tester.tap(find.byKey(DungeonCard.openKey('c')));
    await tester.pumpAndSettle();
    l.session(tester).setNote(2, 'Pit trap');
    expect(l.library.hasPendingSave, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(l.library.hasPendingSave, isFalse);
    expect(l.library.entry('c')!.notes, {2: 'Pit trap'});
    await tester.pump();
    expect(l.store.values[SavedDungeonStore.keyFor('c')], contains('Pit trap'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  // The integration test's flow, at the Linux window's 1280x720 and a phone.
  for (final size in const [Size(1280, 720), Size(390, 844)]) {
    testWidgets('exerciseLandingFlow at ${sizeName(size)}', (tester) async {
      setWindow(tester, size);
      final store = MemoryPrefsStore();
      final library = await loadLibrary(tester, store);
      await tester
          .pumpWidget(DelveDemo(library: library, prefs: DelvePrefs(store)));
      await tester.pumpAndSettle();
      await exerciseLandingFlow(tester, library);
    });
  }
}
