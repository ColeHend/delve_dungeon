import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/saved_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/rules/house_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';
import '../landing/landing_support.dart';
import 'a11y_support.dart';

// Phase 6 acceptance: every screen at text scale 1.3 and 2.0, on phone and
// desktop windows, scrolled through each of its scroll views. At both
// scales nothing overflows (no RenderFlex overflow or other layout
// error). At 1.3 no text is cut without showing it: no paragraph is
// shorter than its text needs (a fixed height squeezing it), none is cut
// sideways without an ellipsis, and no text field is shorter than its
// line. An ellipsis on a label that hits its line limit is allowed.

const _phones = [Size(390, 844), Size(360, 640), Size(844, 390)];

// The phone map's edit UI is also checked at 640 x 360, where the
// landscape dock wraps 4 + 3.
const _editPhones = [..._phones, Size(640, 360)];
const _desktops = [Size(1280, 800), Size(1024, 768)];

String _describe(RenderObject r) {
  final text = r is RenderParagraph ? '"${r.text.toPlainText()}"' : '';
  return '${r.runtimeType} $text '
      '${(r as RenderBox).size} (${r.debugCreator})';
}

/// Text that is cut without the user being told: see the file comment.
List<String> _silentClips(WidgetTester tester) {
  final problems = <String>[];
  void visit(RenderObject r) {
    if (r is RenderParagraph && r.hasSize && !r.size.isEmpty) {
      final needH = r.getMaxIntrinsicHeight(r.size.width);
      if (needH > r.size.height + 0.5) {
        problems.add('cut vertically (needs ${needH.toStringAsFixed(1)}): '
            '${_describe(r)}');
      }
      final ellipsis = r.overflow == TextOverflow.ellipsis ||
          r.overflow == TextOverflow.fade;
      if (!ellipsis) {
        final needW = r.getMaxIntrinsicWidth(double.infinity);
        if (!r.softWrap && needW > r.size.width + 0.5) {
          problems.add('cut sideways (needs ${needW.toStringAsFixed(1)}): '
              '${_describe(r)}');
        } else if (r.didExceedMaxLines) {
          problems.add('lines cut without an ellipsis: ${_describe(r)}');
        }
      }
    }
    if (r is RenderEditable && r.hasSize && r.size.height > 0) {
      if (r.preferredLineHeight > r.size.height + 0.5) {
        problems.add('text field shorter than its line '
            '(${r.preferredLineHeight.toStringAsFixed(1)}): '
            '${r.size} (${r.debugCreator})');
      }
    }
    r.visitChildren(visit);
  }

  for (final view in tester.binding.renderViews) {
    visit(view);
  }
  return problems;
}

/// Checks the current screen, then scrolls each scroll view through its
/// whole extent and checks again at each step.
Future<void> _check(WidgetTester tester, String where,
    {required bool clips}) async {
  final problems = <String>{};
  Future<void> look(String at) async {
    final e = tester.takeException();
    if (e != null) {
      // The overflow report names the widget that overflowed.
      var text = e is FlutterError ? e.toStringDeep() : '$e';
      if (text.length > 1500) text = text.substring(0, 1500);
      problems.add('$at: exception: $text');
    }
    if (clips) {
      for (final p in _silentClips(tester)) {
        problems.add('$at: $p');
      }
    }
  }

  await look(where);
  final positions = [
    for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable)))
      s.position,
  ];
  for (final pos in positions) {
    if (!pos.hasContentDimensions || pos.maxScrollExtent <= 0) continue;
    final step = pos.viewportDimension * 0.8;
    for (var o = 0.0; o < pos.maxScrollExtent + step; o += step) {
      pos.jumpTo(o.clamp(pos.minScrollExtent, pos.maxScrollExtent));
      await tester.pump();
      await look('$where (scrolled ${pos.axis.name} to ${o.round()})');
    }
    pos.jumpTo(0);
    await tester.pump();
  }
  expect(problems, isEmpty, reason: problems.join('\n'));
}

