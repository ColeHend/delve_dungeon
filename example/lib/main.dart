import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/session.dart';
import 'app/shell.dart';

void main() {
  // The fonts ship with the package (assets/google_fonts), so never go to the
  // network for them. A weight that is not bundled then logs an error naming
  // the missing file instead of quietly downloading it, and release Android
  // builds need no INTERNET permission.
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const DelveDemo());
}

/// The demo app: one [DungeonSession] shared through [DungeonScope], themed
/// with phone or desktop density by window size. On phone-sized windows
/// ([usesPhoneLayout]: narrower than [kDesktopBreakpoint] or a phone in
/// landscape) it shows the phone flow (Phone-*.dc.html), otherwise the
/// [GeneratorScreen] (until the desktop editor, Main.dc.html, replaces it).
class DelveDemo extends StatefulWidget {
  /// Creates the app. Pass [session] to drive it from outside (tests);
  /// otherwise the app makes and owns one.
  const DelveDemo({super.key, this.session});

  /// An externally owned session, or null to create one.
  final DungeonSession? session;

  @override
  State<DelveDemo> createState() => _DelveDemoState();
}

class _DelveDemoState extends State<DelveDemo> {
  late final DungeonSession _session = widget.session ?? DungeonSession();

  @override
  void dispose() {
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DungeonScope(
        session: _session,
        child: MaterialApp(
          title: 'Delve',
          debugShowCheckedModeBanner: false,
          theme: delveTheme(),
          builder: (context, child) {
            final phone = usesPhoneLayout(MediaQuery.sizeOf(context));
            return Theme(
              data: delveTheme(
                  density: phone ? DelveDensity.phone : DelveDensity.desktop),
              child: child!,
            );
          },
          home: DelveShell(desktop: (_) => const GeneratorScreen()),
        ),
      );
}

final _random = math.Random();

/// One scrolling screen: header, dungeon title, map, room, settings, loot.
/// Built from the design kit; the phone flow (Phone-*.dc.html) and the
/// desktop editor (Main.dc.html) replace it in later phases.
class GeneratorScreen extends StatelessWidget {
  /// Creates the screen; it reads the session from [DungeonScope].
  const GeneratorScreen({super.key});

  /// Key of the screen's main scroll view (tests scroll it).
  static const listKey = ValueKey('generator-list');

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final desktop = DelveDensity.of(context).isDesktop;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Header(session: session, desktop: desktop),
            Expanded(
              child: LayoutBuilder(builder: (context, constraints) {
                const maxContent = 760.0;
                final side = math.max(desktop ? 24.0 : 16.0,
                    (constraints.maxWidth - maxContent) / 2);
                final content = constraints.maxWidth - 2 * side;
                return ListView(
                  key: listKey,
                  padding: EdgeInsets.fromLTRB(side, 18, side, 28),
                  children: [
                    _TitleBlock(session: session, desktop: desktop),
                    const SizedBox(height: 14),
                    _MapBlock(
                        session: session, desktop: desktop, width: content),
                    if (session.selectedRoom != null) ...[
                      const SizedBox(height: 16),
                      _RoomBlock(session: session, desktop: desktop),
                    ],
                    const SizedBox(height: 28),
                    _Settings(session: session, desktop: desktop),
                    const SizedBox(height: 28),
                    LootPanel(
                      dungeon: session.dungeon,
                      rules: session.rules,
                      onReroll: session.rerollLoot,
                      dense: desktop,
                    ),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// App bar (Main.dc.html header): brass mark and wordmark, then the
/// DM view | Players toggle and the Generate dice.
class _Header extends StatelessWidget {
  const _Header({required this.session, required this.desktop});

  final DungeonSession session;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: desktop ? 57 : 56,
      padding: EdgeInsets.symmetric(horizontal: desktop ? 20 : 10),
      decoration: const BoxDecoration(
        color: DelveColors.bar,
        border: Border(bottom: BorderSide(color: DelveColors.outline)),
      ),
      child: Row(
        children: [
          const DelveIcon(DelveIcons.logo, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Delve',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DelveText.wordmark()),
          ),
          DelveSegmented<MapView>(
            segments: const [
              DelveSegment(MapView.dm, 'DM view'),
              DelveSegment(MapView.players, 'Players'),
            ],
            selected: session.view,
            onChanged: session.setView,
          ),
          SizedBox(width: desktop ? 10 : 4),
          DelveIconButton(
            icon: const DelveIcon(DelveIcons.dice),
            tooltip: 'Generate',
            brass: true,
            onPressed: session.generate,
          ),
        ],
      ),
    );
  }
}

/// Dungeon name, meta line and seed chip (Main.dc.html main column head).
class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.session, required this.desktop});

  final DungeonSession session;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(d.name,
            style: desktop ? DelveText.dungeonTitle() : DelveText.sheetTitle()),
        const SizedBox(height: 4),
        Text(d.meta,
            key: const ValueKey('dungeon-meta'),
            style: DelveText.mono(12.5, color: DelveColors.onSurfaceVariant)),
        const SizedBox(height: 10),
        SeedChip(seed: d.params.seed),
      ],
    );
  }
}

