import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';
import 'grid_sheet.dart';

/// The phone New dungeon form (Phone-Generate.dc.html): header with Close,
/// a scrolling body of generator settings and a sticky loot preview footer
/// with the Generate dungeon button.
///
/// Edits a local draft that starts from [initial] and is thrown away when
/// [initial] changes; nothing reaches the session until [onGenerate]. The
/// house rules and the loot preview come from the [DungeonScope] session.
class NewDungeonScreen extends StatefulWidget {
  /// A form starting from [initial]. [canClose] shows the Close button,
  /// which calls [onClose]; Generate dungeon calls [onGenerate] with the
  /// draft. [onHouseRules], when given, adds the header's brass "House
  /// rules" link. [title] is the header's title ([defaultTitle] unless
  /// given; the landing's dungeon route says "Dungeon settings" for an open
  /// dungeon, Phone-Ways-Back.dc.html).
  const NewDungeonScreen({
    super.key,
    required this.initial,
    required this.canClose,
    required this.onClose,
    required this.onGenerate,
    this.onHouseRules,
    this.title = defaultTitle,
    this.onStartBlank,
    this.generateLabel = defaultGenerateLabel,
  });

  /// The Generate button's label unless another is given.
  static const defaultGenerateLabel = 'Generate dungeon';

  /// The Generate button's label on the Settings form of a custom map
  /// (hand-edited or started blank): Generate replaces it.
  static const newMapLabel = 'Generate new map';

  /// The header's title unless another is given.
  static const defaultTitle = 'New dungeon';

  /// The header's title (Inter 17/600, up to two lines).
  final String title;

  /// Settings the draft starts from: the live dungeon's.
  final DungeonParams initial;

  /// Whether a dungeon exists to go back to (shows Close).
  final bool canClose;

  /// Back to the map without generating; the draft is thrown away.
  final VoidCallback onClose;

  /// Generate dungeon, with the draft's settings.
  final ValueChanged<DungeonParams> onGenerate;

  /// The header's "House rules" link (Phone-Generate.dc.html line 23), or
  /// null for none.
  final VoidCallback? onHouseRules;

  /// "Start with a blank map" under Generate (Phone-Generate-Floors.dc.html),
  /// with the draft (its grid and floors), or null to leave it out: only a
  /// form that creates a new dungeon offers it.
  final ValueChanged<DungeonParams>? onStartBlank;

  /// The Generate button's label ([defaultGenerateLabel], or [newMapLabel]
  /// on a custom map's Settings form).
  final String generateLabel;

  /// Key of "Start with a blank map".
  static const startBlankKey = ValueKey('start-blank');

  /// Key of the scrolling body (tests scroll it).
  static const bodyKey = ValueKey('new-dungeon-body');

  /// Key of the sticky footer.
  static const footerKey = ValueKey('new-dungeon-footer');

  /// Key of the footer's loot score text.
  static const scoreKey = ValueKey('preview-score');

  @override
  State<NewDungeonScreen> createState() => _NewDungeonScreenState();
}

class _NewDungeonScreenState extends State<NewDungeonScreen> {
  late DungeonParams _draft = widget.initial;

  /// The rules the draft was last fitted to. Saving house rules (from this
  /// form's own link) can move a band without changing the session's
  /// params, so the draft is re-clamped here too.
  HouseRules? _rules;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rules = DungeonScope.of(context).rules;
    if (_rules != null && rules != _rules) {
      _draft = _draft.withSize(_draft.size, rules);
    }
    _rules = rules;
  }

  @override
  void didUpdateWidget(NewDungeonScreen old) {
    super.didUpdateWidget(old);
    if (widget.initial != old.initial) _draft = widget.initial;
  }

  /// Close discards unsaved edits, so the form shows the live settings the
  /// next time it opens.
  void _close() {
    setState(() => _draft = widget.initial);
    widget.onClose();
  }

  void _set(DungeonParams next) {
    if (next == _draft) return;
    setState(() => _draft = next);
  }

  void _openGrid() => showGridSheet(
        context,
        draft: _draft,
        // The sheet only edits the grid: apply it to the current draft.
        onChanged: (g) => _set(
            _draft.copyWith(gridWidth: g.gridWidth, gridHeight: g.gridHeight)),
      );

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    return Scaffold(
      backgroundColor: DelveColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              title: widget.title,
              canClose: widget.canClose,
              onClose: _close,
              onHouseRules: widget.onHouseRules,
            ),
            Expanded(
              child: SingleChildScrollView(
                key: NewDungeonScreen.bodyKey,
                padding: const EdgeInsets.all(16),
                child: _Settings(
                  draft: _draft,
                  rules: session.rules,
                  onChanged: _set,
                  onOpenGrid: _openGrid,
                ),
              ),
            ),
            _Footer(
              key: NewDungeonScreen.footerKey,
              draft: _draft,
              rules: session.rules,
              preview: session.generator.previewLoot(_draft),
              generateLabel: widget.generateLabel,
              onGenerate: () => widget.onGenerate(_draft),
              onStartBlank: widget.onStartBlank == null
                  ? null
                  : () => widget.onStartBlank!(_draft),
            ),
          ],
        ),
      ),
    );
  }
}

