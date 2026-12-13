import 'package:delve_dungeon/src/core/house_rules.dart';
import 'package:delve_dungeon/src/core/models.dart';
import 'package:delve_dungeon/src/ui/controls/controls.dart';
import 'package:delve_dungeon/src/ui/delve_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fonts.dart';

Future<void> pumpKit(
  WidgetTester tester,
  Widget child, {
  DelveDensity density = DelveDensity.phone,
  double width = 360,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: delveTheme(density: density),
    home: Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: child,
        ),
      ),
    ),
  ));
  // MaterialApp animates theme changes; let a density switch finish.
  await tester.pumpAndSettle();
}

const densities = {
  'phone': DelveDensity.phone,
  'desktop': DelveDensity.desktop
};

/// The box of the control whose accessible name is [label].
Size sizeOf(WidgetTester tester, String label) =>
    tester.getSize(find.bySemanticsLabel(label).first);

void main() {
  setUpAll(loadBundledFonts);

  group('DelveDensity.of', () {
    testWidgets('reads the theme extension, phone without one', (tester) async {
      late DelveDensity seen;
      await pumpKit(tester, Builder(builder: (c) {
        seen = DelveDensity.of(c);
        return const SizedBox();
      }), density: DelveDensity.desktop);
      expect(seen.stepperButton, DelveDensity.desktop.stepperButton);
      expect(seen.isDesktop, isTrue);

      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(),
        home: Builder(builder: (c) {
          seen = DelveDensity.of(c);
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle();
      expect(seen.stepperButton, DelveDensity.phone.stepperButton);
      expect(seen.isDesktop, isFalse);
    });
  });

  group('DelveStepper', () {
    Widget stepper(int value, {VoidCallback? dec, VoidCallback? inc}) =>
        DelveStepper(
          label: 'Rooms',
          value: value,
          onDecrement: dec,
          onIncrement: inc,
          decrementLabel: 'Fewer rooms',
          incrementLabel: 'More rooms',
        );

    for (final e in densities.entries) {
      testWidgets('sizes match the ${e.key} artboard', (tester) async {
        await pumpKit(tester, stepper(5, dec: () {}, inc: () {}),
            density: e.value);
        expect(sizeOf(tester, 'Fewer rooms'), e.value.stepperButton);
        expect(sizeOf(tester, 'More rooms'), e.value.stepperButton);
        expect(
            tester
                .getSize(find
                    .ancestor(
                        of: find.text('5'), matching: find.byType(Container))
                    .first)
                .height,
            e.value.stepperValueHeight);
      });
    }

    testWidgets('phone button is 44 x 48, desktop 34 x 40', (tester) async {
      await pumpKit(tester, stepper(5, dec: () {}, inc: () {}));
      expect(sizeOf(tester, 'Fewer rooms'), const Size(44, 48));
      await pumpKit(tester, stepper(5, dec: () {}, inc: () {}),
          density: DelveDensity.desktop);
      expect(sizeOf(tester, 'Fewer rooms'), const Size(34, 40));
    });

    testWidgets('stays within bounds and disables the end buttons',
        (tester) async {
      const min = 4, max = 6;
      var value = 5;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) => stepper(
            value,
            dec: value > min ? () => setState(() => value--) : null,
            inc: value < max ? () => setState(() => value++) : null,
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.bySemanticsLabel('More rooms'));
        await tester.pump();
      }
      expect(value, max);
      expect(find.text('6'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('More rooms')),
        containsSemantics(
            label: 'More rooms', isButton: true, isEnabled: false),
      );
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.bySemanticsLabel('Fewer rooms'));
        await tester.pump();
      }
      expect(value, min);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Fewer rooms')),
        containsSemantics(isButton: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(find.text('4')),
        containsSemantics(label: 'Rooms', value: '4'),
      );
    });

    testWidgets('label action sits in the label row', (tester) async {
      var rolled = 0;
      await pumpKit(
        tester,
        DelveStepper(
          label: 'Rooms',
          value: 5,
          decrementLabel: 'Fewer rooms',
          incrementLabel: 'More rooms',
          labelAction: DelveDiceButton(
            onPressed: () => rolled++,
            tooltip: 'Roll in range',
            semanticLabel: 'Roll a room count in range',
          ),
        ),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'Roll a room count in range'), const Size(28, 24));
      await tester.tap(find.bySemanticsLabel('Roll a room count in range'));
      expect(rolled, 1);
    });
  });

  group('SizePicker', () {
    for (final e in densities.entries) {
      testWidgets('shows the five default ranges (${e.key})', (tester) async {
        DungeonSize? picked;
        await pumpKit(
          tester,
          SizePicker(
            selected: DungeonSize.medium,
            onChanged: (s) => picked = s,
            rules: HouseRules.defaults(),
          ),
          density: e.value,
        );
        for (final t in ['S', 'M', 'L', 'H', 'G']) {
          expect(find.text(t), findsOneWidget);
        }
        for (final r in ['2–4', '4–6', '6–10', '10–15', '15–20+']) {
          expect(find.text(r), findsOneWidget);
        }
        expect(sizeOf(tester, 'Small, 2 to 4 rooms').height,
            e.value.segmentHeight);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Medium, 4 to 6 rooms')),
          containsSemantics(isButton: true, isSelected: true),
        );
        expect(
          tester.getSemantics(
              find.bySemanticsLabel('Gargantuan, 15 to 20 or more rooms')),
          containsSemantics(isButton: true, isSelected: false),
        );
        await tester.tap(find.text('L'));
        expect(picked, DungeonSize.large);
      });
    }
  });

  group('DelveSegmented', () {
    for (final e in densities.entries) {
      testWidgets('toggles and reports selection (${e.key})', (tester) async {
        var view = 'dm';
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, setState) => DelveSegmented<String>(
              segments: const [
                DelveSegment('dm', 'DM view'),
                DelveSegment('players', 'Players'),
              ],
              selected: view,
              onChanged: (v) => setState(() => view = v),
            ),
          ),
          density: e.value,
        );
        expect(tester.getSize(find.bySemanticsLabel('DM view')).height,
            e.value.toggleHeight);
        expect(tester.getSemantics(find.bySemanticsLabel('DM view')),
            containsSemantics(isButton: true, isSelected: true));
        await tester.tap(find.text('Players'));
        await tester.pump();
        expect(view, 'players');
        expect(tester.getSemantics(find.bySemanticsLabel('Players')),
            containsSemantics(isSelected: true));
        expect(tester.getSemantics(find.bySemanticsLabel('DM view')),
            containsSemantics(isSelected: false));
      });
    }

    testWidgets('expand shares the width; navTabs have no track',
        (tester) async {
      await pumpKit(
        tester,
        DelveSegmented<int>(
          segments: const [DelveSegment(0, 'Loot'), DelveSegment(1, 'Rooms')],
          selected: 0,
          onChanged: (_) {},
          expand: true,
          height: 34,
        ),
        density: DelveDensity.desktop,
        width: 300,
      );
      final loot = tester.getSize(find.bySemanticsLabel('Loot'));
      final rooms = tester.getSize(find.bySemanticsLabel('Rooms'));
      expect(loot.height, 34);
      expect(loot.width, rooms.width);
      // 300 - 2 border - 6 padding - 2 gap, halved.
      expect(loot.width, 145);

      await pumpKit(
        tester,
        DelveSegmented<int>(
          segments: const [
            DelveSegment(0, 'Dungeons'),
            DelveSegment(1, 'House rules'),
          ],
          selected: 1,
          onChanged: (_) {},
          variant: DelveSegmentedVariant.navTabs,
        ),
        density: DelveDensity.desktop,
      );
      expect(tester.getSize(find.bySemanticsLabel('Dungeons')).height, 36);
    });
  });

  group('DelvePill', () {
    for (final e in densities.entries) {
      testWidgets('selected semantics and height (${e.key})', (tester) async {
        var taps = 0;
        await pumpKit(
          tester,
          Row(children: [
            DelvePill(label: 'Mixed', selected: true, onTap: () => taps++),
            DelvePill(label: 'Elite', selected: false, onTap: () => taps++),
          ]),
          density: e.value,
        );
        expect(sizeOf(tester, 'Mixed').height, e.value.pillHeight);
        expect(tester.getSemantics(find.bySemanticsLabel('Mixed')),
            containsSemantics(isButton: true, isSelected: true));
        expect(tester.getSemantics(find.bySemanticsLabel('Elite')),
            containsSemantics(isSelected: false));
        await tester.tap(find.text('Elite'));
        expect(taps, 1);
      });
    }

    testWidgets('disabled pill does not fire; height override', (tester) async {
      await pumpKit(
        tester,
        const Row(children: [
          DelvePill(label: 'Puzzle', selected: false),
          DelvePill(label: 'Trap', selected: false, height: 36, onTap: _noop),
        ]),
      );
      await tester.tap(find.text('Puzzle'), warnIfMissed: false);
      expect(tester.getSemantics(find.bySemanticsLabel('Puzzle')),
          containsSemantics(isEnabled: false));
      expect(sizeOf(tester, 'Trap').height, 36);
    });
  });

  group('DelveSwitch and ModifierRow', () {
    testWidgets('tapping anywhere on the row toggles the switch',
        (tester) async {
      var boss = false;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ModifierGroup(children: [
            ModifierRow(
              title: 'Boss in ending room',
              note: '+3 loot score',
              value: boss,
              onChanged: (v) => setState(() => boss = v),
            ),
            const ModifierRow(
              title: 'No combat',
              note: '+1 · Puzzle or Traps only',
              value: false,
            ),
          ]),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Boss in ending room')),
        containsSemantics(isToggled: false, hasToggledState: true),
      );
      await tester.tap(find.text('+3 loot score'));
      await tester.pumpAndSettle();
      expect(boss, isTrue);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Boss in ending room')),
        containsSemantics(isToggled: true, isEnabled: true),
      );
      expect(sizeOf(tester, 'Boss in ending room').height,
          greaterThanOrEqualTo(56));

      // The disabled row neither fires nor claims to be enabled.
      await tester.tap(find.text('No combat'), warnIfMissed: false);
      expect(
        tester.getSemantics(find.bySemanticsLabel('No combat')),
        containsSemantics(isEnabled: false, isToggled: false),
      );
      final fades = tester.widgetList<Opacity>(find.ancestor(
          of: find.text('No combat'), matching: find.byType(Opacity)));
      expect(fades.map((o) => o.opacity), contains(DelveOpacity.disabled));
    });

    for (final e in densities.entries) {
      testWidgets('switch size and knob follow ${e.key} density',
          (tester) async {
        var on = false;
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, setState) => DelveSwitch(
              value: on,
              semanticLabel: 'Dead end',
              onChanged: (v) => setState(() => on = v),
            ),
          ),
          density: e.value,
        );
        expect(sizeOf(tester, 'Dead end'), e.value.switchSize);
        await tester.tap(find.bySemanticsLabel('Dead end'));
        await tester.pumpAndSettle();
        expect(on, isTrue);
        expect(tester.getSemantics(find.bySemanticsLabel('Dead end')),
            containsSemantics(isToggled: true));
        final knob = tester.getRect(find.descendant(
            of: find.byType(DelveSwitchTrack),
            matching: find.byType(AnimatedPositioned)));
        final track = tester.getRect(find.byType(DelveSwitchTrack));
        final inset = (e.value.switchSize.height - e.value.switchKnob) / 2;
        expect(knob.right, track.right - inset);
        expect(knob.height, e.value.switchKnob);
      });
    }

    testWidgets('desktop card shows the effect badge', (tester) async {
      var dead = false;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ModifierRow(
            title: 'Dead end',
            note: 'No top prize, double gold',
            effect: '×2',
            value: dead,
            card: true,
            onChanged: (v) => setState(() => dead = v),
          ),
        ),
        density: DelveDensity.desktop,
      );
      expect(find.text('×2'), findsOneWidget);
      await tester.tap(find.text('×2'));
      await tester.pumpAndSettle();
      expect(dead, isTrue);
      expect(tester.widget<Text>(find.text('×2')).style!.color,
          DelveColors.primary);
    });
  });

  group('ToolPalette', () {
    for (final dock in [false, true]) {
      testWidgets('every tool can be chosen by default (dock: $dock)',
          (tester) async {
        final picked = <DelveTool>[];
        await pumpKit(
          tester,
          ToolPalette(
            selected: DelveTool.select,
            onSelected: picked.add,
            dock: dock,
          ),
          width: 400,
        );
        for (final tool in DelveTool.values) {
          await tester.tap(find.bySemanticsLabel(tool.label),
              warnIfMissed: false);
        }
        expect(picked, DelveTool.values);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Select')),
          containsSemantics(isButton: true, isSelected: true, isEnabled: true),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Draw room')),
          containsSemantics(isSelected: false, isEnabled: true),
        );
        expect(sizeOf(tester, 'Erase'),
            dock ? const Size(44, 44) : const Size(36, 34));
        expect(ToolPalette.tooltipFor(DelveTool.erase), 'Erase');
        expect(
            find.byWidgetPredicate((w) =>
                w is Tooltip && (w.message ?? '').contains('coming later')),
            findsNothing);
      });
    }

    testWidgets('perRow wraps the dock into rows (4 + 3)', (tester) async {
      await pumpKit(
        tester,
        ToolPalette(
          selected: DelveTool.select,
          onSelected: (_) {},
          dock: true,
          perRow: 4,
        ),
        width: 400,
      );
      final select = tester.getRect(find.bySemanticsLabel('Select'));
      final door = tester.getRect(find.bySemanticsLabel('Place door'));
      final trap = tester.getRect(find.bySemanticsLabel('Place trap'));
      final erase = tester.getRect(find.bySemanticsLabel('Erase'));
      expect(door.top, select.top);
      expect(trap.left, select.left);
      expect(trap.top, select.bottom + 2);
      expect(erase.top, trap.top);
      // Phone-Edit-Landscape.dc.html: 4 x 44 + 3 x 2 + 2 x 4 + 2 = 192.
      expect(tester.getSize(find.bySemanticsLabel('Map tools')).width, 192);
    });

    testWidgets('trailing follows a divider', (tester) async {
      await pumpKit(
        tester,
        ToolPalette(
          selected: DelveTool.select,
          onSelected: (_) {},
          trailing: DelveIconButton(
            icon: const DelveIcon(DelveIcons.undo),
            tooltip: 'Undo',
            onPressed: () {},
          ),
        ),
        density: DelveDensity.desktop,
        width: 400,
      );
      expect(sizeOf(tester, 'Undo'), const Size(36, 34));
    });
  });

  group('buttons', () {
    for (final e in densities.entries) {
      testWidgets('primary button height (${e.key})', (tester) async {
        var taps = 0;
        await pumpKit(
          tester,
          DelvePrimaryButton(
            label: 'Generate dungeon',
            icon: const DelveIcon(DelveIcons.dice),
            onPressed: () => taps++,
          ),
          density: e.value,
        );
        final size = sizeOf(tester, 'Generate dungeon');
        expect(size.height, e.value.ctaHeight);
        expect(size.width, 360, reason: 'fills a bounded parent');
        await tester.tap(find.text('Generate dungeon'));
        expect(taps, 1);
      });
    }

    testWidgets('compact, outlined, raised and disabled', (tester) async {
      await pumpKit(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              DelvePrimaryButton(
                  label: 'Save rules', compact: true, onPressed: _noop),
            ]),
            Row(children: [
              DelveOutlinedButton(label: 'Reroll', onPressed: _noop),
              DelveOutlinedButton(
                  label: 'Reroll items', small: true, onPressed: _noop),
              DelveRaisedButton(label: 'Export', onPressed: _noop),
            ]),
            DelvePrimaryButton(label: 'Disabled'),
          ],
        ),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'Save rules').height, 40);
      expect(sizeOf(tester, 'Reroll').height, 40);
      expect(sizeOf(tester, 'Reroll items').height, 30);
      expect(sizeOf(tester, 'Export').height, 36);
      expect(tester.getSemantics(find.bySemanticsLabel('Disabled')),
          containsSemantics(isButton: true, isEnabled: false));
    });

    testWidgets('disabled buttons do not fire', (tester) async {
      var taps = 0;
      await pumpKit(
        tester,
        Column(mainAxisSize: MainAxisSize.min, children: [
          const DelvePrimaryButton(label: 'Generate'),
          DelveIconButton(
            icon: const DelveIcon(DelveIcons.close),
            tooltip: 'Close',
            onPressed: taps < 0 ? () => taps++ : null,
          ),
        ]),
      );
      await tester.tap(find.text('Generate'), warnIfMissed: false);
      await tester.tap(find.bySemanticsLabel('Close'), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('icon button sizes', (tester) async {
      Widget b(String t, DelveIconButtonSize s) => DelveIconButton(
          icon: const DelveIcon(DelveIcons.more),
          tooltip: t,
          size: s,
          onPressed: () {});
      await pumpKit(
        tester,
        Row(children: [
          b('Auto', DelveIconButtonSize.auto),
          b('Phone', DelveIconButtonSize.phone),
          b('Toolbar', DelveIconButtonSize.toolbar),
          b('Zoom', DelveIconButtonSize.zoom),
          b('Dock', DelveIconButtonSize.dock),
        ]),
      );
      expect(sizeOf(tester, 'Auto'), const Size(44, 44));
      expect(sizeOf(tester, 'Phone'), const Size(44, 44));
      expect(sizeOf(tester, 'Toolbar'), const Size(36, 34));
      expect(sizeOf(tester, 'Zoom'), const Size(32, 32));
      expect(sizeOf(tester, 'Dock'), const Size(44, 44));
    });

    testWidgets('icon button auto is the toolbar size on desktop',
        (tester) async {
      await pumpKit(
        tester,
        DelveIconButton(
            icon: const DelveIcon(DelveIcons.more),
            tooltip: 'More actions',
            onPressed: () {}),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'More actions'), const Size(36, 34));
    });
  });

  group('keyboard', () {
    testWidgets('Tab shows the brass focus ring and Enter activates',
        (tester) async {
      tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.automatic);
      var taps = 0;
      await pumpKit(
        tester,
        DelvePrimaryButton(label: 'Generate', onPressed: () => taps++),
      );
      bool ringShown() => tester
          .widgetList<DelveFocusRing>(find.byType(DelveFocusRing))
          .any((r) => r.focused);
      expect(ringShown(), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ringShown(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 2);
    });

    testWidgets('disabled controls are skipped by Tab', (tester) async {
      tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => tester.binding.focusManager.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await pumpKit(tester, const DelvePrimaryButton(label: 'Generate'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
          tester
              .widgetList<DelveFocusRing>(find.byType(DelveFocusRing))
              .any((r) => r.focused),
          isFalse);
    });
  });

  group('ZoomControl', () {
    testWidgets('labels, sizes and callbacks', (tester) async {
      final calls = <String>[];
      await pumpKit(
        tester,
        ZoomControl(
          label: '100%',
          onZoomOut: () => calls.add('out'),
          onReset: () => calls.add('reset'),
        ),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'Zoom out'), const Size(32, 32));
      expect(sizeOf(tester, 'Reset zoom').width, greaterThanOrEqualTo(54));
      expect(tester.getSemantics(find.bySemanticsLabel('Reset zoom')),
          containsSemantics(value: '100%', isButton: true));
      await tester.tap(find.bySemanticsLabel('Zoom out'));
      await tester.tap(find.text('100%'));
      await tester.tap(find.bySemanticsLabel('Zoom in'), warnIfMissed: false);
      expect(calls, ['out', 'reset']);
    });
  });

  group('SeedChip', () {
    testWidgets('copies formatSeed to the clipboard', (tester) async {
      final copied = <String?>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String?);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await pumpKit(tester, const SeedChip(seed: 2013003182),
          density: DelveDensity.desktop);
      expect(find.text('77FB·FDAE'), findsOneWidget);
      expect(sizeOf(tester, 'Copy seed 77FB FDAE').height, 36);
      await tester.tap(find.bySemanticsLabel('Copy seed 77FB FDAE'));
      await tester.pump();
      expect(copied, ['77FB·FDAE']);
      expect(find.text('Seed copied'), findsOneWidget);
    });
  });

  group('DelveNumberField', () {
    testWidgets('ignores out-of-range and non-digit input', (tester) async {
      final values = <int>[];
      await pumpKit(
        tester,
        DelveNumberField(
          value: 25,
          min: 10,
          max: 60,
          onChanged: values.add,
          semanticLabel: 'Width (squares)',
          label: 'Width (squares)',
        ),
        density: DelveDensity.desktop,
      );
      final field = find.byType(TextField);
      expect(tester.getSize(find.byType(DelveFocusRing)).height, 38);
      expect(find.bySemanticsLabel(RegExp('Width')), findsWidgets);

      await tester.enterText(field, '5');
      await tester.enterText(field, '61');
      await tester.enterText(field, '99');
      expect(values, isEmpty);

      await tester.enterText(field, '30');
      expect(values, [30]);

      await tester.enterText(field, '4a');
      expect(tester.widget<TextField>(field).controller!.text, '4');
      expect(values, [30]);
    });

    testWidgets('reverts an out-of-range entry when focus leaves',
        (tester) async {
      await pumpKit(
        tester,
        Column(mainAxisSize: MainAxisSize.min, children: [
          DelveNumberField(
            value: 25,
            min: 10,
            max: 60,
            onChanged: (_) {},
            semanticLabel: 'Width',
          ),
          DelveNumberField(
            value: 30,
            min: 10,
            max: 60,
            compact: true,
            width: 44,
            onChanged: (_) {},
            semanticLabel: 'Height',
          ),
        ]),
      );
      final first = find.byType(TextField).first;
      await tester.enterText(first, '3');
      await tester.tap(find.byType(TextField).last);
      await tester.pump();
      expect(tester.widget<TextField>(first).controller!.text, '25');
      expect(
          tester.getSize(find.byType(DelveFocusRing).last), const Size(44, 30));
    });
  });

  group('DangerCallout and NavRow', () {
    testWidgets('callout action fires', (tester) async {
      var bumped = 0;
      await pumpKit(
        tester,
        DangerCallout(
          message: 'Only 6 of 8 rooms fit on this grid.',
          actionLabel: 'Use 30×30',
          onAction: () => bumped++,
        ),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'Use 30×30').height, 30);
      await tester.tap(find.text('Use 30×30'));
      expect(bumped, 1);
    });

    testWidgets('nav row is a 56 px button', (tester) async {
      var opened = 0;
      await pumpKit(
        tester,
        NavRow(
          title: 'Grid',
          subtitle: '25 × 25 squares · 125 × 125 ft',
          onTap: () => opened++,
        ),
      );
      final node = find.bySemanticsLabel(RegExp('Grid'));
      expect(tester.getSize(node).height, greaterThanOrEqualTo(56));
      expect(tester.getSemantics(node), containsSemantics(isButton: true));
      await tester.tap(find.text('Grid'));
      expect(opened, 1);
    });
  });

  group('sheet', () {
    testWidgets('surface draws the handle and header closes', (tester) async {
      var closed = 0;
      await pumpKit(
        tester,
        DelveSheetSurface(
          child: DelveSheetHeader(
            title: 'Loot',
            onClose: () => closed++,
          ),
        ),
        width: 390,
      );
      expect(find.text('Loot'), findsOneWidget);
      expect(sizeOf(tester, 'Close'), const Size(44, 44));
      await tester.tap(find.bySemanticsLabel('Close'));
      expect(closed, 1);
      // 1 px edge + 8 top padding + 5 handle + 12 gap + 44 header + 20.
      expect(tester.getSize(find.byType(DelveSheetSurface)).height, 90);
    });

    testWidgets('fills a fixed height', (tester) async {
      await pumpKit(
        tester,
        const SizedBox(
          height: 376,
          child: DelveSheetSurface(
            child: ColoredBox(color: Color(0xFF000000), child: SizedBox()),
          ),
        ),
        width: 390,
      );
      expect(tester.getSize(find.byType(DelveSheetSurface)).height, 376);
    });
  });

  group('shrink to their label under loose width', () {
    for (final entry in densities.entries) {
      testWidgets('pills in a Wrap, ${entry.key}', (tester) async {
        await pumpKit(
          tester,
          const Wrap(spacing: 6, children: [
            DelvePill(label: 'Puzzle', selected: true, onTap: _noop),
            DelvePill(label: 'Traps', selected: false, onTap: _noop),
          ]),
          density: entry.value,
        );
        for (final label in ['Puzzle', 'Traps']) {
          expect(tester.getSize(find.widgetWithText(DelvePill, label)).width,
              lessThan(120));
        }
      });

      testWidgets(
          'buttons and callout action in a start-aligned Column, '
          '${entry.key}', (tester) async {
        await pumpKit(
          tester,
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DelveOutlinedButton(label: 'Reroll', onPressed: _noop),
              DelveRaisedButton(label: 'Export', onPressed: _noop),
              DelvePrimaryButton(
                  label: 'Save', compact: true, onPressed: _noop),
              DangerCallout(
                  message: 'Only 7 of 9 rooms fit.',
                  actionLabel: 'Use 30×30',
                  onAction: _noop),
            ],
          ),
          density: entry.value,
        );
        for (final label in ['Reroll', 'Export', 'Save', 'Use 30×30']) {
          final box = find.ancestor(
              of: find.text(label), matching: find.byType(DelveTapTarget));
          expect(tester.getSize(box.first).width, lessThan(160), reason: label);
        }
      });
    }
  });

  group('desktop hover', () {
    // Hover highlights show on desktop platforms only (a touch platform
    // never reports hover), so these run as Linux.
    Finder wash() => find.byWidgetPredicate((w) =>
        w is DecoratedBox &&
        w.position == DecorationPosition.foreground &&
        (w.decoration as BoxDecoration).color == DelveColors.hoverOverlay);

    testWidgets('kit controls show the brass wash under a mouse',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await pumpKit(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DelveOutlinedButton(label: 'Reroll items', onPressed: _noop),
            DelvePrimaryButton(label: 'Generate', onPressed: _noop),
          ],
        ),
        density: DelveDensity.desktop,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      expect(wash(), findsNothing);

      await mouse.moveTo(tester.getCenter(find.text('Reroll items')));
      await tester.pumpAndSettle();
      expect(wash(), findsOneWidget);

      // The brass button lightens itself instead of taking the wash.
      await mouse.moveTo(tester.getCenter(find.text('Generate')));
      await tester.pumpAndSettle();
      expect(wash(), findsNothing);
    });
  });

  group('landing additions', () {
    testWidgets('danger, large outlined and compact icon buttons',
        (tester) async {
      var deleted = 0;
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              DelveDangerButton(label: 'Delete', onPressed: () => deleted++),
              const DelvePrimaryButton(
                label: 'New dungeon',
                compact: true,
                icon: DelveIcon(DelveIcons.plus, key: ValueKey('plus')),
                onPressed: _noop,
              ),
            ]),
            const DelveOutlinedButton(
                label: 'Open share code', large: true, onPressed: _noop),
            const DelveDangerButton(label: 'Disabled delete'),
          ],
        ),
        density: DelveDensity.desktop,
      );
      expect(sizeOf(tester, 'Delete').height, 40);
      final fill = tester.widget<Container>(find
          .ancestor(of: find.text('Delete'), matching: find.byType(Container))
          .first);
      expect((fill.decoration! as BoxDecoration).color, DelveColors.danger);
      await tester.tap(find.text('Delete'));
      expect(deleted, 1);
      expect(tester.getSemantics(find.bySemanticsLabel('Disabled delete')),
          containsSemantics(isButton: true, isEnabled: false));

      // Compact brass buttons take a 16 px icon.
      expect(tester.getSize(find.byKey(const ValueKey('plus'))),
          const Size.square(16));
      expect(sizeOf(tester, 'New dungeon').height, 40);

      // The large outlined button: 48 tall, stretched by its parent.
      expect(sizeOf(tester, 'Open share code'), const Size(360, 48));
    });

    testWidgets('icon button reports and shows an open menu', (tester) async {
      Widget kebab(bool? expanded) => DelveIconButton(
            icon: const DelveIcon(DelveIcons.more),
            tooltip: 'Actions',
            expanded: expanded,
            onPressed: _noop,
          );
      Color? fillOf() => (tester
              .widget<AnimatedContainer>(find.byType(AnimatedContainer))
              .decoration! as BoxDecoration)
          .color;
      await pumpKit(tester, kebab(false));
      expect(tester.getSemantics(find.bySemanticsLabel('Actions')),
          containsSemantics(hasExpandedState: true, isExpanded: false));
      expect(fillOf(), const Color(0x00000000));
      await pumpKit(tester, kebab(true));
      expect(tester.getSemantics(find.bySemanticsLabel('Actions')),
          containsSemantics(hasExpandedState: true, isExpanded: true));
      expect(fillOf(), DelveColors.controlRaised);
      await pumpKit(tester, kebab(null));
      expect(tester.getSemantics(find.bySemanticsLabel('Actions')),
          containsSemantics(hasExpandedState: false));
    });

    testWidgets('DelveDialog: card, title, body, actions and scrim',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpKit(
        tester,
        Builder(
          builder: (context) => DelveOutlinedButton(
            label: 'Open',
            onPressed: () => showDelveDialog<bool>(
              context: context,
              builder: (context) => DelveDialog(
                title: 'Delete it?',
                body: 'This cannot be undone.',
                actions: [
                  DelveOutlinedButton(
                    label: 'Cancel',
                    autofocus: true,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                  DelveDangerButton(
                    label: 'Delete',
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),
          ),
        ),
        width: 390,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final barrier =
          tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
      expect(barrier.color, DelveColors.scrim);
      // 390 - 2 x 24 around the card.
      final card = find
          .ancestor(
              of: find.text('Delete it?'), matching: find.byType(Container))
          .first;
      expect(tester.getSize(card).width, 342);
      final deco = tester.widget<Container>(card).decoration! as BoxDecoration;
      expect(deco.color, DelveColors.surface);
      expect(deco.borderRadius, BorderRadius.circular(DelveRadii.cardLarge));
      expect(
          tester.getTopLeft(find.text('This cannot be undone.')).dy -
              tester.getBottomLeft(find.text('Delete it?')).dy,
          DelveDialog.bodyGap);
      expect(tester.getSemantics(find.bySemanticsLabel('Delete it?').first),
          containsSemantics(namesRoute: true, scopesRoute: true));
      // Actions sit at the right, Cancel first.
      expect(tester.getTopLeft(find.text('Cancel')).dx,
          lessThan(tester.getTopLeft(find.text('Delete')).dx));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(DelveDialog), findsNothing);
    });

    testWidgets('DelveDialog content goes 16 px under the title',
        (tester) async {
      await pumpKit(
        tester,
        const DelveDialog(
          title: 'Rename dungeon',
          content: SizedBox(key: ValueKey('field'), height: 44),
          actions: [DelveOutlinedButton(label: 'Cancel', onPressed: _noop)],
        ),
      );
      expect(
          tester.getTopLeft(find.byKey(const ValueKey('field'))).dy -
              tester.getBottomLeft(find.text('Rename dungeon')).dy,
          DelveDialog.contentGap);
      expect(
          tester.getTopLeft(find.text('Cancel')).dy -
              tester.getBottomLeft(find.byKey(const ValueKey('field'))).dy,
          // The 40 px button is centred in its own box, at least 22 below.
          greaterThanOrEqualTo(DelveDialog.actionsGap));
    });
  });

  group('dialog and focus ring fixes', () {
    Future<void> openDialog(WidgetTester tester, {Widget? content}) async {
      await pumpKit(
        tester,
        Builder(
          builder: (context) => DelveOutlinedButton(
            label: 'Open',
            onPressed: () => showDelveDialog<bool>(
              context: context,
              builder: (context) => DelveDialog(
                title: 'Rename dungeon',
                content: content,
                actions: [
                  DelveOutlinedButton(
                    label: 'Cancel',
                    onPressed: () => Navigator.pop(context, false),
                  ),
                  DelvePrimaryButton(
                    label: 'Save',
                    compact: true,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),
          ),
        ),
        width: 390,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('DelveDialog actions end at the card\'s right padding',
        (tester) async {
      await openDialog(tester);
      final card = find
          .ancestor(
              of: find.text('Rename dungeon'), matching: find.byType(Container))
          .first;
      final save = find
          .ancestor(
              of: find.text('Save'), matching: find.byType(DelveTapTarget))
          .first;
      // 24 px padding inside the 1 px border.
      expect(tester.getRect(save).right,
          moreOrLessEquals(tester.getRect(card).right - 24 - 1, epsilon: 0.5));
      expect(tester.getRect(find.text('Cancel')).right,
          lessThan(tester.getRect(save).left));
    });

    testWidgets('DelveDialog stays above the keyboard', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openDialog(tester,
          content: const SizedBox(key: ValueKey('field'), height: 44));
      final save = find.text('Save');
      expect(tester.getRect(save).bottom, greaterThan(360),
          reason: 'centred, Save sits low enough for a keyboard to hide it');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(640 - 280));
      expect(tester.getRect(find.byKey(const ValueKey('field'))).bottom,
          lessThanOrEqualTo(640 - 280));
      // A shorter window than the card: it scrolls instead of overflowing.
      tester.view.viewInsets = const FakeViewPadding(bottom: 500);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(640 - 500));
    });

    testWidgets('DelveFocusRing inset paints inside the box, per corner',
        (tester) async {
      await pumpKit(
        tester,
        const DelveFocusRing(
          focused: true,
          inset: true,
          borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
          child: SizedBox(key: ValueKey('box'), width: 200, height: 80),
        ),
      );
      final paint = find
          .ancestor(
              of: find.byKey(const ValueKey('box')),
              matching: find.byType(CustomPaint))
          .first;
      expect(
          paint,
          paints
            ..rrect(
                rrect: RRect.fromRectAndCorners(
                    const Rect.fromLTWH(3, 3, 194, 74),
                    topLeft: const Radius.circular(10),
                    topRight: const Radius.circular(10))));
    });

    testWidgets('DelveFocusRing default still paints 3 px outside',
        (tester) async {
      await pumpKit(
        tester,
        const DelveFocusRing(
          focused: true,
          radius: 10,
          child: SizedBox(key: ValueKey('box'), width: 200, height: 80),
        ),
      );
      final paint = find
          .ancestor(
              of: find.byKey(const ValueKey('box')),
              matching: find.byType(CustomPaint))
          .first;
      expect(
          paint,
          paints
            ..rrect(
                rrect: RRect.fromRectAndRadius(
                    const Rect.fromLTWH(-3, -3, 206, 86),
                    const Radius.circular(13))));
    });
  });
}

void _noop() {}