/// The map in its well, fitted to the column width, with the legend.
class _MapBlock extends StatelessWidget {
  const _MapBlock(
      {required this.session, required this.desktop, required this.width});

  final DungeonSession session;
  final bool desktop;
  final double width;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final pad = desktop ? 16.0 : 10.0;
    // Well border, well padding, row labels and the 2 px rim on the right.
    final room =
        width - 2 - 2 * pad - DungeonMap.gutterLeft - DungeonMap.rimWidth;
    final fit = (room / d.layout.width).floorToDouble();
    final cell = fit.clamp(10.0, 26.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MapWell(
          padding: EdgeInsets.all(pad),
          child: DungeonMap(
            layout: d.layout,
            cellSize: cell,
            palette: session.palette,
            view: session.view,
            selectedRoom: session.selectedRoom,
            loot: d.loot.items,
            showBossMarker: d.params.showsBossMarker,
            showCoordinates: true,
            elevated: desktop,
            roomLabel: d.roomLabel,
            onRoomTap: (r) => session.selectRoom(r.number),
          ),
        ),
        const SizedBox(height: 12),
        MapLegend(
          palette: session.palette,
          showDmNote: session.view == MapView.dm,
        ),
      ],
    );
  }
}

/// The selected room: Phone-Room sheet content in a card on phone, the
/// Main.dc.html inspector card on desktop.
class _RoomBlock extends StatelessWidget {
  const _RoomBlock({required this.session, required this.desktop});

  final DungeonSession session;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final n = session.selectedRoom!;
    final detail = RoomDetail(
      key: ValueKey('room-detail-$n'),
      dungeon: d,
      room: d.layout.roomByNumber(n),
      view: session.view,
      purpose: session.purposeOverrides[n],
      // The desktop inspector card (Main.dc.html) has no purpose chips.
      onPurposeChanged: desktop ? null : (p) => session.setPurpose(n, p),
      notes: session.notes[n] ?? '',
      onNotesChanged: (t) => session.setNote(n, t),
      onClose: () => session.selectRoom(null),
      dense: desktop,
    );
    if (desktop) return detail;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: DelveColors.surface,
        borderRadius: BorderRadius.circular(DelveRadii.cardLarge),
        border: Border.all(color: DelveColors.outline),
      ),
      child: detail,
    );
  }
}

/// Section heading: Inter 13/600 on desktop (Main), 14/600 on phone
/// (Phone-Generate).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.desktop});

  final String text;
  final bool desktop;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text,
            style: desktop
                ? Theme.of(context).textTheme.labelMedium
                : Theme.of(context).textTheme.titleSmall),
      );
}

/// Generator settings: Main.dc.html "Generator settings" aside, with the
/// phone sizes from Phone-Generate.dc.html.
class _Settings extends StatelessWidget {
  const _Settings({required this.session, required this.desktop});

  final DungeonSession session;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final p = session.params;
    final rules = session.rules;
    final band = rules.band(p.size);
    final layout = session.dungeon.layout;
    final apply = session.apply;
    final noCombat = p.noCombatApplies;
    final canNoCombat = p.danger.allowsNoCombat;
    final gold = rules.deadEndGoldMultiplier == 2
        ? 'double gold'
        : 'gold ×${rules.deadEndGoldMultiplier}';
    final gap = SizedBox(height: desktop ? 20 : 18);
    const titleGap = SizedBox(height: 8);
    final suggested = suggestedGridSize(layout.requestedRooms);

