import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/share_actions.dart' show sameHouseRules;
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/app/undo_snack_bar.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../support/app_flow.dart' show enterOnRulesPage;
import 'landing_support.dart';

// Review fixes for phase 3 of the landing screen: saving house rules from
// the phone New dungeon form applies them to the dungeon being set up,
// and the undo SnackBar closes once the new map has notes of its own or
// another page covers the dungeon route.

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

final _snack = find.text(kNotesCleared);
final _rulesPage = find.byType(HouseRulesScreen);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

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

/// A new map in place: the phone map's Regenerate or the desktop
/// generator's Generate dungeon.
Future<void> _regenerate(WidgetTester tester, Size size) => _tap(
    tester,
    find.bySemanticsLabel(
        usesPhoneLayout(size) ? 'Regenerate' : 'Generate dungeon'));

/// Opens House rules from inside the dungeon route.
Future<void> _openRules(WidgetTester tester, Size size) async {
  if (usesPhoneLayout(size)) {
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('more-house-rules')));
  } else {
    await tester.tap(find.bySemanticsLabel('House rules').first);
    await tester.pumpAndSettle();
  }
  expect(_rulesPage, findsOneWidget);
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets(
      'phone with a library: saving rules from the New dungeon form '
      're-fits the draft and Generate builds with them', (tester) async {
    final l = await pumpLanding(tester, _phone);
    await _tap(tester, find.byKey(LandingScreen.newDungeonKey));
    final s = l.session(tester);
    expect(l.library.isEditing, isTrue);
    expect(l.library.openId, isNull);
    expect(s.started, isFalse);

    // The draft moves to Small (4 rooms).
    await _tap(tester, find.bySemanticsLabel(RegExp('^Small')).first);
    await _tap(tester, find.byKey(const ValueKey('new-dungeon-house-rules')));
    await enterOnRulesPage(tester, 'Small rooms, maximum', '8');
    await enterOnRulesPage(tester, 'Small rooms, minimum', '6');
    await _tap(tester, find.bySemanticsLabel('Save rules'));
    expect(find.text(kRulesSaved), findsOneWidget);
    expect(l.prefs.rules.sizes[DungeonSize.small]!.clampRooms(4), 6);
    // No dungeon has been made yet, so nothing keeps other rules.
    expect(find.byKey(HouseRulesScreen.keptRulesNoticeKey), findsNothing);
    expect(sameHouseRules(s.rules, l.prefs.rules), isTrue);

    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(_rulesPage, findsNothing);
    await _tap(tester, find.byKey(const ValueKey('generate-dungeon')));
    expect(find.byType(PhoneMapScreen), findsOneWidget);
    expect(s.params.size, DungeonSize.small);
    expect(s.params.rooms, 6);
    expect(sameHouseRules(s.rules, l.prefs.rules), isTrue);

    await tester.pump(const Duration(milliseconds: 600));
    final made = l.library.openEntry!;
    expect(made.params.rooms, 6);
    expect(sameHouseRules(made.rules, l.prefs.rules), isTrue);
  });

  for (final size in const [_phone, _desktop]) {
    final name = sizeName(size);

    testWidgets('$name: a note on the new map closes the undo SnackBar',
        (tester) async {
      final l = await pumpLanding(tester, size);
      await _open(tester, 'a');
      final s = l.session(tester);
      await _regenerate(tester, size);
      expect(_snack, findsOneWidget);
      final newMap = s.params;

      s.setNote(2, 'Note B');
      await tester.pumpAndSettle();
      expect(_snack, findsNothing);
      expect(s.params, newMap);
      expect(s.notes, {2: 'Note B'});
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('$name: a purpose on the new map closes the undo SnackBar',
        (tester) async {
      final l = await pumpLanding(tester, size);
      await _open(tester, 'a');
      final s = l.session(tester);
      await _regenerate(tester, size);
      expect(_snack, findsOneWidget);

      s.setPurpose(1, 'Shrine');
      await tester.pumpAndSettle();
      expect(_snack, findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets(
        '$name: with a screen reader the SnackBar persists, but Undo is '
        'gone once the new map has a note', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final l = await pumpLanding(tester, size);
      await _open(tester, 'a');
      final s = l.session(tester);
      await _regenerate(tester, size);
      await tester.pump(const Duration(seconds: 10));
      expect(_snack, findsOneWidget);
      final newMap = s.params;

      s.setNote(2, 'Note B');
      await tester.pumpAndSettle();
      expect(_snack, findsNothing);
      expect(s.params, newMap);
      await tester.pump(const Duration(milliseconds: 600));
      expect(l.library.entry('a')!.notes, {2: 'Note B'});
    });

    testWidgets('$name: opening House rules closes the undo SnackBar',
        (tester) async {
      final l = await pumpLanding(tester, size);
      await _open(tester, 'a');
      final s = l.session(tester);
      await _regenerate(tester, size);
      expect(_snack, findsOneWidget);
      final newMap = s.params;

      await _openRules(tester, size);
      expect(_snack, findsNothing);
      expect(find.byKey(UndoNotesSnackBar.undoKey), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_rulesPage, findsNothing);
      expect(
          find.byType(usesPhoneLayout(size) ? PhoneMapScreen : EditorScreen),
          findsOneWidget);
      expect(_snack, findsNothing);
      expect(s.params, newMap);
      expect(s.notes, isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
    });
  }

  testWidgets('phone: the More menu sheet leaves the undo SnackBar up',
      (tester) async {
    await pumpLanding(tester, _phone);
    await _open(tester, 'a');
    await _regenerate(tester, _phone);
    expect(_snack, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_snack, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
  });
}
