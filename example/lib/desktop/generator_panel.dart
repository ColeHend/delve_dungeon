import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// The desktop editor's left column: the "Generator settings" aside
/// (Main.dc.html lines 49-113).
///
/// Padding 14 18 14 and a 12 px gap between sections (Main-Draw.dc.html,
/// Main-Floors.dc.html): GENERATOR overline, Size (SizePicker and
/// caption, lines 51-59), Challenge rating and Floors steppers, the Rooms
/// stepper (lines 60-77, with the "Roll in range" dice of line 70), Danger pills and blurb (lines 78-86), Modifiers (lines 87-94), Grid
/// fields with the crowded callout (lines 95-109), then Generate dungeon
/// and its caption (lines 110-113). The column background (#131924) and
/// its border belong to the editor; this widget only pads.
///
/// Main-Floors.dc.html and Floors-Details.dc.html add Floors beside
/// Challenge rating (1 to [DungeonParams.maxFloors]) and put Rooms on its
/// own row, read "Rooms per floor" with the total when there are several
/// floors. On a custom map (hand-edited or blank) the grid can't shrink
/// past the drawing ([DungeonSession.minGrid]), Danger "Applies when you
/// generate" and Generate warns that it replaces the edits. The map check's
/// warnings ([DungeonSession.issues]) follow the grid, in the crowded
/// callout's style, with a way to the room or floor they are about.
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

  /// Key of the map check's list of warnings (Main-Edit-Details.dc.html).
  static const mapCheckKey = ValueKey('map-check');

  /// The Generate caption on a generated map.
  static const generateCaption = 'Same seed and settings, same dungeon.';

  /// The Generate caption on a custom map (Main-Floors.dc.html).
  static const customGenerateCaption =
      'Replaces your map edits. Undo brings them back.';

  /// After the danger blurb on a custom map (Floors-Details.dc.html).
  static const dangerCustomNote = 'Applies when you generate';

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
    final floors = p.floors;
    final many = floors > 1;
    final custom = session.custom;
    final minGrid = session.minGrid;
    final issues = [
      for (final i in session.issues)
        if (i.kind != MapIssueKind.crowded) i,
    ];
    const gap = SizedBox(height: 12);
    const blurbStyle = TextStyle(
        fontSize: 12.5, height: 1.45, color: DelveColors.onSurfaceVariant);
    const titleGap = SizedBox(height: 8);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Generator settings',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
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
            // Main-Floors.dc.html: above one floor the caption gives the
            // rooms per floor and leaves the items out.
            Text(
              many
                  ? '${p.size.label} · ${band.roomsLabel} rooms per floor'
                  : '${p.size.label} · ${band.roomsLabel} rooms · '
                      '${band.itemsLabel} items',
              key: sizeCaptionKey,
              semanticsLabel: many
                  ? '${p.size.label}, ${band.minRooms} to ${band.maxRooms}'
                      '${band.stepperMaxRooms > band.maxRooms ? ' or more' : ''}'
                      ' rooms per floor'
                  : sizeCaptionSpoken(p.size, band),
              style: DelveText.mono(12, color: DelveColors.onSurfaceVariant),
            ),
            gap,
            // Challenge rating and Floors, then Rooms on its own row
            // (Main-Floors.dc.html; lines 60-77 of Main.dc.html).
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
                    key: const ValueKey('stepper-floors'),
                    label: 'Floors',
                    value: floors,
                    decrementLabel: 'Fewer floors',
                    incrementLabel: 'More floors',
                    onDecrement: floors > 1
                        ? () => apply(p.copyWith(floors: floors - 1))
                        : null,
                    onIncrement: floors < DungeonParams.maxFloors
                        ? () => apply(p.copyWith(floors: floors + 1))
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DelveStepper(
              key: const ValueKey('stepper-rooms'),
              label: many ? 'Rooms per floor' : 'Rooms',
              value: p.rooms,
              decrementLabel: many ? 'Fewer rooms per floor' : 'Fewer rooms',
              incrementLabel: many ? 'More rooms per floor' : 'More rooms',
              onDecrement: p.rooms > band.minRooms
                  ? () => apply(p.copyWith(rooms: p.rooms - 1))
                  : null,
              onIncrement: p.rooms < band.stepperMaxRooms
                  ? () => apply(p.copyWith(rooms: p.rooms + 1))
                  : null,
              labelAction: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (many) ...[
                    Text(
                      '${p.rooms * floors} in all',
                      key: const ValueKey('rooms-total'),
                      semanticsLabel: '${p.rooms * floors} rooms in all',
                      style: DelveText.mono(12, color: DelveColors.muted),
                    ),
                    const SizedBox(width: 8),
                  ],
                  DelveDiceButton(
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
                ],
              ),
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
            if (custom)
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: p.danger.blurb),
                  const TextSpan(
                      text: ' $dangerCustomNote',
                      style: TextStyle(color: DelveColors.muted)),
                ]),
                key: dangerBlurbKey,
                style: blurbStyle,
              )
            else
              Text(p.danger.blurb, key: dangerBlurbKey, style: blurbStyle),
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
                    min: minGrid.width,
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
                    min: minGrid.height,
                    max: DungeonParams.maxGrid,
                    onChanged: (v) => apply(p.copyWith(gridHeight: v)),
                  ),
                ),
              ],
            ),
            titleGap,
            Text(
              custom &&
                      (minGrid.width > DungeonParams.minGrid ||
                          minGrid.height > DungeonParams.minGrid)
                  ? '1 square = 5 ft. At least ${minGrid.width}×'
                      '${minGrid.height} keeps your drawing.'
                  : '1 square = 5 ft. Range '
                      '${DungeonParams.minGrid}–${DungeonParams.maxGrid}.',
              key: const ValueKey('grid-caption'),
              style: const TextStyle(fontSize: 12, color: DelveColors.muted),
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
            // The map check (Main-Edit-Details.dc.html): one callout per
            // warning, never blocking anything.
            if (issues.isNotEmpty) ...[
              titleGap,
              Semantics(
                key: mapCheckKey,
                container: true,
                explicitChildNodes: true,
                label: 'Map check',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < issues.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _issueCallout(session, issues[i]),
                    ],
                  ],
                ),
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
            Text(
              custom ? customGenerateCaption : generateCaption,
              key: const ValueKey('generate-caption'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: DelveColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// A map check warning in the crowded callout's style, with "Show room 9"
/// (selects it, showing its floor) or "Go to floor 3" where it helps.
Widget _issueCallout(DungeonSession session, MapIssue issue) {
  final key = ValueKey('issue-${issue.kind.name}-${issue.floor}'
      '${issue.roomNumber == null ? '' : '-${issue.roomNumber}'}');
  final room = issue.roomNumber;
  return switch (issue.kind) {
    MapIssueKind.unreachable when room != null => DangerCallout(
        key: key,
        message: issue.message,
        actionLabel: 'Show room $room',
        onAction: () => session.selectRoom(room, openRoomsTab: true),
      ),
    MapIssueKind.noEntrance => DangerCallout(
        key: key, message: "${issue.message}. Set a room's kind to Entrance."),
    MapIssueKind.noEnding => DangerCallout(
        key: key, message: "${issue.message}. Set a room's kind to Ending."),
    MapIssueKind.noStairsUp || MapIssueKind.noStairsDown => DangerCallout(
        key: key,
        message: issue.message,
        actionLabel: 'Go to floor ${issue.floor + 1}',
        onAction: () => session.setFloor(issue.floor),
      ),
    _ => DangerCallout(key: key, message: issue.message),
  };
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
