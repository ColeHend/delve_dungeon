import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/landing/dungeon_actions.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import 'landing_support.dart';

/// [n] saved dungeons, newest first ids '0', '1', ...
List<SavedDungeon> _many(int n) => [
      for (var i = 0; i < n; i++)
        SavedDungeon(
          id: '$i',
          created: DateTime(2026, 11, 1),
          updated: kNow.subtract(Duration(hours: i + 1)),
          params: DungeonParams(seed: 1000 + i),
          rules: HouseRules.defaults(),
        ),
    ];

Finder get _scrollable => find.descendant(
    of: find.byKey(LandingScreen.scrollKey), matching: find.byType(Scrollable));

Future<void> _pick(WidgetTester tester, String id, DungeonAction action) async {
  final row = find.byKey(DungeonCard.openKey(id));
  await tester.scrollUntilVisible(row, 100, scrollable: _scrollable);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(DungeonCard.actionsKey(id)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(action.key));
  await tester.pumpAndSettle();
}

/// The [RRect] the phone row [id] paints its focus ring or hover wash with.
BorderRadius _hoverRadius(WidgetTester tester, String id) {
  final box = tester.widget<DecoratedBox>(find
      .descendant(
          of: find.byKey(DungeonCard.openKey(id)),
          matching: find.byWidgetPredicate((w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground &&
              (w.decoration as BoxDecoration).color ==
                  DelveColors.hoverOverlay))
      .first);
  return (box.decoration as BoxDecoration).borderRadius! as BorderRadius;
}

void main() {
  setUpAll(loadBundledFonts);

  group('rename a name longer than the field allows', () {
    final long = 'A' * kMaxDungeonName;

    testWidgets('saving it untouched keeps the full name', (tester) async {
      final named = SavedDungeon(
        id: 'n',
        title: long,
        created: DateTime(2026, 11, 1),
        updated: kNow.subtract(const Duration(minutes: 5)),
        params: const DungeonParams(seed: 9),
        rules: HouseRules.defaults(),
      );
      final l =
          await pumpLanding(tester, const Size(390, 844), entries: [named]);
      final copy = l.library.duplicate('n')!;
      await tester.pumpAndSettle();
      expect(copy.displayName, '$long (copy)');
      expect(copy.displayName.length, greaterThan(kMaxDungeonName));

      await _pick(tester, copy.id, DungeonAction.rename);
      expect(find.text('60/60'), findsOneWidget);
      // Enter, without editing.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(RenameDialog), findsNothing);
      expect(l.library.entry(copy.id)!.displayName, '$long (copy)');

      // The Save button too.
      await _pick(tester, copy.id, DungeonAction.rename);
      await tester.tap(find.byKey(RenameDialog.saveKey));
      await tester.pumpAndSettle();
      expect(l.library.entry(copy.id)!.displayName, '$long (copy)');

      // An edit still renames.
      await _pick(tester, copy.id, DungeonAction.rename);
      await tester.enterText(find.byKey(RenameDialog.fieldKey), 'Short');
      await tester.tap(find.byKey(RenameDialog.saveKey));
      await tester.pumpAndSettle();
      expect(l.library.entry(copy.id)!.displayName, 'Short');
    });

    testWidgets('a name that fits saves as it is', (tester) async {
      await pumpLanding(tester, const Size(390, 844), entries: const []);
      final context = tester.element(find.byType(LandingScreen));
      final result = showRenameDialog(context, name: long);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(RenameDialog.saveKey));
      await tester.pumpAndSettle();
      expect(await result, long);
    });
  });

  group('rename dialog with the keyboard open', () {
    for (final size in kPhoneSizes) {
      testWidgets('Save and the field sit above it at ${sizeName(size)}',
          (tester) async {
        await pumpLanding(tester, size, entries: const []);
        final context = tester.element(find.byType(LandingScreen));
        showRenameDialog(context, name: 'Ogre caves');
        await tester.pumpAndSettle();
        final keyboard = size.height < 500 ? 200.0 : 300.0;
        tester.view.viewInsets =
            FakeViewPadding(bottom: keyboard * tester.view.devicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        final top = size.height - keyboard;
        // The card scrolls: bring each into view as a user would.
        for (final key in [RenameDialog.fieldKey, RenameDialog.saveKey]) {
          await tester.ensureVisible(find.byKey(key));
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byKey(key)).bottom, lessThanOrEqualTo(top),
              reason: '$key');
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('in landscape the phone header scrolls with the list',
      (tester) async {
    await pumpLanding(tester, const Size(844, 390), entries: _many(10));
    final rules = find.byKey(LandingScreen.houseRulesKey);
    expect(
        find.descendant(
            of: find.byKey(LandingScreen.scrollKey), matching: rules),
        findsOneWidget);
  });

  testWidgets('the phone header stays put while the list scrolls',
      (tester) async {
    await pumpLanding(tester, const Size(390, 844), entries: _many(10));
    final rules = find.byKey(LandingScreen.houseRulesKey);
    final before = tester.getRect(rules);
    await tester.drag(_scrollable, const Offset(0, -600));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(_scrollable).position.pixels;
    expect(position, greaterThan(100));
    expect(tester.getRect(rules), before);
    expect(rules.hitTestable(), findsOneWidget);
    // The list scrolls under the header, not over it.
    expect(
        tester.getTopLeft(_scrollable).dy, greaterThanOrEqualTo(before.bottom));
  });

  group('phone rows keep inside the list\'s rounded corners', () {
    testWidgets('corners per row', (tester) async {
      const r = Radius.circular(DungeonCard.phoneInnerRadius);
      expect(DungeonCard.phoneCorners(0, 1), const BorderRadius.all(r));
      expect(
          DungeonCard.phoneCorners(0, 3), const BorderRadius.vertical(top: r));
      expect(DungeonCard.phoneCorners(1, 3), BorderRadius.zero);
      expect(DungeonCard.phoneCorners(2, 3),
          const BorderRadius.vertical(bottom: r));
      expect(DungeonCard.phoneInnerRadius, DelveRadii.card - 1);
    });

    testWidgets('hover wash follows the corners', (tester) async {
      // A narrow desktop window: touch platforms never report hover.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await pumpLanding(tester, const Size(390, 844), entries: _many(3));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      const r = Radius.circular(DungeonCard.phoneInnerRadius);
      final expected = {
        '0': const BorderRadius.vertical(top: r),
        '1': BorderRadius.zero,
        '2': const BorderRadius.vertical(bottom: r),
      };
      for (final MapEntry(key: id, value: corners) in expected.entries) {
        await mouse.moveTo(
            tester.getCenter(find.byKey(DungeonCard.openKey(id))) -
                const Offset(60, 0));
        await tester.pumpAndSettle();
        expect(_hoverRadius(tester, id), corners, reason: 'row $id');
      }
    });

    testWidgets('the focus ring is drawn inside the row', (tester) async {
      await pumpLanding(tester, const Size(390, 844), entries: _many(3));
      final rows = [
        for (final id in ['0', '1', '2'])
          tester.getRect(find.byKey(DungeonCard.openKey(id)))
      ];
      // Tab until the first row has the keyboard focus.
      var tabs = 0;
      Finder ring() => find.descendant(
          of: find.byKey(DungeonCard.openKey('0')),
          matching:
              find.byWidgetPredicate((w) => w is DelveFocusRing && w.focused));
      while (ring().evaluate().isEmpty && tabs < 20) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        tabs++;
      }
      expect(ring(), findsOneWidget);
      final widget = tester.widget<DelveFocusRing>(ring());
      expect(widget.inset, isTrue);
      expect(widget.borderRadius, DungeonCard.phoneCorners(0, 3));
      // The ring's paint stays inside the row box.
      final paint =
          find.descendant(of: ring(), matching: find.byType(CustomPaint)).first;
      expect(tester.getRect(paint), rows[0],
          reason: 'the ring paints on the row');
      final inner = RRect.fromRectAndCorners(
        (Offset.zero & rows[0].size).deflate(3),
        topLeft: const Radius.circular(DungeonCard.phoneInnerRadius - 3),
        topRight: const Radius.circular(DungeonCard.phoneInnerRadius - 3),
      );
      expect(
          paint,
          paints
            ..something((method, args) =>
                method == #drawRRect &&
                args[0] == inner &&
                (args[1] as Paint).color.toARGB32() ==
                    DelveColors.primary.toARGB32()));
    });
  });
}
