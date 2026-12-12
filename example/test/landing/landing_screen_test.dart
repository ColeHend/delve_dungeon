import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/landing/dungeon_actions.dart';
import 'package:delve_dungeon_example/landing/dungeon_card.dart';
import 'package:delve_dungeon_example/landing/landing_screen.dart';
import 'package:delve_dungeon_example/landing/time_ago.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/more_menu.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../support/app_flow.dart' show FakeClipboard;
import 'landing_support.dart';

final _landing = find.byType(LandingScreen);
final _map = find.byType(PhoneMapScreen);
final _editor = find.byType(EditorScreen);
final _form = find.byType(NewDungeonScreen);

bool _phone(Size s) => usesPhoneLayout(s);

/// The open target of the entry with [id], scrolled into view.
Future<Finder> _row(WidgetTester tester, String id) async {
  final row = find.byKey(DungeonCard.openKey(id));
  await tester.scrollUntilVisible(row, 100,
      scrollable: find.descendant(
          of: find.byKey(LandingScreen.scrollKey),
          matching: find.byType(Scrollable)));
  await tester.pumpAndSettle();
  return row;
}

/// The landing is the only route: no dungeon route, on- or offstage.
void _expectLanding() {
  expect(_landing, findsOneWidget);
  expect(find.byType(DelveShell, skipOffstage: false), findsNothing);
}

/// Taps the way back the layout offers: the More menu's "All dungeons" on
/// phones, the Dungeons tab on desktop.
Future<void> _waysBack(WidgetTester tester, Size size) async {
  if (_phone(size)) {
    await _openAllDungeonsRow(tester);
    await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
  } else {
    await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
  }
  await tester.pumpAndSettle();
}

/// Opens the More menu and scrolls its "All dungeons" row into view (a
/// landscape phone is too short for every row).
Future<void> _openAllDungeonsRow(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('More actions'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(MoreMenu.allDungeonsKey));
  await tester.pumpAndSettle();
}

