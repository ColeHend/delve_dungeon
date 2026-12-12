import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// The desktop editor's left column: the "Generator settings" aside
/// (Main.dc.html lines 49-113).
///
/// Padding 18 18 22 and a 20 px gap between sections: GENERATOR overline,
/// Size (SizePicker and caption, lines 51-59), Challenge rating and Rooms
/// steppers (lines 60-77, Rooms with the "Roll in range" dice of line 70),
/// Danger pills and blurb (lines 78-86), Modifiers (lines 87-94), Grid
/// fields with the crowded callout (lines 95-109), then Generate dungeon
/// and its caption (lines 110-113). The column background (#131924) and
/// its border belong to the editor; this widget only pads.
///
/// Every control applies at once through [DungeonSession.apply]; Generate
/// calls [DungeonSession.generate] (new seed, selection cleared). Reads the
/// session from [DungeonScope].
class GeneratorPanel extends StatelessWidget {
  /// Creates the panel. [random] drives the Rooms dice (tests pass a seeded
  /// one); by default a shared [math.Random].
  const GeneratorPanel({super.key, this.random});

  /// Source for "Roll in range", or null for the default generator.
  final math.Random? random;

  static final math.Random _defaultRandom = math.Random();

  /// Key of the size caption ("Large · 6–10 rooms · 5–7 items", line 58).
  static const sizeCaptionKey = ValueKey('size-caption');

  /// Key of the danger blurb (line 85).
  static const dangerBlurbKey = ValueKey('danger-blurb');

  /// Key of the crowded-grid callout (lines 103-108).
  static const crowdedCalloutKey = ValueKey('crowded-callout');

  /// Key of the Width (squares) field (line 98).
  static const gridWidthKey = ValueKey('grid-width');

