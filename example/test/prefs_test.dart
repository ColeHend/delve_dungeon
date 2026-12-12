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
