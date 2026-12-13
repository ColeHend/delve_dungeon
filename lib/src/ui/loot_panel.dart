import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../core/dungeon_generator.dart';
import '../core/house_rules.dart';
import '../core/loot_calculator.dart';
import '../core/models.dart';
import 'controls/announce.dart';
import 'controls/buttons.dart';
import 'controls/focus_ring.dart';
import 'controls/kit_style.dart';
import 'controls/sheet.dart';
import 'delve_icons.dart';
import 'delve_theme.dart';
import 'rarity_widgets.dart';

/// The loot sheet body (Phone-Loot.dc.html lines 32-79) and the desktop
/// inspector's Loot tab (Main.dc.html lines 175-219): [LootScoreCard], the
/// Items header with a Reroll button, one [LootItemRow] per item and the
/// [LootGoldCard].
///
/// Phone: everything 12 px apart, as in the sheet. Desktop ([dense]): the
/// three sections 14 px apart and the item list 8 px under its header.
/// The panel does not scroll; put it in a scroll view when it can outgrow
/// its space.
///
/// After Reroll, the new loot is announced to screen readers ("Rerolled:
/// 7 items, top prize Ring of Protection"), since focus stays on the button.
class LootPanel extends StatefulWidget {
  /// The loot of [dungeon] under [rules]. [onReroll] rolls new items
  /// without touching the map.
  const LootPanel({
    super.key,
    required this.dungeon,
    required this.rules,
    required this.onReroll,
    this.dense = false,
    this.showFloors = false,
  });

  final Dungeon dungeon;
  final HouseRules rules;
  final VoidCallback onReroll;

  /// The desktop inspector variant.
  final bool dense;

  /// On a dungeon with several floors, each row names its room and floor
  /// ("Rare · Room 12 · Floor 2", Floors-Details.dc.html) instead of the
  /// R12 chip.
  final bool showFloors;

  /// Shown in place of the items when the dungeon has no rooms yet (a
  /// blank map).
  static const noRoomsText = 'Draw rooms to place loot';

  /// What is announced after a reroll of [loot].
  static String rerollAnnouncement(LootResult loot) {
    final n = loot.items.length;
    final top = loot.topPrize;
    return 'Rerolled: $n ${n == 1 ? 'item' : 'items'}'
        '${top == null ? '' : ', top prize ${top.name}'}';
  }

  @override
  State<LootPanel> createState() => _LootPanelState();
}

class _LootPanelState extends State<LootPanel> {
  bool _rerolled = false;

  void _reroll() {
    _rerolled = true;
    widget.onReroll();
    // Only the rebuild this reroll causes may announce it: if the loot did
    // not change, the flag must not linger until the next Generate.
    WidgetsBinding.instance.addPostFrameCallback((_) => _rerolled = false);
  }

  @override
  void didUpdateWidget(LootPanel old) {
    super.didUpdateWidget(old);
    if (_rerolled && !identical(old.dungeon.loot, widget.dungeon.loot)) {
      _rerolled = false;
      delveAnnounce(context, LootPanel.rerollAnnouncement(widget.dungeon.loot));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dungeon = widget.dungeon;
    final rules = widget.rules;
    final dense = widget.dense;
    final loot = dungeon.loot;
    final header = _ItemsHeader(
      count: loot.items.length,
      range: rules.band(dungeon.params.size).itemsLabel,
      onReroll: _reroll,
      dense: dense,
    );
    final removed = loot.deadEnd ? loot.rolledCount - loot.items.length : 0;
    final floors = widget.showFloors && dungeon.floors.length > 1;
    final rows = <Widget>[
      if (dungeon.totalRooms == 0)
        Text(LootPanel.noRoomsText,
            key: const ValueKey('loot-no-rooms'),
            style: kitInter(dense ? 13 : 14, color: DelveColors.muted))
      else ...[
        for (var i = 0; i < removed; i++)
          LootPlaceholderRow(rarity: loot.topRarity, dense: dense),
        for (final item in loot.items)
          LootItemRow(
            item: item,
            dense: dense,
            floorNumber:
                floors ? (dungeon.floorOf(item.roomNumber) ?? 0) + 1 : null,
          ),
      ],
    ];
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: _gapped(rows, 6),
    );
    final score = LootScoreCard(dungeon: dungeon, rules: rules, dense: dense);
    final gold = LootGoldCard(loot: loot, dense: dense);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: dense
          ? _gapped([
              score,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [header, const SizedBox(height: 8), list],
              ),
              gold,
            ], 14)
          : _gapped([score, header, list, gold], 12),
    );
  }
}

