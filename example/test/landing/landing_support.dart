import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/dungeon_store.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Shared by the landing tests: a library over a MemoryPrefsStore with a
// fixed clock, three saved dungeons, and DelveDemo pumped with it.

/// The fixed "now" of every landing test.
final kNow = DateTime(2026, 12, 12, 10);

/// Three saved dungeons, newest first once loaded: [a] edited 2 h ago,
/// [b] (named) yesterday, [c] three days ago.
class Saved {
  Saved._();

  static final a = SavedDungeon(
    id: 'a',
    created: DateTime(2026, 12, 1),
    updated: kNow.subtract(const Duration(hours: 2)),
    params: const DungeonParams(seed: 111),
    rules: HouseRules.defaults(),
    notes: const {1: 'Rats in the walls'},
  );

  static final b = SavedDungeon(
    id: 'b',
    title: 'Session 12: Goblin warren',
    created: DateTime(2026, 12, 1),
    updated: kNow.subtract(const Duration(days: 1)),
    params: const DungeonParams(
        seed: 222, size: DungeonSize.medium, rooms: 5, cr: 3),
    rules: HouseRules.defaults(),
    palette: MapPalette.parchment,
  );

  static final c = SavedDungeon(
    id: 'c',
    created: DateTime(2026, 11, 1),
    updated: kNow.subtract(const Duration(days: 3)),
    params: const DungeonParams(seed: 333, cr: 4),
    rules: HouseRules.defaults(),
  );

  /// All three, in an order other than the landing's.
  static List<SavedDungeon> get all => [c, a, b];
}

/// A store holding [entries].
Future<MemoryPrefsStore> storeWith(List<SavedDungeon> entries) async {
  final store = MemoryPrefsStore();
  final saved = SavedDungeonStore(store);
  await saved.load();
  for (final e in entries) {
    saved.save(e);
  }
  await saved.idle;
  return store;
}

/// A library loaded from [store] on the fixed clock.
Future<DungeonLibrary> loadLibrary(
    WidgetTester tester, PrefsStore store) async {
  final library = await DungeonLibrary.load(store: store, now: () => kNow);
  addTearDown(library.dispose);
  return library;
}

/// What [pumpLanding] set up.
class Landing {
  Landing(this.store, this.library, this.prefs);

  final MemoryPrefsStore store;
  final DungeonLibrary library;
  final DelvePrefs prefs;

  /// The app's session.
  DungeonSession session(WidgetTester tester) => DungeonScope.read(
      tester.element(find.byType(LandingScreen, skipOffstage: false)));

  /// Dungeon record keys in the store.
  Iterable<String> get recordKeys => store.values.keys
      .where((k) => k.startsWith(SavedDungeonStore.recordPrefix));
}

/// Sets the window to [size] at pixel ratio 1.
void setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Pumps DelveDemo with a library holding [entries] (default: [Saved.all])
/// at [size], and settles.
Future<Landing> pumpLanding(WidgetTester tester, Size size,
    {List<SavedDungeon>? entries}) async {
  setWindow(tester, size);
  final store = await storeWith(entries ?? Saved.all);
  final library = await loadLibrary(tester, store);
  final prefs = DelvePrefs(store);
  await tester.pumpWidget(DelveDemo(library: library, prefs: prefs));
  await tester.pumpAndSettle();
  return Landing(store, library, prefs);
}

/// The window sizes the landing is checked at.
const kPhoneSizes = [Size(390, 844), Size(844, 390)];
const kDesktopSizes = [Size(1280, 800), Size(1024, 768)];
const kAllSizes = [...kPhoneSizes, ...kDesktopSizes];

/// "390x844".
String sizeName(Size s) => '${s.width.toInt()}x${s.height.toInt()}';