  /// Key of the Height (squares) field (line 100).
  static const gridHeightKey = ValueKey('grid-height');

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final p = session.params;
    final rules = session.rules;
    final band = rules.band(p.size);
    final dungeon = session.dungeon;
    final layout = dungeon.layout;
    final apply = session.apply;
    final noCombat = p.noCombatApplies;
    final canNoCombat = p.danger.allowsNoCombat;
    final gold = rules.deadEndGoldMultiplier == 2
        ? 'double gold'
        : 'gold ×${rules.deadEndGoldMultiplier}';
    final suggested = suggestedGridSize(layout.requestedRooms);
    final rng = random ?? _defaultRandom;
    const gap = SizedBox(height: 20);
    const titleGap = SizedBox(height: 8);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Generator settings',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Line 50.
            Semantics(
              header: true,
              child: Text('GENERATOR', style: DelveText.overline()),
            ),
            gap,
            // Size, lines 51-59.
            const _SectionTitle('Size'),
            titleGap,
            SizePicker(
              selected: p.size,
              rules: rules,
              onChanged: (s) => apply(p.withSize(s, rules)),
            ),
            titleGap,
            Text(
              '${p.size.label} · ${band.roomsLabel} rooms · '
              '${band.itemsLabel} items',
              key: sizeCaptionKey,
              semanticsLabel: sizeCaptionSpoken(p.size, band),
              style: DelveText.mono(12, color: DelveColors.onSurfaceVariant),
            ),
            gap,
            // Challenge rating and Rooms, lines 60-77.
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: DelveStepper(
                    key: const ValueKey('stepper-cr'),
                    label: 'Challenge rating',
                    value: p.cr,
                    decrementLabel: 'Lower challenge rating',
                    incrementLabel: 'Raise challenge rating',
                    onDecrement:
                        p.cr > 1 ? () => apply(p.copyWith(cr: p.cr - 1)) : null,
                    onIncrement: p.cr < 30
                        ? () => apply(p.copyWith(cr: p.cr + 1))
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DelveStepper(
                    key: const ValueKey('stepper-rooms'),
                    label: 'Rooms',
                    value: p.rooms,
                    decrementLabel: 'Fewer rooms',
                    incrementLabel: 'More rooms',
                    onDecrement: p.rooms > band.minRooms
                        ? () => apply(p.copyWith(rooms: p.rooms - 1))
                        : null,
                    onIncrement: p.rooms < band.stepperMaxRooms
                        ? () => apply(p.copyWith(rooms: p.rooms + 1))
                        : null,
                    labelAction: DelveDiceButton(
                      key: const ValueKey('roll-rooms'),
                      tooltip: 'Roll in range',
                      semanticLabel: 'Roll a room count in range',
                      // Line 431 (rollRooms): rolls land in the band's
                      // [minRooms, maxRooms], never in the stepper-only
                      // overflow past maxRooms.
                      onPressed: () => apply(p.copyWith(
                          rooms: band.minRooms +
                              rng.nextInt(band.maxRooms - band.minRooms + 1))),
                    ),
                  ),
                ),
              ],
            ),
            gap,
            // Danger, lines 78-86.
            const _SectionTitle('Danger'),
            titleGap,
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final danger in Danger.values)
                  DelvePill(
                    key: ValueKey('danger-${danger.name}'),
                    label: danger.label,
                    selected: p.danger == danger,
                    onTap: () => apply(p.copyWith(danger: danger)),
                  ),
              ],
            ),
            titleGap,
            Text(
              p.danger.blurb,
              key: dangerBlurbKey,
              style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: DelveColors.onSurfaceVariant),
            ),
            gap,
            // Modifiers, lines 87-94 (rules from the script's `mods`).
            const _SectionTitle('Modifiers'),
            titleGap,
            ModifierRow(
              key: const ValueKey('modifier-boss'),
              title: 'Boss in ending room',
              note: noCombat
                  ? 'Off while No combat is on'
                  : 'Ending room holds a boss',
              effect: '+${rules.bossBonus}',
              semanticEffect: '+${rules.bossBonus} loot score',
              value: p.bossApplies,
              card: true,
              onChanged: noCombat ? null : (v) => apply(p.copyWith(boss: v)),
            ),
            const SizedBox(height: 5),
            ModifierRow(
              key: const ValueKey('modifier-no-combat'),
              title: 'No combat',
              note: canNoCombat
                  ? 'Rewards brains over blades'
                  : 'Puzzle or Traps only',
              effect: '+${rules.noCombatBonus}',
              semanticEffect: '+${rules.noCombatBonus} loot score',
              value: noCombat,
              card: true,
              onChanged:
                  canNoCombat ? (v) => apply(p.copyWith(noCombat: v)) : null,
            ),
            const SizedBox(height: 5),
            ModifierRow(
              key: const ValueKey('modifier-dead-end'),
              title: 'Dead end',
              note: 'No top prize, $gold',
              effect: '×${rules.deadEndGoldMultiplier}',
              semanticEffect: 'gold times ${rules.deadEndGoldMultiplier}',
              value: p.deadEnd,
              card: true,
              onChanged: (v) => apply(p.copyWith(deadEnd: v)),
            ),
            gap,
            // Grid, lines 95-109.
            const _SectionTitle('Grid'),
            titleGap,
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: DelveNumberField(
                    key: gridWidthKey,
                    label: 'Width (squares)',
                    semanticLabel: 'Width (squares)',
                    value: p.gridWidth,
                    min: DungeonParams.minGrid,
                    max: DungeonParams.maxGrid,
                    onChanged: (v) => apply(p.copyWith(gridWidth: v)),
                  ),
                ),
                // Line 99: "×" on a 38 px line, 8 px gaps either side.
                const SizedBox(
                  width: 24,
                  height: 38,
                  child: Center(
                    child: ExcludeSemantics(
                      child:
                          Text('×', style: TextStyle(color: DelveColors.muted)),
                    ),
                  ),
                ),
                Expanded(
                  child: DelveNumberField(
                    key: gridHeightKey,
                    label: 'Height (squares)',
                    semanticLabel: 'Height (squares)',
                    value: p.gridHeight,
                    min: DungeonParams.minGrid,
                    max: DungeonParams.maxGrid,
                    onChanged: (v) => apply(p.copyWith(gridHeight: v)),
                  ),
                ),
              ],
            ),
            titleGap,
            const Text(
              '1 square = 5 ft. Range '
              '${DungeonParams.minGrid}–${DungeonParams.maxGrid}.',
              style: TextStyle(fontSize: 12, color: DelveColors.muted),
            ),
            // Any floor short of rooms counts; the totals cover every floor
            // (for one floor they are that floor's placed and asked-for).
            if (dungeon.crowded) ...[
              titleGap,
              DangerCallout(
                key: crowdedCalloutKey,
                message: 'Only ${dungeon.totalRooms} of '
                    '${layout.requestedRooms * dungeon.floors.length} rooms '
                    'fit on this grid.',
                actionLabel: 'Use $suggested×$suggested',
                onAction: () => apply(
                    p.copyWith(gridWidth: suggested, gridHeight: suggested)),
              ),
            ],
            gap,
            // Generate, lines 110-113.
            DelvePrimaryButton(
              label: 'Generate dungeon',
              icon: const DelveIcon(DelveIcons.dice),
              onPressed: session.generate,
            ),
            titleGap,
            const Text(
              'Same seed and settings, same dungeon.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: DelveColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section heading (Main.dc.html `<h3>`): Inter 13/600, the theme's
/// labelMedium, announced as a header.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.labelMedium),
      );
}
