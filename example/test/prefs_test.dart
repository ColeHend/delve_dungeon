import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';

/// A store whose every call throws, like a missing plugin.
class _BrokenStore implements PrefsStore {
  @override
  Future<String?> getString(String key) => throw StateError('no plugin');

  @override
  Future<void> setString(String key, String value) =>
      throw StateError('no plugin');

  @override
  Future<void> remove(String key) => throw StateError('no plugin');

  @override
  Future<Set<String>> keys() => throw StateError('no plugin');
}

void main() {
  setUpAll(loadBundledFonts);

  test('palette round trip through the store', () async {
    final store = MemoryPrefsStore();
    final first = await DelvePrefs.load(store);
    expect(first.palette, MapPalette.classicBlue);
    await first.setPalette(MapPalette.night);
    expect(first.palette, MapPalette.night);
    expect(store.values[DelvePrefs.paletteKey], 'Night');

    final second = await DelvePrefs.load(store);
    expect(second.palette, MapPalette.night);
    for (final p in MapPalette.all) {
      await second.setPalette(p);
      expect((await DelvePrefs.load(store)).palette, p);
    }
  });

  test('unknown or missing palette falls back to Classic blue', () async {
    final unknown = await DelvePrefs.load(
        MemoryPrefsStore({DelvePrefs.paletteKey: 'Neon pink'}));
    expect(unknown.palette, MapPalette.classicBlue);
    expect(DelvePrefs.paletteByName(null), MapPalette.classicBlue);
    expect(DelvePrefs.paletteByName('Parchment'), MapPalette.parchment);
  });

  test('a store that throws gives defaults and swallows writes', () async {
    final prefs = await DelvePrefs.load(_BrokenStore());
    expect(prefs.palette, MapPalette.classicBlue);
    await prefs.setPalette(MapPalette.parchment);
    expect(prefs.palette, MapPalette.parchment);
  });

  testWidgets('DelveDemo saves palette changes; a new one starts in it',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryPrefsStore();

    final prefs = await DelvePrefs.load(store);
    await tester.pumpWidget(DelveDemo(prefs: prefs));
    await tester.pumpAndSettle();
    final session = DungeonScope.read(tester.element(find.byType(Navigator)));
    expect(session.palette, MapPalette.classicBlue);
    expect(store.values, isEmpty);

    // Other changes write nothing; a palette change is saved.
    session.generate();
    await tester.pump();
    expect(store.values, isEmpty);
    session.setPalette(MapPalette.parchment);
    await tester.pump();
    expect(store.values[DelvePrefs.paletteKey], 'Parchment');

    // A fresh app on the same store starts in Parchment.
    await tester.pumpWidget(const SizedBox());
    final reloaded = await DelvePrefs.load(store);
    await tester.pumpWidget(DelveDemo(prefs: reloaded));
    await tester.pumpAndSettle();
    final again = DungeonScope.read(tester.element(find.byType(Navigator)));
    expect(again, isNot(same(session)));
    expect(again.palette, MapPalette.parchment);

    // main()'s shape: an outside session built from the prefs is saved too.
    await tester.pumpWidget(const SizedBox());
    final outside = DungeonSession(palette: reloaded.palette);
    addTearDown(outside.dispose);
    await tester.pumpWidget(DelveDemo(session: outside, prefs: reloaded));
    await tester.pumpAndSettle();
    outside.setPalette(MapPalette.night);
    await tester.pump();
    expect(store.values[DelvePrefs.paletteKey], 'Night');
    await tester.pumpWidget(const SizedBox());
  });

  test('house rules round trip through the store', () async {
    final store = MemoryPrefsStore();
    final first = await DelvePrefs.load(store);
    expect(first.rules, HouseRules.defaults());
    expect(store.values, isEmpty);
    final custom = HouseRules.defaults()
        .copyWith(goldPerCrPerRoom: 40, bossBonus: 5)
        .withPoolItemAdded(Rarity.rare, 'Wand of Wonder');
    await first.setRules(custom);
    expect(first.rules, custom);
    expect(store.values[DelvePrefs.rulesKey], isNotNull);
    expect((await DelvePrefs.load(store)).rules, custom);
  });

  test('unreadable or unusable saved rules fall back to the defaults',
      () async {
    for (final saved in [
      'not json',
      '[1, 2]',
      '{"sizes": {"small": {"minRooms": 5, "maxRooms": 4}}}',
      '{"goldPerCrPerRoom": 999999}',
    ]) {
      final prefs =
          await DelvePrefs.load(MemoryPrefsStore({DelvePrefs.rulesKey: saved}));
      expect(prefs.rules, HouseRules.defaults(), reason: saved);
    }
    // Missing keys fall back one by one (HouseRules.fromJson).
    final partial = await DelvePrefs.load(
        MemoryPrefsStore({DelvePrefs.rulesKey: '{"goldPerCrPerRoom": 30}'}));
    expect(partial.rules, HouseRules.defaults().copyWith(goldPerCrPerRoom: 30));
    final broken = await DelvePrefs.load(_BrokenStore());
    expect(broken.rules, HouseRules.defaults());
    await broken.setRules(partial.rules);
    expect(broken.rules, partial.rules);
  });

  testWidgets('DelveDemo starts with the saved rules', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryPrefsStore();
    final rules = HouseRules.defaults().copyWith(goldPerCrPerRoom: 40);
    await (await DelvePrefs.load(store)).setRules(rules);
    await tester.pumpWidget(DelveDemo(prefs: await DelvePrefs.load(store)));
    await tester.pumpAndSettle();
    final session = DungeonScope.read(tester.element(find.byType(Navigator)));
    expect(session.rules, rules);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('DelveDemo without prefs saves nothing', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const DelveDemo());
    await tester.pumpAndSettle();
    final session = DungeonScope.read(tester.element(find.byType(Navigator)));
    session.setPalette(MapPalette.night);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
