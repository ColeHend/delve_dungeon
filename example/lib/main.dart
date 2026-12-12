import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  // The fonts ship with the package (assets/google_fonts), so never go to the
  // network for them. A weight that is not bundled then logs an error naming
  // the missing file instead of quietly downloading it, and release Android
  // builds need no INTERNET permission.
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const DelveDemo());
}

class DelveDemo extends StatelessWidget {
  const DelveDemo({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Delve',
        debugShowCheckedModeBanner: false,
        theme: delveTheme(),
        home: const GeneratorScreen(),
      );
}

/// One scrolling screen: map, settings, loot. A starting point for the real
/// phone and desktop layouts in the design.
class GeneratorScreen extends StatefulWidget {
  const GeneratorScreen({super.key});

  @override
  State<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends State<GeneratorScreen> {
  final _generator = DungeonGenerator();
  late Dungeon _dungeon = _generator.generate(const DungeonParams());
  MapView _view = MapView.dm;
  int? _selected;

  DungeonParams get _params => _dungeon.params;

  void _apply(DungeonParams params) => setState(() {
        final mapChanges = params.seed != _params.seed ||
            params.rooms != _params.rooms ||
            params.gridWidth != _params.gridWidth ||
            params.gridHeight != _params.gridHeight ||
            params.danger != _params.danger;
        _dungeon = _generator.withParams(_dungeon, params);
        if (mapChanges) _selected = null;
      });

  @override
  Widget build(BuildContext context) {
    final d = _dungeon;
    return Scaffold(
      appBar: AppBar(
        title: Text(d.name, style: DelveText.display(20)),
        actions: [
          IconButton(
            tooltip: _view == MapView.dm ? 'Show players view' : 'Show DM view',
            icon: Icon(_view == MapView.dm
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined),
            onPressed: () => setState(() =>
                _view = _view == MapView.dm ? MapView.players : MapView.dm),
          ),
          IconButton(
            tooltip: 'Generate',
            icon: const Icon(Icons.casino_outlined),
            onPressed: () => _apply(_params.copyWith(
                seed: DungeonGenerator.randomSeed(), lootNonce: 0)),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final fit = (constraints.maxWidth - 32 - DungeonMap.gutterLeft) /
            d.layout.width;
        final cell = math.max(10.0, math.min(26.0, fit.floorToDouble()));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${d.summary} · seed ${formatSeed(_params.seed)}',
                style:
                    DelveText.mono(12.5, color: DelveColors.onSurfaceVariant)),
            const SizedBox(height: 12),
            Center(
              child: DungeonMap(
                layout: d.layout,
                cellSize: cell,
                view: _view,
                selectedRoom: _selected,
                loot: d.loot.items,
                showBossMarker: _params.showsBossMarker,
                showCoordinates: true,
                onRoomTap: (room) => setState(() => _selected = room.number),
              ),
            ),
            if (d.layout.crowded)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Only ${d.layout.placedRooms} of ${d.layout.requestedRooms} '
                  'rooms fit. Try a ${suggestedGridSize(d.layout.requestedRooms)}'
                  '-square grid.',
                  style: const TextStyle(color: DelveColors.danger),
                ),
              ),
            if (_selected != null) _RoomCard(dungeon: d, number: _selected!),
            const SizedBox(height: 16),
            _Settings(
                params: _params, rules: _generator.rules, onChanged: _apply),
            const SizedBox(height: 16),
            _LootCard(
              loot: d.loot,
              onReroll: () =>
                  setState(() => _dungeon = _generator.rerollLoot(_dungeon)),
            ),
          ],
        );
      }),
    );
  }
}

class _Settings extends StatelessWidget {
  const _Settings(
      {required this.params, required this.rules, required this.onChanged});

  final DungeonParams params;
  final HouseRules rules;
  final ValueChanged<DungeonParams> onChanged;

