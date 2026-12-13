import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import 'flex_wrap.dart';
import 'rules_widgets.dart';

// The six table cards and the Item pools card of the House rules page
// (Rules.dc.html lines 51-148). Each edits a draft [HouseRules] through the
// editing helpers in house_rules.dart and hands the result to onChanged;
// a draft may be invalid while it is being typed (validate() reports it).

/// Cell padding (12 + 12) plus a little slack against rounding.
const double _cellPad = 26;

/// Two range fields with the dash between them: 44 + 6 + dash + 6 + 44.
double _rangeWidth(BuildContext context) =>
    88 +
    12 +
    rulesTextWidth(context, '–', rulesInter(14, color: DelveColors.muted));

/// "Very rare" from "Very Rare": the artboard's field labels are in
/// sentence case ("Very rare score band, minimum").
String _sentence(String label) =>
    label.substring(0, 1) + label.substring(1).toLowerCase();

/// "one", "two", ... for the cap rows' field labels ("Cap band one CR,
/// minimum"); digits past ten.
String _ordinalWord(int n) => switch (n) {
      1 => 'one',
      2 => 'two',
      3 => 'three',
      4 => 'four',
      5 => 'five',
      6 => 'six',
      7 => 'seven',
      8 => 'eight',
      9 => 'nine',
      10 => 'ten',
      _ => '$n',
    };

/// Largest number a field takes for a rule limited to [limit]: every number
/// with as many digits, so a value just past the limit can still be typed
/// and validate() explains it.
int _fieldMax(int limit) => math.pow(10, '$limit'.length).toInt() - 1;

/// The cards in page order, each a [FlexWrapItem] for the cards area
/// (`flex: 1 1 380px`, the pools card `flex: 1 1 100%`).
List<Widget> rulesCards({
  required HouseRules rules,
  required ValueChanged<HouseRules> onChanged,
  required DungeonParams example,
}) =>
    [
      FlexWrapItem(
          basis: 380, child: SizeBandsCard(rules: rules, onChanged: onChanged)),
      FlexWrapItem(
          basis: 380,
          child: ScoreBandsCard(rules: rules, onChanged: onChanged)),
      FlexWrapItem(
          basis: 380, child: RarityCapCard(rules: rules, onChanged: onChanged)),
      FlexWrapItem(
          basis: 380, child: ModifiersCard(rules: rules, onChanged: onChanged)),
      FlexWrapItem(
          basis: 380,
          child: RaritySpreadCard(rules: rules, onChanged: onChanged)),
      FlexWrapItem(
          basis: 380,
          child:
              GoldCard(rules: rules, onChanged: onChanged, example: example)),
      FlexWrapItem(
          basis: double.infinity,
          child: ItemPoolsCard(rules: rules, onChanged: onChanged)),
    ];

/// Size bands (Rules.dc.html lines 51-63): Size | Rooms | Items (34 / 33 /
/// 33 %), two 44 px fields per range; a "+" after the rooms when the band's
/// stepper goes past its maximum (Gargantuan's "20+").
class SizeBandsCard extends StatelessWidget {
  /// The card for [rules].
  const SizeBandsCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  @override
  Widget build(BuildContext context) {
    final range = _rangeWidth(context);
    final plus = 6 +
        rulesTextWidth(context, '+', rulesInter(13, color: DelveColors.muted));
    final anyPlus = DungeonSize.values
        .any((s) => rules.band(s).stepperMaxRooms > rules.band(s).maxRooms);
    final header = rulesInter(14, weight: FontWeight.w600);
    final sizeMin = DungeonSize.values
        .map((s) => rulesTextWidth(context, s.label, header))
        .reduce(math.max);
    const roomsMax = HouseRules.maxRoomsLimit;
    const itemsMax = HouseRules.maxItemsLimit;

    return RulesCard(
      title: 'Size bands',
      description: 'Room count and item count for each dungeon size.',
      children: [
        RulesTable(
          columns: [
            RulesColumn('Size', 0.34, minWidth: sizeMin + _cellPad),
            RulesColumn('Rooms', 0.33,
                minWidth: range + (anyPlus ? plus : 0) + _cellPad),
            RulesColumn('Items', 0.33, minWidth: range + _cellPad),
          ],
          rows: [
            for (final size in DungeonSize.values)
              _row(size, rules.band(size), roomsMax, itemsMax),
          ],
        ),
      ],
    );
  }

