import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/shell.dart' show usesPhoneLayout;
import 'rules_widgets.dart';

/// The modifier combinations the "Check a dungeon" Modifiers menu offers.
enum CheckModifiers {
  /// No modifier.
  none('None'),

  /// Boss in the ending room.
  boss('Boss'),

  /// Puzzle or trap dungeon, no combat.
  noCombat('No combat'),

  /// Dead end.
  deadEnd('Dead end'),

  /// Boss and dead end.
  bossDeadEnd('Boss, dead end'),

  /// No combat and dead end.
  noCombatDeadEnd('No combat, dead end');

  const CheckModifiers(this.label);

  /// Menu text.
  final String label;

  /// The combination [p] counts (as the generator counts it:
  /// [DungeonParams.bossApplies], [DungeonParams.noCombatApplies]).
  static CheckModifiers of(DungeonParams p) {
    if (p.noCombatApplies) return p.deadEnd ? noCombatDeadEnd : noCombat;
    if (p.bossApplies) return p.deadEnd ? bossDeadEnd : boss;
    return p.deadEnd ? deadEnd : none;
  }

  /// [p] with this combination. No combat needs a puzzle or trap dungeon,
  /// so on any other danger it switches the danger to Puzzle.
  DungeonParams applyTo(DungeonParams p) {
    final noCombat = this == CheckModifiers.noCombat ||
        this == CheckModifiers.noCombatDeadEnd;
    final boss =
        this == CheckModifiers.boss || this == CheckModifiers.bossDeadEnd;
    final deadEnd = this == CheckModifiers.deadEnd ||
        this == CheckModifiers.bossDeadEnd ||
        this == CheckModifiers.noCombatDeadEnd;
    return p.copyWith(
      boss: boss,
      noCombat: noCombat,
      deadEnd: deadEnd,
      danger: noCombat && !p.danger.allowsNoCombat ? Danger.puzzle : null,
    );
  }
}

/// The "Check a dungeon" aside (Rules.dc.html lines 150-162): padding 18,
/// r16, #131924, a rgba(226,168,75,0.35) border, gap 16. CR, Rooms and a
/// Floors stepper (Floors-Details.dc.html; Rooms reads "Rooms per floor"
/// above one floor), then Size and Modifiers (12 px #8792A8 labels over
/// 38 px `.fld` boxes, gap 10); the five [explainLoot] steps for [rules]
/// and [params] as a numbered list (gap 14; rooms and gold count every
/// floor); and "Generate with these rules", which carries the floors.
class CheckDungeonPanel extends StatelessWidget {
  /// The panel for [params] under [rules]. [onGenerate] null disables the
  /// button (the rules are not valid).
  const CheckDungeonPanel({
    super.key,
    required this.rules,
    required this.params,
    required this.onChanged,
    required this.onGenerate,
  });

  /// The draft rules.
  final HouseRules rules;

  /// The setup being checked.
  final DungeonParams params;

  /// Called with a changed setup.
  final ValueChanged<DungeonParams> onChanged;

  /// "Generate with these rules".
  final VoidCallback? onGenerate;

  /// The steps for [rules] and [params], or none when the rules being
  /// typed can't be explained yet.
  static List<ExplainStep> steps(HouseRules rules, DungeonParams params) {
    try {
      return explainLoot(rules, params);
    } catch (e) {
      debugPrint('explainLoot failed on draft rules: $e');
      return const [];
    }
  }