List<Widget> _gapped(List<Widget> children, double gap) => [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        children[i],
      ],
    ];

/// "Items 4 of 3–5" and the Reroll button.
class _ItemsHeader extends StatelessWidget {
  const _ItemsHeader({
    required this.count,
    required this.range,
    required this.onReroll,
    required this.dense,
  });

  final int count;
  final String range;
  final VoidCallback onReroll;
  final bool dense;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              // "Items 5 of 5 to 7": a dash is read as "minus".
              label: 'Items $count of ${range.replaceAll('–', ' to ')}',
              excludeSemantics: true,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: 'Items ',
                      style:
                          kitInter(dense ? 13 : 15, weight: FontWeight.w600)),
                  TextSpan(
                      text: '$count of $range',
                      style: DelveText.mono(dense ? 12 : 12.5,
                          weight: FontWeight.w500, color: DelveColors.muted)),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          DelveOutlinedButton(
            label: dense ? 'Reroll items' : 'Reroll',
            semanticLabel: 'Reroll items',
            small: dense,
            icon: const DelveIcon(DelveIcons.reroll),
            onPressed: onReroll,
          ),
        ],
      );
}

/// The LOOT SCORE card: score, the terms that add up to it, the
/// [RarityLadder], the top prize rarity and the cap note
/// (Phone-Loot.dc.html lines 32-62, Main.dc.html lines 176-200).
class LootScoreCard extends StatelessWidget {
  /// The score card for [dungeon]'s loot under [rules]; [dense] is the
  /// desktop inspector's version.
  const LootScoreCard({
    super.key,
    required this.dungeon,
    required this.rules,
    this.dense = false,
  });

  final Dungeon dungeon;
  final HouseRules rules;
  final bool dense;

  /// The design's term rows: "CR 4", "Rooms +5", "Boss +3",
  /// "No combat +1". On the phone a score with no modifier adds
  /// "Modifiers none" (Phone-Loot line 41; Main's JS leaves it out).
  static List<(String, String)> termRows(LootResult loot,
      {bool showNone = true}) {
    final rows = <(String, String)>[
      for (final t in loot.terms)
        (t.label, t.label == 'CR' ? '${t.value}' : '+${t.value}'),
    ];
    final hasModifier =
        loot.terms.any((t) => t.label != 'CR' && t.label != 'Rooms');
    if (showNone && !hasModifier) rows.add(('Modifiers', 'none'));
    return rows;
  }

  /// The note under the top prize (Main.dc.html lines 389-392; the phone
  /// adds Phone-Loot line 61's "Hatched bands are over the cap.").
  static String capNote(LootResult loot, HouseRules rules, int cr,
      {bool explainHatching = true}) {
    final cap = loot.cap;
    if (cap == null) {
      return '${rules.capRuleLabelOrOpen(cr)} has no rarity cap.';
    }
    final rule = rules.capRuleLabel(cr) ?? rules.capRuleLabelOrOpen(cr);
    final hatched = explainHatching &&
        rules.scoreLadder().any((b) => b.rarity.index > cap.index);
    final tail = hatched ? ' Hatched bands are over the cap.' : '';
    if (loot.capped) {
      return 'Score ${loot.score} lands in ${loot.scoreRarity.label}, '
          'capped to ${cap.label} ($rule limit).$tail';
    }
    return '$rule cap is ${cap.label}, not reached.$tail';
  }