  List<Widget> _row(DungeonSize size, SizeBand b, int roomsMax, int itemsMax) {
    void set(SizeBand next) => onChanged(rules.withSizeBand(size, next));
    final name = size.label;
    return [
      RulesRowHeader(name),
      RulesRange(children: [
        RulesField(
          value: b.minRooms,
          label: '$name rooms, minimum',
          max: _fieldMax(roomsMax),
          onChanged: (v) => set(b.copyWith(minRooms: v)),
        ),
        rulesDash,
        RulesField(
          value: b.maxRooms,
          label: '$name rooms, maximum',
          hint: b.stepperMaxRooms > b.maxRooms ? 'or more' : null,
          max: _fieldMax(roomsMax),
          onChanged: (v) => set(b.copyWith(maxRooms: v)),
        ),
        // Read as the field's hint instead.
        if (b.stepperMaxRooms > b.maxRooms)
          ExcludeSemantics(
              child:
                  Text('+', style: rulesInter(13, color: DelveColors.muted))),
      ]),
      RulesRange(children: [
        RulesField(
          value: b.minItems,
          label: '$name items, minimum',
          max: _fieldMax(itemsMax),
          onChanged: (v) => set(b.copyWith(minItems: v)),
        ),
        rulesDash,
        RulesField(
          value: b.maxItems,
          label: '$name items, maximum',
          max: _fieldMax(itemsMax),
          onChanged: (v) => set(b.copyWith(maxItems: v)),
        ),
      ]),
    ];
  }
}

/// Loot score bands (lines 64-76): Loot score | Top prize rarity (45 /
/// 55 %). Each row's range runs to the next band's minimum minus one, so
/// editing a maximum moves the next minimum (and the reverse); the last row
/// reads "and up".
class ScoreBandsCard extends StatelessWidget {
  /// The card for [rules].
  const ScoreBandsCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  @override
  Widget build(BuildContext context) {
    final ranges = rules.scoreRanges;
    final label = rulesInter(14, weight: FontWeight.w600);
    final rarityMin = 16 +
        Rarity.values
            .map((r) => rulesTextWidth(context, r.label, label))
            .reduce(math.max);
    final max = _fieldMax(HouseRules.maxScoreLimit);
    return RulesCard(
      title: 'Loot score bands',
      description:
          'Loot score = CR + rooms + modifiers. The band sets the top prize '
          'rarity.',
      children: [
        RulesTable(
          columns: [
            // The last row reads "[28] and up", wider than a range at
            // large text sizes.
            RulesColumn('Loot score', 0.45,
                minWidth: math.max(
                        _rangeWidth(context),
                        50 +
                            rulesTextWidth(context, 'and up', rulesInter(14))) +
                    _cellPad),
            RulesColumn('Top prize rarity', 0.55,
                minWidth: rarityMin + _cellPad),
          ],
          rows: [
            for (var i = 0; i < ranges.length; i++)
              [
                RulesRange(children: [
                  RulesField(
                    value: ranges[i].min,
                    label: '${_sentence(ranges[i].rarity.label)} score band, '
                        'minimum',
                    max: max,
                    onChanged: (v) => onChanged(rules.withScoreRangeMin(i, v)),
                  ),
                  if (ranges[i].max == null)
                    Text('and up',
                        style: rulesInter(14, color: DelveColors.muted))
                  else ...[
                    rulesDash,
                    RulesField(
                      value: ranges[i].max!,
                      label: '${_sentence(ranges[i].rarity.label)} score '
                          'band, maximum',
                      max: max,
                      onChanged: (v) =>
                          onChanged(rules.withScoreRangeMax(i, v)),
                    ),
                  ],
                ]),
                RulesRarityLabel(ranges[i].rarity),
              ],
          ],
        ),
      ],
    );
  }
}