void _scale(WidgetTester tester, double scale) {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

String _name(Size s) => '${s.width.toInt()}x${s.height.toInt()}';

void main() {
  setUpAll(loadBundledFonts);
  setUp(() => EditableText.debugDeterministicCursor = true);
  tearDown(() => EditableText.debugDeterministicCursor = false);

  testWidgets('the clip check catches squeezed and cut text', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A fixed height shorter than the line.
            SizedBox(
                height: 10,
                child: Text('squeezed', style: TextStyle(fontSize: 20))),
            // Cut sideways with no ellipsis.
            SizedBox(
                width: 20,
                child: Text('cut off',
                    softWrap: false, overflow: TextOverflow.clip)),
            // An ellipsis is allowed.
            SizedBox(
                width: 20,
                child: Text('ellipsis',
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    ));
    final problems = _silentClips(tester);
    expect(problems, hasLength(2), reason: problems.join('\n'));
    expect(problems.any((p) => p.contains('"squeezed"')), isTrue);
    expect(problems.any((p) => p.contains('"cut off"')), isTrue);
  });

  testWidgets('swipe down closes the Room and Loot sheets, at 2.0 too',
      (tester) async {
    _scale(tester, 2.0);
    final session = await pumpDelve(tester, size: const Size(390, 844));
    final room = session.dungeon.layout.roomByNumber(1);
    session.selectRoom(1);
    await tester.pumpAndSettle();
    // The header's last line (the room's size), well below the 72 px the
    // drag strip has at 1.0: the strip grows with the text.
    final dims = find.textContaining('${room.width}×${room.height} sq');
    expect(dims, findsOneWidget);
    await tester.drag(dims, const Offset(0, 300), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(session.selectedRoom, isNull);

    await tester.tap(find.bySemanticsLabel('Open loot sheet'));
    await tester.pumpAndSettle();
    expect(find.text('LOOT SCORE'), findsOneWidget);
    await tester.drag(find.text('Loot').last, const Offset(0, 500),
        warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('LOOT SCORE'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final scale in const [1.3, 2.0]) {
    final clips = scale == 1.3;

    for (final size in _editPhones) {
      final at = '${_name(size)} @$scale';

      testWidgets('phone map editing $at', (tester) async {
        _scale(tester, scale);
        final session = DungeonSession(started: true);
        session.apply(session.params.copyWith(floors: 2));
        await pumpDelve(tester, size: size, session: session);
        for (final tool in [DelveTool.drawRoom, DelveTool.placeStairs]) {
          session.setTool(tool);
          await tester.pumpAndSettle();
          await _check(tester, tool.label, clips: clips);
        }
        session.setTool(DelveTool.select);
        final o = session.dungeon.layout.openings.values.first;
        session.select(OpeningSelection(0, GridEdge(o.x, o.y, o.vertical)));
        await tester.pumpAndSettle();
        await _check(tester, 'door bar', clips: clips);
        session.select(const StairsSelection(0, StairsDirection.down));
        await tester.pumpAndSettle();
        await _check(tester, 'stairs bar', clips: clips);
        session.selectRoom(1);
        await tester.pumpAndSettle();
        await _check(tester, 'room 1 with Edit room', clips: clips);
      });
    }

    for (final size in _phones) {
      final at = '${_name(size)} @$scale';

      testWidgets('landing, full and empty $at', (tester) async {
        _scale(tester, scale);
        for (final entries in [Saved.all, const <SavedDungeon>[]]) {
          final lib = await loadLibrary(tester, await storeWith(entries));
          await pumpDelve(tester, size: size, library: lib);
          await _check(tester, 'landing (${entries.length} saved)',
              clips: clips);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('phone New dungeon and Grid sheet $at', (tester) async {
        _scale(tester, scale);
        await pumpDelve(tester,
            size: size, session: DungeonSession(started: false));
        await _check(tester, 'New dungeon', clips: clips);
        final grid = find.byKey(const ValueKey('grid-row'));
        await reveal(tester, grid);
        await tester.tap(grid);
        await tester.pumpAndSettle();
        await _check(tester, 'Grid sheet', clips: clips);
      });

      testWidgets('phone map, room, loot and More $at', (tester) async {
        _scale(tester, scale);
        final session = await pumpDelve(tester, size: size);
        await _check(tester, 'map', clips: clips);
        for (final n in [1, session.dungeon.layout.endingRoom!.number]) {
          session.selectRoom(n);
          await tester.pumpAndSettle();
          await _check(tester, 'room $n', clips: clips);
        }
        session.selectRoom(null);
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Open loot sheet'));
        await tester.pumpAndSettle();
        await _check(tester, 'loot sheet', clips: clips);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('More actions'));
        await tester.pumpAndSettle();
        await _check(tester, 'More menu', clips: clips);
      });

      testWidgets('phone share-code rules dialog $at', (tester) async {
        _scale(tester, scale);
        await pumpDelve(tester, size: size);
        showRulesDialog(tester.element(find.byType(Scaffold).first));
        await tester.pumpAndSettle();
        await _check(tester, 'rules dialog', clips: clips);
      });

      testWidgets('phone House rules and discard dialog $at', (tester) async {
        _scale(tester, scale);
        await pumpDelve(tester, size: size);
        openHouseRules(tester.element(find.byType(Navigator).first));
        await tester.pumpAndSettle();
        await _check(tester, 'House rules', clips: clips);
        showDiscardChangesDialog(tester.element(find.byType(HouseRulesScreen)));
        await tester.pumpAndSettle();
        await _check(tester, 'discard dialog', clips: clips);
      });
    }

    for (final size in _desktops) {
      final at = '${_name(size)} @$scale';

      testWidgets('landing, full and empty $at', (tester) async {
        _scale(tester, scale);
        for (final entries in [Saved.all, const <SavedDungeon>[]]) {
          final lib = await loadLibrary(tester, await storeWith(entries));
          await pumpDelve(tester, size: size, library: lib);
          await _check(tester, 'landing (${entries.length} saved)',
              clips: clips);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('desktop editor $at', (tester) async {
        _scale(tester, scale);
        final session = await pumpDelve(tester, size: size);
        expect(find.byType(EditorScreen), findsOneWidget);
        await _check(tester, 'editor, Loot tab', clips: clips);
        session.selectRoom(session.dungeon.layout.endingRoom!.number,
            openRoomsTab: true);
        await tester.pumpAndSettle();
        await _check(tester, 'editor, Rooms tab', clips: clips);
        await tester.tap(find.bySemanticsLabel('Export'));
        await tester.pumpAndSettle();
        await _check(tester, 'Export menu', clips: clips);
      });

      testWidgets('desktop House rules $at', (tester) async {
        _scale(tester, scale);
        await pumpDelve(tester, size: size);
        openHouseRules(tester.element(find.byType(Navigator).first));
        await tester.pumpAndSettle();
        await _check(tester, 'House rules', clips: clips);
        final cap = find.byKey(const ValueKey('cap-menu-0'));
        await reveal(tester, cap);
        await tester.tap(cap);
        await tester.pumpAndSettle();
        await _check(tester, 'cap menu', clips: clips);
      });
    }
  }
}