  @override
  Widget build(BuildContext context) {
    final loot = dungeon.loot;
    final terms = termRows(loot, showNone: !dense);
    final termStyle =
        DelveText.mono(dense ? 12.5 : 13, color: DelveColors.onSurfaceVariant);
    final valueStyle = DelveText.mono(dense ? 12.5 : 13,
        weight: FontWeight.w600, color: DelveColors.onSurface);
    final gap = dense ? 14.0 : 12.0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DelveColors.surfaceContainer,
        borderRadius: BorderRadius.circular(
            dense ? DelveRadii.card : DelveRadii.cardLarge),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // One header node, "Loot score 17", not a header and a bare
              // number.
              Semantics(
                header: true,
                label: 'Loot score ${loot.score}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('LOOT SCORE', style: DelveText.overline()),
                    const SizedBox(height: 4),
                    Text('${loot.score}',
                        style: DelveText.mono(44, weight: FontWeight.w700)
                            .copyWith(height: 1)),
                  ],
                ),
              ),
              SizedBox(width: dense ? 18 : 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < terms.length; i++) ...[
                      if (i > 0) SizedBox(height: dense ? 4 : 5),
                      MergeSemantics(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(terms[i].$1,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: termStyle),
                            ),
                            const SizedBox(width: 8),
                            Text(terms[i].$2, style: valueStyle),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: gap),
          RarityLadder(
            score: loot.score,
            topRarity: loot.topRarity,
            cap: loot.cap,
            rules: rules,
            deadEnd: loot.deadEnd,
          ),
          SizedBox(height: gap),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: DelveColors.outline)),
            ),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text('Top prize rarity',
                        style: kitInter(dense ? 13 : 14,
                            color: DelveColors.onSurfaceVariant)),
                  ),
                  const SizedBox(width: 10),
                  loot.deadEnd
                      ? RarityTag(
                          rarity: loot.topRarity,
                          fontSize: dense ? 14 : 15,
                          label: 'None (dead end)',
                          color: DelveColors.muted,
                        )
                      : RarityTag(
                          rarity: loot.topRarity,
                          fontSize: dense ? 14 : 15,
                        ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            capNote(loot, rules, dungeon.params.cr, explainHatching: !dense),
            style: kitInter(dense ? 12 : 12.5,
                height: dense ? 1.45 : null,
                color: loot.capped ? DelveColors.primary : DelveColors.muted),
          ),
        ],
      ),
    );
  }
}

/// The GOLD card: the formula and the total in brass (Phone-Loot.dc.html
/// lines 73-79, Main.dc.html lines 212-218).
class LootGoldCard extends StatelessWidget {
  /// Gold for [loot]; [dense] is the desktop inspector's version.
  const LootGoldCard({super.key, required this.loot, this.dense = false});

  final LootResult loot;
  final bool dense;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(
              dense ? DelveRadii.card : DelveRadii.cardLarge),
          border: Border.all(color: DelveColors.outline),
        ),
        // "Gold, 1,200 gp, 6 times 8 rooms times 25": the total first, and
        // no header flag on the whole block.
        child: Semantics(
          container: true,
          label: 'Gold, ${formatGp(loot.gold)}, '
              '${loot.goldFormula.replaceAll('×', 'times')}',
          excludeSemantics: true,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('GOLD', style: DelveText.overline()),
                    const SizedBox(height: 3),
                    Text(loot.goldFormula,
                        style: DelveText.mono(dense ? 12 : 12.5,
                            color: DelveColors.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(formatGp(loot.gold),
                  maxLines: 1,
                  softWrap: false,
                  style: DelveText.mono(26,
                      weight: FontWeight.w700, color: DelveColors.primary)),
            ],
          ),
        ),
      );
}

/// One item in the loot list: gem, name, rarity and the room chip
/// (Phone-Loot.dc.html lines 68-71, Main.dc.html line 208). The top
/// prize gets a brass tint and border, a ringed gem and "· top prize".
///
/// Phone: padding 8 x 12, r12, gap 12, name 15/600, rarity 12.5, chip
/// mono 12.5 padding 3 x 8. Desktop ([dense]): padding 8 x 10, r10,
/// gap 11, name 14/600, rarity 12, chip mono 12 padding 3 x 7.
class LootItemRow extends StatelessWidget {
  /// A row for [item]. [trailingLabel] replaces the room chip with plain
  /// 12 px #8792A8 text, as the room sheet's "Loot here"
  /// (Phone-Room.dc.html line 143), which also pads 9 x 12.
  const LootItemRow({
    super.key,
    required this.item,
    this.dense = false,
    this.trailingLabel,
    this.padding,
    this.floorNumber,
  });

  final LootItem item;
  final bool dense;
  final String? trailingLabel;
  final EdgeInsets? padding;

  /// The item's floor, counted from 1: the second line then reads
  /// "Rare · Room 12 · Floor 2" and the room chip goes
  /// (Floors-Details.dc.html).
  final int? floorNumber;