    final modifiers = [
      ModifierRow(
        key: const ValueKey('modifier-boss'),
        title: 'Boss in ending room',
        note: noCombat
            ? 'Off while No combat is on'
            : (desktop
                ? 'Ending room holds a boss'
                : '+${rules.bossBonus} loot score'),
        effect: desktop ? '+${rules.bossBonus}' : null,
        value: p.bossApplies,
        card: desktop,
        onChanged: noCombat ? null : (v) => apply(p.copyWith(boss: v)),
      ),
      ModifierRow(
        key: const ValueKey('modifier-no-combat'),
        title: 'No combat',
        note: desktop
            ? (canNoCombat
                ? 'Rewards brains over blades'
                : 'Puzzle or Traps only')
            : (canNoCombat
                ? '+${rules.noCombatBonus} loot score'
                : '+${rules.noCombatBonus} · Puzzle or Traps only'),
        effect: desktop ? '+${rules.noCombatBonus}' : null,
        value: noCombat,
        card: desktop,
        onChanged: canNoCombat ? (v) => apply(p.copyWith(noCombat: v)) : null,
      ),
      ModifierRow(
        key: const ValueKey('modifier-dead-end'),
        title: 'Dead end',
        note: 'No top prize, $gold',
        effect: desktop ? '×${rules.deadEndGoldMultiplier}' : null,
        value: p.deadEnd,
        card: desktop,
        onChanged: (v) => apply(p.copyWith(deadEnd: v)),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('GENERATOR', style: DelveText.overline()),
        const SizedBox(height: 14),
        // Size
        _SectionTitle('Size', desktop: desktop),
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
          key: const ValueKey('size-caption'),
          style: DelveText.mono(desktop ? 12 : 12.5,
              color: DelveColors.onSurfaceVariant),
        ),
        gap,
        // Challenge rating and rooms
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
                onIncrement:
                    p.cr < 30 ? () => apply(p.copyWith(cr: p.cr + 1)) : null,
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
                  tooltip: 'Roll in range',
                  semanticLabel: 'Roll a room count in range',
                  // Rolls land in the band's [minRooms, maxRooms], never in
                  // the stepper-only overflow past maxRooms.
                  onPressed: () => apply(p.copyWith(
                      rooms: band.minRooms +
                          _random.nextInt(band.maxRooms - band.minRooms + 1))),
                ),
              ),
            ),
          ],
        ),
        gap,
        // Danger
        _SectionTitle('Danger', desktop: desktop),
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
          key: const ValueKey('danger-blurb'),
          style: TextStyle(
              fontSize: desktop ? 12.5 : 13,
              height: 1.45,
              color: DelveColors.onSurfaceVariant),
        ),
        gap,
        // Modifiers
        _SectionTitle('Modifiers', desktop: desktop),
        titleGap,
        if (desktop)
          for (var i = 0; i < modifiers.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            modifiers[i],
          ]
        else
          ModifierGroup(children: modifiers),
        gap,
        // Grid
        _SectionTitle('Grid', desktop: desktop),
        titleGap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: DelveNumberField(
                key: const ValueKey('grid-width'),
                label: 'Width (squares)',
                semanticLabel: 'Width (squares)',
                value: p.gridWidth,
                min: DungeonParams.minGrid,
                max: DungeonParams.maxGrid,
                onChanged: (v) => apply(p.copyWith(gridWidth: v)),
              ),
            ),
            const SizedBox(
              width: 24,
              height: 38,
              child: Center(
                child: ExcludeSemantics(
                  child: Text('×', style: TextStyle(color: DelveColors.muted)),
                ),
              ),
            ),
            Expanded(
              child: DelveNumberField(
                key: const ValueKey('grid-height'),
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
        if (layout.crowded) ...[
          titleGap,
          DangerCallout(
            key: const ValueKey('crowded-callout'),
            message: 'Only ${layout.placedRooms} of ${layout.requestedRooms} '
                'rooms fit on this grid.',
            actionLabel: 'Use $suggested×$suggested',
            onAction: () =>
                apply(p.copyWith(gridWidth: suggested, gridHeight: suggested)),
          ),
        ],
        gap,
        // Generate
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
    );
  }
}