/// Rarity cap (lines 77-87): Dungeon CR | Highest top prize (45 / 55 %).
/// One row per cap and, below CR 30, an open "and up" row. The first row
/// always starts at CR 1 (shown, not editable). Each row's cap is a menu
/// button ("Cap for CR 1 to 4: Rare"); "No cap" is offered on the last
/// capped row (removing that cap) and on the open row.
class RarityCapCard extends StatelessWidget {
  /// The card for [rules].
  const RarityCapCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  /// The cap menu button's accessible name.
  static String capLabel(CapRow row) {
    final range = row.maxCr == null
        ? 'CR ${row.minCr} and up'
        : 'CR ${row.minCr} to ${row.maxCr}';
    return 'Cap for $range: ${row.cap?.label ?? 'No cap'}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = rules.capRows;
    final caps = rules.caps.length;
    final buttonText = rulesInter(13, weight: FontWeight.w600);
    final buttonMin = 20 +
        16 +
        20 +
        2 +
        [
          for (final r in Rarity.values)
            rulesTextWidth(context, r.label, buttonText),
          rulesTextWidth(context, 'No cap', buttonText),
        ].reduce(math.max);
    final upMin = 50 + rulesTextWidth(context, 'and up', rulesInter(14));
    return RulesCard(
      title: 'Rarity cap',
      description: 'Stops low-CR mega dungeons from dropping legendaries.',
      children: [
        RulesTable(
          columns: [
            RulesColumn('Dungeon CR', 0.45,
                minWidth: math.max(_rangeWidth(context), upMin) + _cellPad),
            RulesColumn('Highest top prize', 0.55,
                minWidth: buttonMin + _cellPad),
          ],
          rows: [
            for (var i = 0; i < rows.length; i++)
              [
                _range(i, rows[i]),
                _CapMenu(
                  key: ValueKey('cap-menu-$i'),
                  row: rows[i],
                  index: i,
                  offerNoCap: i >= caps - 1,
                  onSelected: (cap) =>
                      onChanged(rules.withCapRowRarity(i, cap)),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _range(int i, CapRow row) {
    const max = 99;
    if (row.isOpen) {
      return RulesRange(children: [
        RulesField(
          value: row.minCr,
          label: 'Uncapped from CR',
          max: max,
          onChanged: (v) => onChanged(rules.withCapRowMin(i, v)),
        ),
        Text('and up', style: rulesInter(14, color: DelveColors.muted)),
      ]);
    }
    final band = 'Cap band ${_ordinalWord(i + 1)} CR';
    return RulesRange(children: [
      if (i == 0)
        RulesFixedField(value: row.minCr, label: '$band, minimum')
      else
        RulesField(
          value: row.minCr,
          label: '$band, minimum',
          max: max,
          onChanged: (v) => onChanged(rules.withCapRowMin(i, v)),
        ),
      rulesDash,
      RulesField(
        value: row.maxCr!,
        label: '$band, maximum',
        max: max,
        onChanged: (v) => onChanged(rules.withCapRowMax(i, v)),
      ),
    ]);
  }
}

/// A cap row's menu button (Rules.dc.html line 82): 30 px, padding 0 10,
/// r7, #2E3950 border on #0F141D, 13/600 in the cap's rarity colour (No
/// cap #C9D0DC) with its 8 px diamond, gap 8, and a 12 px #8792A8 chevron.
class _CapMenu extends StatelessWidget {
  const _CapMenu({
    super.key,
    required this.row,
    required this.index,
    required this.offerNoCap,
    required this.onSelected,
  });

  final CapRow row;
  final int index;
  final bool offerNoCap;
  final ValueChanged<Rarity?> onSelected;

  @override
  Widget build(BuildContext context) {
    final cap = row.cap;
    return RulesMenuButton<Rarity?>(
      selected: cap,
      semanticLabel: RarityCapCard.capLabel(row),
      optionKeyPrefix: 'cap-option-$index',
      options: [
        for (final r in Rarity.values) RulesMenuOption(r, r.label, rarity: r),
        if (offerNoCap) const RulesMenuOption(null, 'No cap'),
      ],
      onSelected: onSelected,
      // 30 px at least, so large text grows the button; the label gives
      // way (ellipsis) before the row can overflow a narrow cell.
      buttonBuilder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: state.hovered
              ? DelveColors.surfaceContainer
              : DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cap != null) ...[
              RarityDiamond(rarity: cap, size: 8),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(cap?.label ?? 'No cap',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: rulesInter(13,
                      weight: FontWeight.w600,
                      color: cap?.color ?? DelveColors.onSurfaceSoft)),
            ),
            const SizedBox(width: 8),
            const DelveIcon(DelveIcons.chevronDown,
                size: 12, color: DelveColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Modifiers (lines 88-98): Modifier | Effect (55 / 45 %): "+ [3] score"
/// for a boss, "+ [1] score" for no combat, "No top prize, gold × [2]" for
/// a dead end.
class ModifiersCard extends StatelessWidget {
  /// The card for [rules].
  const ModifiersCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  @override
  Widget build(BuildContext context) {
    // "+ [3] score": the field reads "Boss bonus, 3, loot score points";
    // the fragments around it are not read on their own.
    final plus = ExcludeSemantics(
        child: Text('+', style: rulesInter(14, color: DelveColors.muted)));
    final score = ExcludeSemantics(child: rulesNote('score'));
    final effectMin = rulesTextWidth(context, '+', rulesInter(14)) +
        12 +
        44 +
        rulesTextWidth(context, 'score', rulesInter(13));
    return RulesCard(
      title: 'Modifiers',
      description: 'Boss and No combat can’t both apply: a boss means a fight.',
      children: [
        RulesTable(
          columns: [
            const RulesColumn('Modifier', 0.55),
            RulesColumn('Effect', 0.45, minWidth: effectMin + _cellPad),
          ],
          rows: [
            [
              const RulesRowHeader('Boss in the ending room'),
              RulesRange(children: [
                plus,
                RulesField(
                  value: rules.bossBonus,
                  label: 'Boss bonus',
                  hint: 'loot score points',
                  max: 99,
                  onChanged: (v) => onChanged(rules.copyWith(bossBonus: v)),
                ),
                score,
              ]),
            ],
            [
              const RulesRowHeader('Puzzle or trap dungeon, no combat'),
              RulesRange(children: [
                plus,
                RulesField(
                  value: rules.noCombatBonus,
                  label: 'No combat bonus',
                  hint: 'loot score points',
                  max: 99,
                  onChanged: (v) => onChanged(rules.copyWith(noCombatBonus: v)),
                ),
                score,
              ]),
            ],
            [
              const RulesRowHeader('Dead end'),
              RulesRange(wrap: true, children: [
                ExcludeSemantics(child: rulesNote('No top prize, gold ×')),
                RulesField(
                  value: rules.deadEndGoldMultiplier,
                  label: 'Dead end gold multiplier',
                  hint: 'no top prize, gold times this',
                  max: 99,
                  onChanged: (v) =>
                      onChanged(rules.copyWith(deadEndGoldMultiplier: v)),
                ),
              ]),
            ],
          ],
        ),
      ],
    );
  }
}

/// Item rarity spread (lines 99-109): Slot | How many | Rarity (28 / 26 /
/// 46 %): top prize count, runner-up range, and "All remaining".
class RaritySpreadCard extends StatelessWidget {
  /// The card for [rules].
  const RaritySpreadCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  static Widget _rarity(String text) => Text(text,
      style: rulesInter(13, height: 1.4, color: DelveColors.onSurfaceSoft));

  @override
  Widget build(BuildContext context) {
    final max = _fieldMax(HouseRules.maxPrizesLimit);
    final slotMin = rulesTextWidth(
        context, 'Runner-up', rulesInter(14, weight: FontWeight.w600));
    return RulesCard(
      title: 'Item rarity spread',
      description: 'How the rolled item count splits by rarity.',
      children: [
        RulesTable(
          columns: [
            RulesColumn('Slot', 0.28, minWidth: slotMin + _cellPad),
            RulesColumn('How many', 0.26,
                minWidth: _rangeWidth(context) + _cellPad),
            const RulesColumn('Rarity', 0.46, minWidth: 90),
          ],
          rows: [
            [
              const RulesRowHeader('Top prize'),
              RulesField(
                value: rules.topPrizes,
                label: 'Top prize count',
                max: max,
                onChanged: (v) => onChanged(rules.copyWith(topPrizes: v)),
              ),
              _rarity("The band's rarity, in the ending room"),
            ],
            [
              const RulesRowHeader('Runner-up'),
              RulesRange(children: [
                RulesField(
                  value: rules.runnerUpMin,
                  label: 'Runner-up count, minimum',
                  max: max,
                  onChanged: (v) => onChanged(rules.copyWith(runnerUpMin: v)),
                ),
                rulesDash,
                RulesField(
                  value: rules.runnerUpMax,
                  label: 'Runner-up count, maximum',
                  max: max,
                  onChanged: (v) => onChanged(rules.copyWith(runnerUpMax: v)),
                ),
              ]),
              _rarity('One rarity lower'),
            ],
            [
              const RulesRowHeader('The rest'),
              rulesNote('All remaining'),
              _rarity('Two rarities lower, never below Common'),
            ],
          ],
        ),
      ],
    );
  }
}

/// Gold (lines 110-118): the formula row "CR × Rooms × [25] gp" (padding
/// 14, r12, #0F141D, #232C3D border, 15 px, gap 8, mono chips padding 5 10
/// r7 on #182030 with a #2E3950 border) and a mono 12.5 #8792A8 example
/// worked out for [example] ("CR 6 · 8 rooms → 6 × 8 × 25 = 1,200 gp").
class GoldCard extends StatelessWidget {
  /// The card for [rules], with the example line for [example].
  const GoldCard({
    super.key,
    required this.rules,
    required this.onChanged,
    required this.example,
  });

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  /// The setup the example line works through (the session's).
  final DungeonParams example;

  /// The example line for [rules] and [p].
  /// Rooms count across every floor, as the generator's gold does.
  static String exampleLine(HouseRules rules, DungeonParams p) {
    final g = rules.goldPerCrPerRoom;
    final n = p.rooms * p.floors;
    return 'CR ${p.cr} · $n rooms → ${p.cr} × $n × $g = '
        '${formatGp(p.cr * n * g)}';
  }

  @override
  Widget build(BuildContext context) {
    Widget chip(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: DelveColors.surfaceContainer,
            borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
            border: Border.all(color: DelveColors.outlineStrong),
          ),
          child: Text(text, style: DelveText.mono(15)),
        );
    final times = ExcludeSemantics(
        child: Text('×', style: rulesInter(15, color: DelveColors.muted)));
    return RulesCard(
      title: 'Gold',
      description: 'Dead end multiplies this by its gold multiplier.',
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: DelveColors.surfaceSunken,
            borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
            border: Border.all(color: DelveColors.outline),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              chip('CR'),
              times,
              chip('Rooms'),
              times,
              RulesField(
                value: rules.goldPerCrPerRoom,
                label: 'Gold per CR per room',
                width: 56,
                max: 99999,
                onChanged: (v) =>
                    onChanged(rules.copyWith(goldPerCrPerRoom: v)),
              ),
              Text('gp',
                  style: DelveText.mono(15,
                      weight: FontWeight.w700, color: DelveColors.primary)),
            ],
          ),
        ),
        Text(
          exampleLine(rules, example),
          key: const ValueKey('gold-example'),
          style: DelveText.mono(12.5, color: DelveColors.muted),
        ),
      ],
    );
  }
}

/// Item pools (lines 119-148), spanning the cards area: one column per
/// rarity in a `repeat(auto-fill, minmax(150px, 1fr))` grid, gap 14. Each
/// column: the rarity's diamond, name (13/700) and mono item count over a
/// 2 px rarity rule; item rows (min 40, padding 0 4 0 10, r9, #182030, a
/// remove button "Remove <name>"); and the dashed "Add item" button, which
/// turns into a text field (Enter adds, Escape cancels).
class ItemPoolsCard extends StatefulWidget {
  /// The card for [rules].
  const ItemPoolsCard(
      {super.key, required this.rules, required this.onChanged});

  /// The draft.
  final HouseRules rules;

  /// Called with each edit.
  final ValueChanged<HouseRules> onChanged;

  @override
  State<ItemPoolsCard> createState() => _ItemPoolsCardState();
}

class _ItemPoolsCardState extends State<ItemPoolsCard> {
  /// The pool whose "Add item" is showing its text field.
  Rarity? _adding;

  /// Why the last name typed there was not added.
  String? _addError;

  /// Each pool's "Add item" button, so focus can go back to it when its
  /// text field closes from the keyboard.
  final Map<Rarity, FocusNode> _addNodes = {
    for (final r in Rarity.values) r: FocusNode(debugLabel: 'Add ${r.label}'),
  };

  @override
  void dispose() {
    for (final n in _addNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _focusAdd(Rarity rarity) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addNodes[rarity]!.requestFocus();
      });

  void _add(Rarity rarity, String name) {
    final next = widget.rules.withPoolItemAdded(rarity, name);
    if (identical(next, widget.rules) && name.trim().isNotEmpty) {
      // Keep the field open and say why (the length is capped as typed).
      final pool = widget.rules.itemPools[rarity] ?? const <String>[];
      setState(() => _addError = pool.length >= HouseRules.maxPoolSize
          ? 'This pool is full.'
          : 'Already in ${rarity.label}.');
      return;
    }
    setState(() {
      _adding = null;
      _addError = null;
    });
    if (!identical(next, widget.rules)) widget.onChanged(next);
    _focusAdd(rarity);
  }

  @override
  Widget build(BuildContext context) => RulesCard(
        title: 'Item pools',
        description: 'Items the generator draws from, by rarity. Your '
            'homebrew goes here too.',
        children: [
          LayoutBuilder(builder: (context, constraints) {
            const gap = 14.0;
            final w = constraints.maxWidth;
            // The 150 px column basis grows with the text size.
            final basis = MediaQuery.textScalerOf(context).scale(150);
            final n = math.max(1, ((w + gap) / (basis + gap)).floor());
            final col = (w - gap * (n - 1)) / n;
            return CssFlexWrap(
              gap: gap,
              children: [
                // A focus group each: Tab runs down one pool (its Remove
                // buttons, then Add item) before the next.
                for (final r in Rarity.values)
                  FlexWrapItem(
                      basis: col,
                      grow: 0,
                      child: FocusTraversalGroup(child: _column(r))),
              ],
            );
          }),
        ],
      );

  Widget _column(Rarity rarity) {
    final pool = widget.rules.itemPools[rarity] ?? const <String>[];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '${rarity.label} items',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: rarity.color, width: 2)),
            ),
            child: Semantics(
              header: true,
              label: '${rarity.label}, ${pool.length} '
                  '${pool.length == 1 ? 'item' : 'items'}',
              excludeSemantics: true,
              child: Row(
                children: [
                  RarityDiamond(rarity: rarity, size: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(rarity.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: rulesInter(13,
                            weight: FontWeight.w700, color: rarity.color)),
                  ),
                  const SizedBox(width: 6),
                  Text('${pool.length}',
                      key: ValueKey('pool-count-${rarity.name}'),
                      style: DelveText.mono(12, color: DelveColors.muted)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < pool.length; i++) ...[
            _item(rarity, i, pool[i]),
            const SizedBox(height: 6),
          ],
          // The list's own 8 px gap to the button (6 + 2 after the last row).
          SizedBox(height: pool.isEmpty ? 8 : 2),
          if (_adding == rarity)
            RulesTextInput(
              key: ValueKey('add-item-field-${rarity.name}'),
              label: 'New ${rarity.label} item',
              onSubmitted: (text) => _add(rarity, text),
              onEscape: () {
                setState(() {
                  _adding = null;
                  _addError = null;
                });
                _focusAdd(rarity);
              },
              onCancel: () {
                if (_adding == rarity) {
                  setState(() {
                    _adding = null;
                    _addError = null;
                  });
                }
              },
            )
          else
            _addButton(rarity),
          if (_adding == rarity && _addError != null) ...[
            const SizedBox(height: 4),
            Semantics(
              liveRegion: true,
              child: Text(_addError!,
                  key: ValueKey('add-item-error-${rarity.name}'),
                  style: rulesInter(12, color: DelveColors.dangerText)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _item(Rarity rarity, int index, String name) => Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(DelveRadii.toggle),
          border: Border.all(color: DelveColors.outline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(name, style: rulesInter(13, height: 1.3)),
            ),
            const SizedBox(width: 6),
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.close, size: 13),
              tooltip: 'Remove $name',
              size: DelveIconButtonSize.zoom,
              color: DelveColors.muted,
              onPressed: () => widget
                  .onChanged(widget.rules.withPoolItemRemoved(rarity, index)),
            ),
          ],
        ),
      );

  Widget _addButton(Rarity rarity) => DelveTapTarget(
        key: ValueKey('add-item-${rarity.name}'),
        focusNode: _addNodes[rarity],
        // The dashed border lightens on hover itself.
        hoverOverlay: false,
        onTap: () => setState(() {
          _adding = rarity;
          _addError = null;
        }),
        semanticLabel: 'Add ${rarity.label} item',
        focusRadius: DelveRadii.toggle,
        builder: (context, state) => CustomPaint(
          painter: DashedBorderPainter(
            color: state.hovered ? DelveColors.muted : kRulesDashed,
            radius: DelveRadii.toggle,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const DelveIcon(DelveIcons.plus,
                    size: 13, color: DelveColors.onSurfaceVariant),
                const SizedBox(width: 6),
                Text('Add item',
                    style: rulesInter(13,
                        weight: FontWeight.w600,
                        color: DelveColors.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      );
}