  /// The steps' bold results in one line: "Result: Loot score 9, Rarity
  /// band Rare, Cap Rare, Gold 1,200 gp".
  static String resultSummary(List<ExplainStep> steps) {
    final parts = [
      for (final s in steps)
        if (s.parts.any((p) => p.strong))
          '${s.title} ${s.parts.where((p) => p.strong).map((p) => p.text).join(' ')}',
    ];
    return parts.isEmpty ? '' : 'Result: ${parts.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final band = rules.sizes[params.size];
    final steps = CheckDungeonPanel.steps(rules, params);
    final floors = params.floors;
    final roomsLabel = floors > 1 ? 'Rooms per floor' : 'Rooms';
    final phone = usesPhoneLayout(MediaQuery.sizeOf(context));
    // Floors-Details.dc.html: 30 x 38 buttons around a mono 13 value; 26
    // wide on desktop, where the card is narrower than the artboard's 420,
    // so the value keeps some room. 44 x 44 on a phone.
    final floorsStepper = DelveCompactStepper(
      key: const ValueKey('check-floors'),
      label: 'Floors',
      buttonWidth: phone ? 44 : 26,
      valueText: '$floors',
      increasedValue: '${floors + 1}',
      decreasedValue: '${floors - 1}',
      decrementLabel: 'Fewer floors',
      incrementLabel: 'More floors',
      height: phone ? 44 : 38,
      buttonColor: DelveColors.surfaceContainer,
      valueStyle: DelveText.mono(13),
      valueBorder: DelveColors.outlineStrong,
      valueRadius: DelveRadii.toggleDesktop,
      onDecrement: floors > 1
          ? () => onChanged(params.copyWith(floors: floors - 1))
          : null,
      onIncrement: floors < DungeonParams.maxFloors
          ? () => onChanged(params.copyWith(floors: floors + 1))
          : null,
    );
    // The card's header names it; a container label would read the title
    // twice.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: RulesCard(
        title: 'Check a dungeon',
        description: 'Runs the rules above on one setup.',
        gap: 16,
        borderColor: kRulesAsideBorder,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _Labelled(
                      label: 'CR',
                      child: CheckNumberField(
                        key: const ValueKey('check-cr'),
                        value: params.cr,
                        min: 1,
                        max: 30,
                        semanticLabel: 'CR',
                        onChanged: (v) => onChanged(params.copyWith(cr: v)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Labelled(
                      label: roomsLabel,
                      child: CheckNumberField(
                        key: const ValueKey('check-rooms'),
                        value: params.rooms,
                        min: band?.minRooms ?? 1,
                        max: band?.stepperMaxRooms ?? HouseRules.maxRoomsLimit,
                        semanticLabel: roomsLabel,
                        onChanged: (v) => onChanged(params.copyWith(rooms: v)),
                      ),
                    ),
                  ),
                  if (!phone) ...[
                    const SizedBox(width: 10),
                    Expanded(child: floorsStepper),
                  ],
                ],
              ),
              // On a phone the Floors stepper takes its own row, so its
              // buttons can be full 44 x 44 touch targets.
              if (phone) ...[
                const SizedBox(height: 10),
                floorsStepper,
              ],
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _Labelled(
                      label: 'Size',
                      child: _CheckMenu<DungeonSize>(
                        key: const ValueKey('check-size'),
                        name: 'Size',
                        selected: params.size,
                        options: [
                          for (final s in DungeonSize.values)
                            RulesMenuOption(s, s.label),
                        ],
                        onSelected: (s) => onChanged(params.withSize(s, rules)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Labelled(
                      label: 'Modifiers',
                      child: _CheckMenu<CheckModifiers>(
                        key: const ValueKey('check-modifiers'),
                        name: 'Modifiers',
                        selected: CheckModifiers.of(params),
                        options: [
                          for (final m in CheckModifiers.values)
                            RulesMenuOption(m, m.label),
                        ],
                        onSelected: (m) => onChanged(m.applyTo(params)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          // A live region whose own label is the short result, so an edit
          // above reads "Result: loot score 9, …" (Android only reads a
          // live region whose label changes), not all five steps.
          Semantics(
            liveRegion: true,
            container: true,
            explicitChildNodes: true,
            label: CheckDungeonPanel.resultSummary(steps),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0) const SizedBox(height: 14),
                  _Step(number: i + 1, step: steps[i]),
                ],
              ],
            ),
          ),
          RulesBrassButton(
            key: const ValueKey('generate-with-rules'),
            label: 'Generate with these rules',
            onPressed: onGenerate,
          ),
        ],
      ),
    );
  }
}

/// A 12 px #8792A8 label over its control, gap 4 (Rules.dc.html line 153).
class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(label, style: rulesInter(12, color: DelveColors.muted)),
          ),
          const SizedBox(height: 4),
          child,
        ],
      );
}

/// A 38 px `.fld` box (Rules.dc.html line 153): r7, #0F141D with a #2E3950
/// border, mono 13 centred, digits only. Values in [min]..[max] apply as
/// typed; anything else reverts when focus leaves.
class CheckNumberField extends StatefulWidget {
  /// A field showing [value], read as [semanticLabel].
  const CheckNumberField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.semanticLabel,
  });

  /// The number shown.
  final int value;

  /// Called with each in-range number typed.
  final ValueChanged<int> onChanged;

  /// Smallest number that applies.
  final int min;

  /// Largest number that applies.
  final int max;

  /// The accessible name.
  final String semanticLabel;

  @override
  State<CheckNumberField> createState() => _CheckNumberFieldState();
}