/// Phone-Generate.dc.html lines 20-24: h56, padding 0 6, gap 4, 1 px
/// #1D2534 bottom border. The CSS box is content-box, so the border adds
/// to the 56 px (57 in all), as in the map header (60 + 1).
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.canClose,
    required this.onClose,
    required this.onHouseRules,
  });

  final String title;
  final bool canClose;
  final VoidCallback onClose;
  final VoidCallback? onHouseRules;

  @override
  Widget build(BuildContext context) => Container(
        // A minimum: at large text sizes the title takes two lines.
        constraints: const BoxConstraints(minHeight: 57),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DelveColors.hairline)),
        ),
        child: LayoutBuilder(builder: (context, box) {
          final width = box.maxWidth;
          return Row(
            children: [
              if (canClose) ...[
                DelveIconButton(
                  key: const ValueKey('new-dungeon-close'),
                  icon: const DelveIcon(DelveIcons.close),
                  tooltip: 'Close',
                  size: DelveIconButtonSize.phone,
                  onPressed: onClose,
                ),
                const SizedBox(width: 4),
              ] else
                // 6 px header padding + 10 = a 16 px inset, the body's margin.
                const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              // The brass "House rules" link (line 23): 44 px high, padding
              // 0 12, 14/600, #E2A84B lightening to #F2C67D on hover.
              if (onHouseRules != null)
                // At most 40% of the header, so at large text sizes the link
                // wraps too and the title keeps room for whole words (at
                // normal size it is far narrower and sits at the right edge).
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width * 0.4),
                  child: DelveTapTarget(
                    key: const ValueKey('new-dungeon-house-rules'),
                    onTap: onHouseRules,
                    // A text link: read as a link, and it draws its own hover.
                    link: true,
                    hoverOverlay: false,
                    focusRadius: DelveRadii.controlLarge,
                    builder: (context, state) => Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      // Sized to the text (not the cap), centred vertically.
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          'House rules',
                          textAlign: TextAlign.end,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(
                                  color: state.hovered || state.pressed
                                      ? DelveColors.primaryHover
                                      : DelveColors.primary),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      );
}

/// A section heading: Inter 14/600 (theme titleSmall), announced as a
/// header.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

/// Phone-Generate.dc.html lines 25-74: sections 18 apart, heading + 8 +
/// control.
class _Settings extends StatelessWidget {
  const _Settings({
    required this.draft,
    required this.rules,
    required this.onChanged,
    required this.onOpenGrid,
  });

  final DungeonParams draft;
  final HouseRules rules;
  final ValueChanged<DungeonParams> onChanged;
  final VoidCallback onOpenGrid;

  @override
  Widget build(BuildContext context) {
    final p = draft;
    final band = rules.band(p.size);
    final noCombat = p.noCombatApplies;
    final canNoCombat = p.danger.allowsNoCombat;
    final gold = rules.deadEndGoldMultiplier == 2
        ? 'double gold'
        : 'gold ×${rules.deadEndGoldMultiplier}';
    final floors = p.floors;
    final many = floors > 1;
    const gap = SizedBox(height: 18);
    const titleGap = SizedBox(height: 8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Size (lines 26-36).
        const _Heading('Size'),
        titleGap,
        SizePicker(
          selected: p.size,
          rules: rules,
          onChanged: (s) => onChanged(p.withSize(s, rules)),
        ),
        titleGap,
        Text(
          '${p.size.label} · ${band.roomsLabel} rooms · '
          '${band.itemsLabel} items${many ? ' per floor' : ''}',
          key: const ValueKey('size-caption'),
          semanticsLabel:
              '${sizeCaptionSpoken(p.size, band)}${many ? ' per floor' : ''}',
          style: DelveText.mono(12.5, color: DelveColors.onSurfaceVariant),
        ),
        gap,
        // Challenge rating and Floors side by side, then Rooms on its own
        // row (Phone-Generate-Floors.dc.html); the phone Rooms stepper has
        // no dice.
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
                    p.cr > 1 ? () => onChanged(p.copyWith(cr: p.cr - 1)) : null,
                onIncrement: p.cr < 30
                    ? () => onChanged(p.copyWith(cr: p.cr + 1))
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
                    ? () => onChanged(p.copyWith(floors: floors - 1))
                    : null,
                onIncrement: floors < DungeonParams.maxFloors
                    ? () => onChanged(p.copyWith(floors: floors + 1))
                    : null,
              ),
            ),
          ],
        ),
        gap,
        DelveStepper(
          key: const ValueKey('stepper-rooms'),
          label: many ? 'Rooms per floor' : 'Rooms',
          value: p.rooms,
          decrementLabel: many ? 'Fewer rooms per floor' : 'Fewer rooms',
          incrementLabel: many ? 'More rooms per floor' : 'More rooms',
          onDecrement: p.rooms > band.minRooms
              ? () => onChanged(p.copyWith(rooms: p.rooms - 1))
              : null,
          onIncrement: p.rooms < band.stepperMaxRooms
              ? () => onChanged(p.copyWith(rooms: p.rooms + 1))
              : null,
          // Flexible, so at large text the caption wraps rather than
          // squeezing "Rooms per floor" down to "Rooms / per…".
          labelAction: many
              ? Flexible(
                  child: Text(
                    '${p.rooms * floors} rooms in all',
                    key: const ValueKey('rooms-total'),
                    textAlign: TextAlign.end,
                    style: DelveText.mono(12.5,
                        color: DelveColors.onSurfaceVariant),
                  ),
                )
              : null,
        ),
        gap,
        // Danger (lines 55-65).
        const _Heading('Danger'),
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
                height: 40,
                onTap: () => onChanged(p.copyWith(danger: danger)),
              ),
          ],
        ),
        titleGap,
        Text(
          p.danger.blurb,
          key: const ValueKey('danger-blurb'),
          style: const TextStyle(
              fontSize: 13, height: 1.45, color: DelveColors.onSurfaceVariant),
        ),
        gap,
        // Modifiers (lines 66-73).
        const _Heading('Modifiers'),
        titleGap,
        ModifierGroup(children: [
          ModifierRow(
            key: const ValueKey('modifier-boss'),
            title: 'Boss in ending room',
            note: noCombat
                ? 'Off while No combat is on'
                : '+${rules.bossBonus} loot score',
            value: p.bossApplies,
            onChanged: noCombat ? null : (v) => onChanged(p.copyWith(boss: v)),
          ),
          ModifierRow(
            key: const ValueKey('modifier-no-combat'),
            title: 'No combat',
            note: canNoCombat
                ? '+${rules.noCombatBonus} loot score'
                : '+${rules.noCombatBonus} · Puzzle or Traps only',
            value: noCombat,
            onChanged:
                canNoCombat ? (v) => onChanged(p.copyWith(noCombat: v)) : null,
          ),
          ModifierRow(
            key: const ValueKey('modifier-dead-end'),
            title: 'Dead end',
            note: 'No top prize, $gold',
            value: p.deadEnd,
            onChanged: (v) => onChanged(p.copyWith(deadEnd: v)),
          ),
        ]),
        gap,
        // Grid (line 74): a row with no section heading, opening the sheet.
        NavRow(
          key: const ValueKey('grid-row'),
          title: 'Grid',
          subtitle: '${p.gridWidth} × ${p.gridHeight} squares · '
              '${p.gridWidth * 5} × ${p.gridHeight * 5} ft',
          onTap: onOpenGrid,
        ),
        // Warn here too, so a crowded grid shows before Generate, not only
        // inside the Grid sheet.
        if (gridMayCrowd(p)) ...[
          const SizedBox(height: 8),
          DangerCallout(
            key: const ValueKey('grid-row-callout'),
            message: '${p.rooms} rooms may not all fit on a '
                '${p.gridWidth}×${p.gridHeight} grid.',
          ),
        ],
      ],
    );
  }
}