  @override
  Widget build(BuildContext context) {
    final band = rules.band(params.size);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<DungeonSize>(
          showSelectedIcon: false,
          segments: [
            for (final s in DungeonSize.values)
              ButtonSegment(value: s, label: Text(s.letter), tooltip: s.label),
          ],
          selected: {params.size},
          onSelectionChanged: (selection) =>
              onChanged(params.withSize(selection.first, rules)),
        ),
        const SizedBox(height: 6),
        Text(
            '${params.size.label} · ${band.roomsLabel} rooms · '
            '${band.itemsLabel} items',
            style: DelveText.mono(12, color: DelveColors.onSurfaceVariant)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _Stepper(
              label: 'Challenge rating',
              value: params.cr,
              onDown: params.cr > 1
                  ? () => onChanged(params.copyWith(cr: params.cr - 1))
                  : null,
              onUp: params.cr < 30
                  ? () => onChanged(params.copyWith(cr: params.cr + 1))
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Stepper(
              label: 'Rooms',
              value: params.rooms,
              onDown: params.rooms > band.minRooms
                  ? () => onChanged(params.copyWith(rooms: params.rooms - 1))
                  : null,
              onUp: params.rooms < band.stepperMaxRooms
                  ? () => onChanged(params.copyWith(rooms: params.rooms + 1))
                  : null,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final danger in Danger.values)
            ChoiceChip(
              label: Text(danger.label),
              selected: params.danger == danger,
              onSelected: (_) => onChanged(params.copyWith(danger: danger)),
            ),
        ]),
        const SizedBox(height: 4),
        Text(params.danger.blurb,
            style: const TextStyle(color: DelveColors.onSurfaceVariant)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Boss in ending room'),
          subtitle: Text(params.noCombatApplies
              ? 'Off while No combat is on'
              : '+${rules.bossBonus} loot score'),
          value: params.bossApplies,
          onChanged: params.noCombatApplies
              ? null
              : (v) => onChanged(params.copyWith(boss: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('No combat'),
          subtitle: Text(params.danger.allowsNoCombat
              ? '+${rules.noCombatBonus} loot score'
              : 'Puzzle or Traps only'),
          value: params.noCombatApplies,
          onChanged: params.danger.allowsNoCombat
              ? (v) => onChanged(params.copyWith(noCombat: v))
              : null,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Dead end'),
          subtitle: Text('No top prize, gold ×${rules.deadEndGoldMultiplier}'),
          value: params.deadEnd,
          onChanged: (v) => onChanged(params.copyWith(deadEnd: v)),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper(
      {required this.label, required this.value, this.onDown, this.onUp});

  final String label;
  final int value;
  final VoidCallback? onDown;
  final VoidCallback? onUp;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        Row(children: [
          IconButton(
              tooltip: 'Lower $label',
              onPressed: onDown,
              icon: const Icon(Icons.remove)),
          Expanded(
            child: Text('$value',
                textAlign: TextAlign.center,
                style: DelveText.mono(22, weight: FontWeight.w700)),
          ),
          IconButton(
              tooltip: 'Raise $label',
              onPressed: onUp,
              icon: const Icon(Icons.add)),
        ]),
      ],
    );
  }
}

class _LootCard extends StatelessWidget {
  const _LootCard({required this.loot, required this.onReroll});

  final LootResult loot;
  final VoidCallback onReroll;

  @override
  Widget build(BuildContext context) {
    final top = loot.topRarity;
    final capNote = loot.capped
        ? 'Score lands in ${loot.scoreRarity.label}, capped to ${top.label}.'
        : (loot.cap == null
            ? 'No rarity cap at this CR.'
            : 'Cap is ${loot.cap!.label}, not reached.');
    return Card(
      color: DelveColors.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LOOT SCORE', style: DelveText.overline()),
                Text('${loot.score}',
                    style: DelveText.mono(40, weight: FontWeight.w700)),
              ]),
              const SizedBox(width: 20),
              Expanded(
                child: Text(
                  loot.terms
                      .map((t) =>
                          '${t.label} ${t == loot.terms.first ? '' : '+'}${t.value}')
                      .join('   '),
                  style:
                      DelveText.mono(13, color: DelveColors.onSurfaceVariant),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              loot.deadEnd
                  ? 'Top prize: none (dead end)'
                  : 'Top prize: ${top.label}',
              style: TextStyle(
                  color: loot.deadEnd ? DelveColors.muted : top.color,
                  fontWeight: FontWeight.w700),
            ),
            Text(capNote,
                style: TextStyle(
                    color:
                        loot.capped ? DelveColors.primary : DelveColors.muted,
                    fontSize: 12)),
            const Divider(height: 24),
            Row(children: [
              Expanded(
                child: Text('Items · ${loot.items.length}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              TextButton.icon(
                onPressed: onReroll,
                icon: const Icon(Icons.casino_outlined, size: 18),
                label: const Text('Reroll items'),
              ),
            ]),
            for (final item in loot.items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Transform.rotate(
                  angle: math.pi / 4,
                  child: Container(
                      width: 10, height: 10, color: item.rarity.color),
                ),
                title: Text(item.name),
                subtitle: Text(
                  '${item.rarity.label}${item.isTopPrize ? ' · top prize' : ''}',
                  style: TextStyle(color: item.rarity.color),
                ),
                trailing:
                    Text('R${item.roomNumber}', style: DelveText.mono(12)),
              ),
            const Divider(height: 24),
            Row(children: [
              Expanded(
                child: Text(loot.goldFormula,
                    style: DelveText.mono(12,
                        color: DelveColors.onSurfaceVariant)),
              ),
              Text(formatGp(loot.gold),
                  style: DelveText.mono(24,
                      weight: FontWeight.w700, color: DelveColors.primary)),
            ]),
          ],
        ),
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.dungeon, required this.number});

  final Dungeon dungeon;
  final int number;

  @override
  Widget build(BuildContext context) {
    final room = dungeon.layout.roomByNumber(number);
    final items = dungeon.loot.itemsInRoom(number);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: DelveColors.surfaceContainer,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: DelveColors.primary,
          foregroundColor: DelveColors.onPrimary,
          child: Text('$number'),
        ),
        title: Text(dungeon.roomLabel(room)),
        subtitle: Text(
          '${room.width}×${room.height} squares · '
          '${room.widthFt}×${room.heightFt} ft\n'
          '${items.isEmpty ? 'No loot here' : items.map((i) => i.name).join(', ')}',
        ),
        isThreeLine: true,
      ),
    );
  }
}