class _CheckNumberFieldState extends State<CheckNumberField> {
  late final _controller = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode(debugLabel: 'Check a dungeon field');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(CheckNumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value &&
        int.tryParse(_controller.text) != widget.value) {
      _controller.text = '${widget.value}';
    }
  }

  void _onFocus() {
    if (!_focus.hasFocus) {
      final v = int.tryParse(_controller.text);
      if (v == null || v < widget.min || v > widget.max) {
        _controller.text = '${widget.value}';
      }
    }
    setState(() {});
  }

  void _onText(String text) {
    final v = int.tryParse(text);
    if (v != null && v >= widget.min && v <= widget.max && v != widget.value) {
      widget.onChanged(v);
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DelveFocusRing(
        focused: _focus.hasFocus,
        radius: DelveRadii.toggleDesktop,
        child: Container(
          // 38 px, grown with the text size so the digits are never cut.
          height: math.max(
              38.0, MediaQuery.textScalerOf(context).scale(13) * 1.32 + 6),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DelveColors.surfaceSunken,
            borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
            border: Border.all(color: DelveColors.outlineStrong),
          ),
          child: MergeSemantics(
            child: Semantics(
              label: widget.semanticLabel,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                decoration: null,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                maxLines: 1,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                cursorColor: DelveColors.primary,
                style: DelveText.mono(13),
                onChanged: _onText,
                onSubmitted: (_) => _focus.unfocus(),
              ),
            ),
          ),
        ),
      );
}

/// A menu in the aside's 38 px `.fld` look: the value centred in mono 13,
/// a 12 px #8792A8 chevron at the right. Read as "<name>: <value>".
class _CheckMenu<T> extends StatelessWidget {
  const _CheckMenu({
    super.key,
    required this.name,
    required this.selected,
    required this.options,
    required this.onSelected,
  });

  final String name;
  final T selected;
  final List<RulesMenuOption<T>> options;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final label = options.firstWhere((o) => o.value == selected).label;
    return RulesMenuButton<T>(
      selected: selected,
      options: options,
      semanticLabel: '$name: $label',
      optionKeyPrefix: 'check-${name.toLowerCase()}-option',
      onSelected: onSelected,
      buttonBuilder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: state.hovered
              ? DelveColors.surfaceContainer
              : DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DelveText.mono(13)),
            ),
            const Positioned(
              right: 4,
              child: DelveIcon(DelveIcons.chevronDown,
                  size: 12, color: DelveColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// One numbered step (Rules.dc.html line 158): a 26 px #232C3D circle with
/// the mono 12/700 number, gap 12, then the 13/600 title over the 13/1.45
/// #A3ADBF text (gap 2, 3 px down). Strong parts are bold: a rarity in its
/// colour, gold in brass, anything else #E8ECF3.
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.step});

  final int number;
  final ExplainStep step;

  static Color _strongColor(String text) {
    for (final r in Rarity.values) {
      if (r.label == text) return r.color;
    }
    if (text.endsWith(' gp')) return DelveColors.primary;
    return DelveColors.onSurface;
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 26 px, grown with the text size so the number is never cut.
            Container(
              width: MediaQuery.textScalerOf(context).scale(26).clamp(26, 40),
              height: MediaQuery.textScalerOf(context).scale(26).clamp(26, 40),
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: DelveColors.outline,
                shape: BoxShape.circle,
              ),
              child: Text('$number',
                  style: DelveText.mono(12, weight: FontWeight.w700)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(step.title,
                        style: rulesInter(13, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text.rich(
                      key: ValueKey('check-step-$number'),
                      TextSpan(children: [
                        for (final p in step.parts)
                          TextSpan(
                            text: p.text,
                            style: p.strong
                                ? rulesInter(13,
                                    height: 1.45,
                                    weight: FontWeight.w700,
                                    color: _strongColor(p.text))
                                : null,
                          ),
                      ]),
                      style: rulesInter(13,
                          height: 1.45, color: DelveColors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}