  @override
  Widget build(BuildContext context) {
    final top = item.isTopPrize;
    final rarityLine = '${item.rarity.label}${top ? ' · top prize' : ''}';
    final floor = floorNumber;
    final Widget? trailing = floor != null && trailingLabel == null
        ? null
        : trailingLabel != null
            ? Text(trailingLabel!,
                style: kitInter(12, color: DelveColors.muted))
            : Container(
                padding: EdgeInsets.symmetric(
                    horizontal: dense ? 7 : 8, vertical: 3),
                decoration: BoxDecoration(
                  color: DelveColors.surfaceSunken,
                  borderRadius: BorderRadius.circular(DelveRadii.badge),
                  border: Border.all(color: DelveColors.outline),
                ),
                child: Semantics(
                  label: 'Room ${item.roomNumber}',
                  excludeSemantics: true,
                  child: Text('R${item.roomNumber}',
                      style: DelveText.mono(dense ? 12 : 12.5,
                          color: DelveColors.onSurfaceVariant)),
                ),
              );
    Widget row = MergeSemantics(
      child: Container(
        padding: padding ??
            EdgeInsets.symmetric(
                horizontal: dense ? 10 : 12,
                vertical: trailingLabel != null ? 9 : 8),
        decoration: BoxDecoration(
          color: top ? DelveColors.primaryTint : DelveColors.itemRow,
          borderRadius: BorderRadius.circular(
              dense ? DelveRadii.control : DelveRadii.controlLarge),
          border: Border.all(
              color: top ? DelveColors.primaryBorder : DelveColors.outline),
        ),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: RarityDiamond(rarity: item.rarity, ring: top),
            ),
            SizedBox(width: dense ? 11 : 12),
            Expanded(
              child: _NameAndLine(
                name: item.name,
                line: rarityLine,
                lineColor: item.rarity.color,
                dense: dense,
                lineTail: floor == null
                    ? null
                    : ' · Room ${item.roomNumber} · Floor $floor',
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing,
            ],
          ],
        ),
      ),
    );
    if (dense) {
      row = Tooltip(message: item.name, excludeFromSemantics: true, child: row);
    }
    return row;
  }
}

class _NameAndLine extends StatelessWidget {
  const _NameAndLine({
    required this.name,
    required this.line,
    required this.lineColor,
    required this.dense,
    this.nameColor = DelveColors.onSurface,
    this.lineTail,
  });

  final String name;
  final String line;
  final Color lineColor;
  final Color nameColor;
  final bool dense;

  /// Grey text after [line] on the same line (" · Room 12 · Floor 2").
  final String? lineTail;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name,
              // The dense desktop list keeps two lines (the row's
              // tooltip shows the rest); the phone shows long house-rule
              // names in full.
              maxLines: dense ? 2 : 6,
              overflow: TextOverflow.ellipsis,
              style: kitInter(dense ? 14 : 15,
                  weight: FontWeight.w600, color: nameColor)),
          const SizedBox(height: 1),
          if (lineTail == null)
            Text(line, style: kitInter(dense ? 12 : 12.5, color: lineColor))
          else
            Text.rich(
              TextSpan(children: [
                TextSpan(text: line),
                TextSpan(
                    text: lineTail,
                    style:
                        const TextStyle(color: DelveColors.onSurfaceVariant)),
              ]),
              style: kitInter(dense ? 12 : 12.5, color: lineColor),
            ),
        ],
      );
}

/// The dead end's stand-in for the removed top prize: a dashed #3A4458
/// row reading "No top prize" / "Dead end · <Rarity> slot removed" with a
/// grey gem and "—" for its room (Main.dc.html line 385).
class LootPlaceholderRow extends StatelessWidget {
  /// The placeholder for a removed top prize of [rarity].
  const LootPlaceholderRow(
      {super.key, required this.rarity, this.dense = false});