/// Phone-Generate.dc.html lines 76-85: #10151F, 1 px #1D2534 top border,
/// padding 12 16 18 (plus the home indicator), gap 12; loot preview row
/// over the Generate dungeon button.
class _Footer extends StatelessWidget {
  const _Footer({
    super.key,
    required this.draft,
    required this.rules,
    required this.preview,
    required this.onGenerate,
    required this.generateLabel,
    this.onStartBlank,
  });

  final DungeonParams draft;
  final HouseRules rules;
  final LootResult preview;
  final VoidCallback onGenerate;
  final String generateLabel;
  final VoidCallback? onStartBlank;

  @override
  Widget build(BuildContext context) {
    final band = rules.band(draft.size);
    final dead = preview.deadEnd;
    // Each floor rolls the size's items; a dead end drops the one top
    // prize.
    final floors = draft.floors;
    final lo = band.minItems * floors - (dead ? 1 : 0);
    final hi = band.maxItems * floors - (dead ? 1 : 0);
    final items = lo == hi ? '$lo items' : '$lo–$hi items';
    final top = preview.topRarity;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final scoreSemantics = 'Loot preview: score ${preview.score}, '
        '${dead ? 'no top prize' : top.label}, $items, '
        '${formatGp(preview.gold)}';

    return Container(
      // Phone-Generate-Floors.dc.html: 8 below the blank-map link.
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, (onStartBlank == null ? 18 : 8) + bottom),
      decoration: const BoxDecoration(
        color: DelveColors.bar,
        border: Border(top: BorderSide(color: DelveColors.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              label: scoreSemantics,
              liveRegion: true,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('LOOT PREVIEW',
                              style: DelveText.overline(letterSpacing: 1.2)),
                          const SizedBox(height: 3),
                          // A Wrap, so at large text sizes the rarity
                          // drops under the score instead of shrinking to
                          // nothing.
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('${preview.score}',
                                  key: NewDungeonScreen.scoreKey,
                                  style: DelveText.mono(20,
                                      weight: FontWeight.w700)),
                              const SizedBox(width: 8),
                              Text('score',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall!
                                      .copyWith(
                                          fontWeight: FontWeight.w500,
                                          color: DelveColors.onSurfaceVariant)),
                              // gap 8 + the gem's 4 px left margin.
                              const SizedBox(width: 12),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  RarityDiamond(
                                    rarity: top,
                                    size: 8,
                                    color:
                                        dead ? DelveColors.disabledGem : null,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      dead ? 'No top prize' : top.label,
                                      key: const ValueKey('preview-rarity'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(
                                              color: dead
                                                  ? DelveColors.muted
                                                  : top.color),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(items,
                            key: const ValueKey('preview-items'),
                            style: DelveText.mono(13,
                                color: DelveColors.onSurfaceVariant)),
                        const SizedBox(height: 3),
                        Text(formatGp(preview.gold),
                            key: const ValueKey('preview-gold'),
                            style: DelveText.mono(13,
                                weight: FontWeight.w700,
                                color: DelveColors.primary)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DelvePrimaryButton(
            key: const ValueKey('generate-dungeon'),
            label: generateLabel,
            icon: const DelveIcon(DelveIcons.dice),
            onPressed: onGenerate,
          ),
          if (onStartBlank != null) ...[
            const SizedBox(height: 2),
            // A 44 px brass text button with the blank-map square.
            DelveTapTarget(
              key: NewDungeonScreen.startBlankKey,
              onTap: onStartBlank,
              focusRadius: DelveRadii.controlLarge,
              builder: (context, state) => Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    DelveIcon(DelveIcons.blankMap,
                        size: 18,
                        color: state.hovered || state.pressed
                            ? DelveColors.primaryHover
                            : DelveColors.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Start with a blank map',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontSize: 14.5,
                            color: state.hovered || state.pressed
                                ? DelveColors.primaryHover
                                : DelveColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