Future<void> _tapNew(WidgetTester tester, Size size) async {
  if (_phone(size)) {
    final button = find.byKey(LandingScreen.newDungeonKey);
    await tester.scrollUntilVisible(button, -100,
        scrollable: find.descendant(
            of: find.byKey(LandingScreen.scrollKey),
            matching: find.byType(Scrollable)));
    await tester.tap(button);
  } else {
    await tester.tap(find.byKey(LandingTopBar.newDungeonKey));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  test('timeAgo and timeAgoSpoken', () {
    String t(Duration d) => timeAgo(kNow.subtract(d), kNow);
    String s(Duration d) => timeAgoSpoken(kNow.subtract(d), kNow);
    expect(t(const Duration(seconds: 20)), 'just now');
    expect(timeAgo(kNow.add(const Duration(minutes: 5)), kNow), 'just now');
    expect(t(const Duration(minutes: 5)), '5 min ago');
    expect(s(const Duration(minutes: 1)), '1 minute ago');
    expect(t(const Duration(hours: 2)), '2 h ago');
    expect(s(const Duration(hours: 2)), '2 hours ago');
    expect(s(const Duration(hours: 1)), '1 hour ago');
    // 10:00 back to 21:00 the day before: yesterday, not "13 h ago".
    expect(t(const Duration(hours: 13)), 'yesterday');
    expect(t(const Duration(days: 3)), '3 days ago');
    expect(timeAgo(DateTime(2026, 12, 2), kNow), 'Dec 2');
    expect(timeAgoSpoken(DateTime(2026, 12, 2), kNow), 'December 2');
    expect(timeAgo(DateTime(2025, 11, 14), kNow), 'Nov 14, 2025');
  });

  for (final size in kAllSizes) {
    final name = sizeName(size);
    final phone = _phone(size);

    group(name, () {
      testWidgets('empty state', (tester) async {
        await pumpLanding(tester, size, entries: const []);
        expect(find.text(LandingScreen.emptyText), findsOneWidget);
        // Phone: no heading at all. Desktop: the heading without a count.
        expect(
            find.text('Your dungeons'), phone ? findsNothing : findsOneWidget);
        expect(find.textContaining(RegExp(r'^\d+ saved$')), findsNothing);
        expect(find.byType(DungeonCard), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists the entries newest first, with their details',
          (tester) async {
        await pumpLanding(tester, size);
        expect(find.text('3 saved'), findsOneWidget);
        final a = await _row(tester, 'a');
        final b = await _row(tester, 'b');
        final c = await _row(tester, 'c');
        Offset at(Finder f) => tester.getTopLeft(f);
        if (phone) {
          expect(at(a).dy, lessThan(at(b).dy));
          expect(at(b).dy, lessThan(at(c).dy));
        } else {
          // Reading order across the grid.
          final order = [a, b, c].map(at).toList();
          for (var i = 1; i < 3; i++) {
            expect(
                order[i].dy > order[i - 1].dy ||
                    order[i].dy == order[i - 1].dy &&
                        order[i].dx > order[i - 1].dx,
                isTrue);
          }
        }
        final aName = dungeonName(111);
        expect(find.text(aName), findsOneWidget);
        expect(find.text('Session 12: Goblin warren'), findsOneWidget);
        expect(find.text('Edited 2 h ago'), findsOneWidget);
        expect(find.text('Edited yesterday'), findsOneWidget);
        expect(find.text('Edited 3 days ago'), findsOneWidget);
        // The open target and the actions button are siblings with their
        // own labels.
        expect(
            find.bySemanticsLabel(
                RegExp('^${RegExp.escape(aName)}, Large, \\d+ rooms, CR 6, '
                    r'edited 2 hours ago$')),
            findsOneWidget);
        expect(find.bySemanticsLabel('Actions for $aName'), findsOneWidget);
        expect(find.bySemanticsLabel('Actions for Session 12: Goblin warren'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a row opens the map (phone) or the editor (desktop)',
          (tester) async {
        final l = await pumpLanding(tester, size);
        await tester.tap(await _row(tester, 'b'));
        await tester.pumpAndSettle();
        expect(phone ? _map : _editor, findsOneWidget);
        expect(_landing.hitTestable(), findsNothing);
        final s = l.session(tester);
        expect(s.params, Saved.b.params);
        expect(s.palette, MapPalette.parchment);
        expect(s.title, 'Session 12: Goblin warren');
        expect(l.library.openId, 'b');
        if (phone) {
          expect(ModalRoute.of(tester.element(_map))!.settings.name, isNull,
              reason: 'phone pages live in the nested navigator');
        }
        expect(
            ModalRoute.of(tester.element(find.byType(DelveShell)))!
                .settings
                .name,
            LandingScreen.dungeonRouteName);
        await _waysBack(tester, size);
        _expectLanding();
        expect(l.library.isEditing, isFalse);
        // Opening alone changes nothing that is saved.
        expect(l.library.entry('b'), Saved.b);
      });

      testWidgets('a double tap pushes one route', (tester) async {
        await pumpLanding(tester, size);
        final row = await _row(tester, 'a');
        await tester.tap(row);
        await tester.tap(row, warnIfMissed: false);
        await tester.pump();
        await tester.tap(row, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(DelveShell, skipOffstage: false), findsOneWidget);
        await _waysBack(tester, size);
        _expectLanding();
      });

      if (phone) {
        testWidgets('New, then Close or back, saves nothing', (tester) async {
          final l = await pumpLanding(tester, size, entries: const []);
          for (final close in [true, false]) {
            await _tapNew(tester, size);
            expect(_form, findsOneWidget);
            expect(find.text('New dungeon'), findsOneWidget);
            expect(l.session(tester).started, isFalse);
            if (close) {
              await tester.tap(find.byKey(const ValueKey('new-dungeon-close')));
            } else {
              await tester.binding.handlePopRoute();
            }
            await tester.pumpAndSettle();
            _expectLanding();
            await tester.pump(const Duration(milliseconds: 600));
            expect(l.library.entries, isEmpty);
            expect(l.recordKeys, isEmpty);
            expect(find.text(LandingScreen.emptyText), findsOneWidget);
          }
        });

        testWidgets('New uses the saved rules and map style', (tester) async {
          final l = await pumpLanding(tester, size);
          final rules = HouseRules.defaults().copyWith(goldPerCrPerRoom: 70);
          await l.prefs.setRules(rules);
          await l.prefs.setPalette(MapPalette.night);
          // The last dungeon shown is entry b (parchment, default rules).
          await tester.tap(await _row(tester, 'b'));
          await tester.pumpAndSettle();
          await _waysBack(tester, size);
          await _tapNew(tester, size);
          final s = l.session(tester);
          expect(identical(s.rules, rules), isTrue);
          expect(s.palette, MapPalette.night);
          expect(s.params.size, Saved.b.params.size, reason: 'last settings');
          // Generate saves the new dungeon; the form's title follows.
          await tester.tap(find.byKey(const ValueKey('generate-dungeon')));
          await tester.pumpAndSettle();
          expect(_map, findsOneWidget);
          await tester.tap(find.bySemanticsLabel('Back to settings'));
          await tester.pumpAndSettle();
          expect(find.text(PhoneFlow.settingsTitle), findsOneWidget);
          // Close goes back to the map once a dungeon exists.
          await tester.tap(find.byKey(const ValueKey('new-dungeon-close')));
          await tester.pumpAndSettle();
          expect(_map, findsOneWidget);
          await _waysBack(tester, size);
          expect(l.library.entries, hasLength(4));
          expect(l.library.entries.first.palette, MapPalette.night);
          expect(l.prefs.palette, MapPalette.night);
        });

        testWidgets('All dungeons with a room open returns to the landing',
            (tester) async {
          final l = await pumpLanding(tester, size);
          await tester.tap(await _row(tester, 'a'));
          await tester.pumpAndSettle();
          await _openAllDungeonsRow(tester);
          // A room opens under the menu: the map's PopScope now refuses a
          // pop, which a maybePop would stop at.
          l.session(tester).selectRoom(1);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
          await tester.pumpAndSettle();
          _expectLanding();
          // The note the entry had is still saved.
          expect(l.library.entry('a')!.notes, {1: 'Rats in the walls'});
        });

        testWidgets("All dungeons is the More menu's last row", (tester) async {
          await pumpLanding(tester, size);
          await tester.tap(await _row(tester, 'a'));
          await tester.pumpAndSettle();
          await _openAllDungeonsRow(tester);
          // Last row, after House rules.
          expect(
              tester.getTopLeft(find.byKey(MoreMenu.allDungeonsKey)).dy,
              greaterThan(tester
                  .getTopLeft(find.byKey(const ValueKey('more-house-rules')))
                  .dy));
          await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
          await tester.pumpAndSettle();
        });

        testWidgets('actions sheet: rename, duplicate and delete',
            (tester) async {
          final l = await pumpLanding(tester, size);
          Future<void> pick(String id, DungeonAction action) async {
            await _row(tester, id);
            await tester.tap(find.byKey(DungeonCard.actionsKey(id)));
            await tester.pumpAndSettle();
            expect(find.byType(DungeonActionsSheet), findsOneWidget);
            await tester.tap(find.byKey(action.key));
            await tester.pumpAndSettle();
          }

          // The header names the dungeon and its details.
          await _row(tester, 'b');
          await tester.tap(find.byKey(DungeonCard.actionsKey('b')));
          await tester.pumpAndSettle();
          expect(
              find.descendant(
                  of: find.byType(DungeonActionsSheet),
                  matching: find.text('Session 12: Goblin warren')),
              findsOneWidget);
          expect(find.textContaining('· Edited yesterday'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          await pick('b', DungeonAction.rename);
          expect(find.text('Rename dungeon'), findsOneWidget);
          await tester.enterText(
              find.byKey(RenameDialog.fieldKey), 'Ogre caves');
          await tester.pump();
          expect(find.text('10/60'), findsOneWidget);
          await tester.tap(find.byKey(RenameDialog.saveKey));
          await tester.pumpAndSettle();
          expect(l.library.entry('b')!.title, 'Ogre caves');
          expect(find.text('Ogre caves'), findsOneWidget);

          await pick('b', DungeonAction.duplicate);
          expect(l.library.entries, hasLength(4));
          expect(find.text('Ogre caves (copy)'), findsOneWidget);

          await pick('c', DungeonAction.delete);
          expect(find.text('Delete ${dungeonName(333)}?'), findsOneWidget);
          expect(find.text(kDeleteDialogBody), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('delete-confirm')));
          await tester.pumpAndSettle();
          expect(l.library.entry('c'), isNull);
          await tester.pump(const Duration(milliseconds: 10));
          expect(l.recordKeys, hasLength(3));
        });
      } else {
        testWidgets('New starts a saved dungeon in the editor', (tester) async {
          final l = await pumpLanding(tester, size, entries: const []);
          await _tapNew(tester, size);
          expect(_editor, findsOneWidget);
          expect(l.library.entries, hasLength(1));
          final seed = l.session(tester).params.seed;
          await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
          await tester.pumpAndSettle();
          _expectLanding();
          expect(l.library.entries.single.params.seed, seed);
          await tester.pump(const Duration(milliseconds: 10));
          expect(l.recordKeys, hasLength(1));
        });

        testWidgets('the Dungeons tab returns, with a room open too',
            (tester) async {
          final l = await pumpLanding(tester, size);
          await tester.tap(await _row(tester, 'a'));
          await tester.pumpAndSettle();
          final tab = find.byKey(const ValueKey('nav-tab-current'));
          expect(
              tester.getSemantics(tab),
              containsSemantics(
                  label: 'Dungeons',
                  hint: kBackToAllDungeons,
                  isSelected: true,
                  isButton: true,
                  hasTapAction: true));
          l.session(tester).selectRoom(1, openRoomsTab: true);
          await tester.pumpAndSettle();
          await tester.tap(tab);
          await tester.pumpAndSettle();
          _expectLanding();
        });

        testWidgets('actions menu: right-aligned, rename, duplicate, delete',
            (tester) async {
          final l = await pumpLanding(tester, size);
          final kebab = find.byKey(DungeonCard.actionsKey('a'));
          await tester.tap(kebab);
          await tester.pumpAndSettle();
          final rename = find.byKey(DungeonAction.rename.key);
          expect(rename, findsOneWidget);
          expect(
              tester.getSemantics(
                  find.bySemanticsLabel('Actions for ${dungeonName(111)}')),
              containsSemantics(isExpanded: true));
          // 6 px under the kebab, right edges together.
          final panel =
              find.ancestor(of: rename, matching: find.byType(Material)).first;
          expect(tester.getRect(panel).right,
              moreOrLessEquals(tester.getRect(kebab).right, epsilon: 1));
          expect(tester.getRect(panel).top,
              moreOrLessEquals(tester.getRect(kebab).bottom + 6, epsilon: 1));
          // The first row has focus.
          expect(
              Focus.of(tester.element(find.text('Rename'))).hasFocus, isTrue);
          await tester.tap(rename);
          await tester.pumpAndSettle();
          // Empty goes back to the generated name.
          await tester.enterText(find.byKey(RenameDialog.fieldKey), 'Pit');
          await tester.tap(find.byKey(RenameDialog.saveKey));
          await tester.pumpAndSettle();
          expect(l.library.entry('a')!.displayName, 'Pit');
          await tester.tap(kebab);
          await tester.pumpAndSettle();
          await tester.tap(rename);
          await tester.pumpAndSettle();
          expect(find.text('3/60'), findsOneWidget);
          await tester.enterText(find.byKey(RenameDialog.fieldKey), '');
          await tester.tap(find.byKey(RenameDialog.saveKey));
          await tester.pumpAndSettle();
          expect(l.library.entry('a')!.title, isNull);

          await tester.tap(kebab);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(DungeonAction.duplicate.key));
          await tester.pumpAndSettle();
          expect(l.library.entries.first.title, '${dungeonName(111)} (copy)');
          expect(find.byType(DungeonCard), findsNWidgets(4));

          // Cancel keeps it; Delete removes it.
          final cKebab = find.byKey(DungeonCard.actionsKey('c'));
          await tester.ensureVisible(cKebab);
          await tester.pumpAndSettle();
          for (final confirm in [false, true]) {
            await tester.tap(cKebab);
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(DungeonAction.delete.key));
            await tester.pumpAndSettle();
            expect(
                Focus.of(tester.element(find.text('Cancel'))).hasFocus, isTrue);
            await tester.tap(find
                .byKey(ValueKey(confirm ? 'delete-confirm' : 'delete-cancel')));
            await tester.pumpAndSettle();
            expect(l.library.entry('c') == null, confirm);
          }
        });

        testWidgets('crossing the breakpoint keeps the dungeon open',
            (tester) async {
          final l = await pumpLanding(tester, size);
          await tester.tap(await _row(tester, 'a'));
          await tester.pumpAndSettle();
          expect(_editor, findsOneWidget);
          setWindow(tester, const Size(390, 844));
          await tester.pumpAndSettle();
          expect(_map, findsOneWidget);
          expect(l.library.openId, 'a');
          setWindow(tester, size);
          await tester.pumpAndSettle();
          expect(_editor, findsOneWidget);
          expect(find.byType(DelveShell, skipOffstage: false), findsOneWidget);
          await _waysBack(tester, size);
          _expectLanding();
        });
      }

      testWidgets('Open share code creates a new entry', (tester) async {
        final l = await pumpLanding(tester, size);
        const params = DungeonParams(seed: 4242, cr: 9);
        final clip = FakeClipboard.install(tester,
            text: ShareCode.encode(params, HouseRules.defaults()));
        final open = find.byKey(phone
            ? LandingScreen.openShareCodeKey
            : LandingTopBar.openShareCodeKey);
        await tester.tap(open.first);
        await tester.pumpAndSettle();
        expect(phone ? _map : _editor, findsOneWidget);
        expect(l.library.entries, hasLength(4));
        expect(l.library.entries.first.params, params);
        expect(l.session(tester).params, params);
        await _waysBack(tester, size);
        _expectLanding();
        // The others are untouched.
        expect(l.library.entry('a'), Saved.a);

        // Not a share code: a snackbar, nothing opens.
        clip.text = 'hello';
        await tester.tap(open.first);
        await tester.pumpAndSettle();
        expect(find.text(kNotAShareCode), findsOneWidget);
        _expectLanding();
        expect(l.library.entries, hasLength(4));
      });

      testWidgets('a code with other rules asks; Keep mine uses the saved',
          (tester) async {
        final l = await pumpLanding(tester, size, entries: const []);
        final theirs = HouseRules.defaults().copyWith(goldPerCrPerRoom: 90);
        const params = DungeonParams(seed: 77);
        FakeClipboard.install(tester, text: ShareCode.encode(params, theirs));
        await tester.tap(find
            .byKey(phone
                ? LandingScreen.openShareCodeKey
                : LandingTopBar.openShareCodeKey)
            .first);
        await tester.pumpAndSettle();
        expect(find.text(kRulesDialogTitle), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('rules-keep-mine')));
        await tester.pumpAndSettle();
        expect(sameHouseRules(l.library.entries.single.rules, theirs), isFalse);
        expect(sameHouseRules(l.library.entries.single.rules, l.prefs.rules),
            isTrue);
        await _waysBack(tester, size);
        _expectLanding();
      });

      testWidgets(
          'House rules, then Generate with these rules, opens a new '
          'entry', (tester) async {
        final l = await pumpLanding(tester, size);
        await tester.tap(phone
            ? find.byKey(LandingScreen.houseRulesKey)
            : find.bySemanticsLabel('House rules').first);
        await tester.pumpAndSettle();
        expect(find.byType(HouseRulesScreen), findsOneWidget);
        final generate = find.text('Generate with these rules');
        await tester.ensureVisible(generate);
        await tester.pumpAndSettle();
        await tester.tap(generate);
        await tester.pumpAndSettle();
        expect(phone ? _map : _editor, findsOneWidget);
        expect(l.library.entries, hasLength(4));
        expect(l.library.openId, l.library.entries.first.id);
        await _waysBack(tester, size);
        _expectLanding();
      });

      testWidgets('mid-pop the outgoing page shows its own dungeon',
          (tester) async {
        final l = await pumpLanding(tester, size);
        await tester.tap(await _row(tester, 'c'));
        await tester.pumpAndSettle();
        final s = l.session(tester);
        final shown = s.dungeon.name;
        final resets = s.resetCount;
        if (phone) {
          await _openAllDungeonsRow(tester);
          await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
        } else {
          await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
        }
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(s.dungeon.name, shown);
          expect(find.text(shown), findsWidgets);
          expect(s.resetCount, resets, reason: 'no reset while leaving');
          expect(l.library.isEditing, isFalse, reason: 'closed at once');
        }
        await tester.pumpAndSettle();
        _expectLanding();
      });

      testWidgets('taps during the pop animation open nothing',
          (tester) async {
        final l = await pumpLanding(tester, size);
        await tester.tap(await _row(tester, 'c'));
        await tester.pumpAndSettle();
        final s = l.session(tester);
        final shown = s.dungeon.name;
        if (phone) {
          await _openAllDungeonsRow(tester);
          await tester.tap(find.byKey(MoreMenu.allDungeonsKey));
        } else {
          await tester.tap(find.byKey(const ValueKey('nav-tab-current')));
        }
        // The leaving route ignores pointers, so taps reach the landing as
        // soon as it is uncovered. Tap a card the first frame it can be
        // hit, while the route is still animating out. (No _row here: it
        // settles the animation before tapping.)
        final other = find.byKey(DungeonCard.openKey(
            l.library.entries.firstWhere((e) => e.id != 'c').id));
        var tapped = false;
        for (var i = 0; i < 40 && !tapped; i++) {
          await tester.pump(const Duration(milliseconds: 10));
          if (find.byType(DelveShell).evaluate().isEmpty) break;
          if (other.hitTestable().evaluate().isNotEmpty) {
            await tester.tap(other.hitTestable());
            tapped = true;
          }
        }
        expect(tapped, isTrue,
            reason: 'the landing became tappable before the route was gone');
        await tester.pump(const Duration(milliseconds: 10));
        expect(s.dungeon.name, shown, reason: 'the outgoing page keeps its map');
        await tester.pumpAndSettle();
        _expectLanding();
        expect(l.library.isEditing, isFalse);
      });
    });
  }

  // No fixed height clips at large text: the landing, both empty and full,
  // scrolled through, then its sheet or menu and both dialogs.
  for (final size in const [
    Size(390, 844),
    Size(360, 640),
    Size(844, 390),
    ...kDesktopSizes,
  ]) {
    testWidgets('text scale 2.0 overflows nothing at ${sizeName(size)}',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      Future<void> scrollThrough() async {
        final position = tester
            .state<ScrollableState>(find.descendant(
                of: find.byKey(LandingScreen.scrollKey),
                matching: find.byType(Scrollable)))
            .position;
        while (true) {
          expect(tester.takeException(), isNull,
              reason: 'at ${position.pixels}');
          if (position.pixels >= position.maxScrollExtent) break;
          position.jumpTo(
              (position.pixels + 200).clamp(0.0, position.maxScrollExtent));
          await tester.pump();
        }
        position.jumpTo(0);
        await tester.pump();
      }

      await pumpLanding(tester, size, entries: const []);
      await scrollThrough();
      await tester.pumpWidget(const SizedBox());
      await pumpLanding(tester, size);
      await scrollThrough();
      if (!_phone(size)) {
        // The card grows with the text: its last line stays inside it.
        final card = tester.getRect(find.byKey(const ValueKey('dungeon-a')));
        final edited = tester.getRect(find.text('Edited 2 h ago'));
        expect(edited.bottom, lessThanOrEqualTo(card.bottom - 16));
      }
      final kebab = find.byKey(DungeonCard.actionsKey('a'));
      await tester.ensureVisible(kebab);
      await tester.pumpAndSettle();
      for (final action in [DungeonAction.rename, DungeonAction.delete]) {
        await tester.tap(kebab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(action.key));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(action.key));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: action.name);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
    });
  }
}