  final Rarity rarity;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final radius = dense ? DelveRadii.control : DelveRadii.controlLarge;
    return MergeSemantics(
      child: CustomPaint(
        painter:
            _DashedBorderPainter(radius: radius, color: DelveColors.handle),
        child: Padding(
          padding:
              EdgeInsets.symmetric(horizontal: dense ? 10 : 12, vertical: 8),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: RarityDiamond(
                    rarity: rarity, color: DelveColors.disabledGem),
              ),
              SizedBox(width: dense ? 11 : 12),
              Expanded(
                child: _NameAndLine(
                  name: 'No top prize',
                  nameColor: DelveColors.muted,
                  line: 'Dead end · ${rarity.label} slot removed',
                  lineColor: DelveColors.disabledGem,
                  dense: dense,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: EdgeInsets.symmetric(
                    horizontal: dense ? 7 : 8, vertical: 3),
                decoration: BoxDecoration(
                  color: DelveColors.surfaceSunken,
                  borderRadius: BorderRadius.circular(DelveRadii.badge),
                  border: Border.all(color: DelveColors.outline),
                ),
                child: ExcludeSemantics(
                  child: Text('—',
                      style: DelveText.mono(dense ? 12 : 12.5,
                          color: DelveColors.onSurfaceVariant)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 1 px dashed rounded border (CSS `border: 1px dashed`).
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.radius, required this.color});

  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(0.5), Radius.circular(radius - 0.5));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(rrect);
    for (final PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.radius != radius || old.color != color;
}

/// The loot sheet peeking under the phone map (Phone-Map.dc.html lines
/// 50-54): handle, "Loot" with "Score N · M items", and the top prize
/// card with the total gold. The whole peek is one "Open loot sheet"
/// button; dragging it up opens it too.
class LootPeek extends StatefulWidget {
  /// The peek for [dungeon]; [onOpen] opens the full loot sheet.
  const LootPeek({super.key, required this.dungeon, required this.onOpen});

  final Dungeon dungeon;
  final VoidCallback onOpen;

  @override
  State<LootPeek> createState() => _LootPeekState();
}

class _LootPeekState extends State<LootPeek> {
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    final loot = widget.dungeon.loot;
    final n = loot.items.length;
    final itemsText = '$n item${n == 1 ? '' : 's'}';
    final prize = loot.topPrize;
    final gold = formatGp(loot.gold);
    final summary = StringBuffer('Score ${loot.score}, $itemsText');
    if (prize != null) {
      summary.write(', top prize ${prize.name}, ${prize.rarity.label}, '
          'room ${prize.roomNumber}');
    }
    summary.write(', $gold');

    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: DelveColors.surfaceContainer,
        borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
        border: Border.all(
            color: prize != null
                ? DelveColors.primaryBorder
                : DelveColors.outline),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: RarityDiamond(
              rarity: prize?.rarity ?? loot.topRarity,
              ring: prize != null,
              color: prize != null ? null : DelveColors.disabledGem,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: prize != null
                ? _NameAndLine(
                    name: prize.name,
                    line: '${prize.rarity.label} · top prize · '
                        'room ${prize.roomNumber}',
                    lineColor: prize.rarity.color,
                    dense: false,
                  )
                : _NameAndLine(
                    name: 'No top prize',
                    nameColor: DelveColors.muted,
                    line: loot.deadEnd
                        ? 'Dead end · ${loot.topRarity.label} slot removed'
                        : 'No items placed',
                    lineColor: DelveColors.disabledGem,
                    dense: false,
                  ),
          ),
          const SizedBox(width: 12),
          Text(gold,
              maxLines: 1,
              softWrap: false,
              style: DelveText.mono(15,
                  weight: FontWeight.w700, color: DelveColors.primary)),
        ],
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            // "Loot" keeps its width; the summary wraps or ellipsises
            // (large text sizes).
            Text('Loot',
                softWrap: false, style: kitInter(17, weight: FontWeight.w700)),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                textAlign: TextAlign.end,
                TextSpan(
                  style:
                      DelveText.mono(13, color: DelveColors.onSurfaceVariant),
                  children: [
                    const TextSpan(text: 'Score '),
                    TextSpan(
                        text: '${loot.score}',
                        style: DelveText.mono(13,
                            weight: FontWeight.w700,
                            color: DelveColors.onSurface)),
                    TextSpan(text: ' · $itemsText'),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        card,
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onVerticalDragStart: (_) => _drag = 0,
      onVerticalDragUpdate: (d) => _drag += d.delta.dy,
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_drag < -24 || v < -300) widget.onOpen();
        _drag = 0;
      },
      child: DelveTapTarget(
        onTap: widget.onOpen,
        semanticLabel: 'Open loot sheet',
        semanticValue: summary.toString(),
        focusRadius: DelveRadii.sheet,
        builder: (context, state) => DelveSheetSurface(
          shadow: DelveShadows.peek,
          child: body,
        ),
      ),
    );
  }
}
