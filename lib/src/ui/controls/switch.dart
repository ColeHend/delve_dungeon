import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// The modifier switch: a pill track with a round knob
/// (Phone-Generate.dc.html lines 69-71, Main.dc.html line 91).
///
/// Off: #2E3950 track, #A3ADBF knob. On: brass track, #1B1408 knob. Size
/// from [DelveDensity.switchSize] / [DelveDensity.switchKnob] with the knob
/// centred vertically (inset 3 on phone, 2 on desktop). Animates between
/// states. Disabled (null [onChanged]) at opacity .45.
class DelveSwitch extends StatelessWidget {
  /// An interactive switch. [semanticLabel] names it for screen readers.
  const DelveSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return delveDisabledFade(
      enabled: enabled,
      child: DelveTapTarget(
        onTap: enabled ? () => onChanged!(!value) : null,
        button: false,
        toggled: value,
        semanticLabel: semanticLabel ?? '',
        focusRadius: DelveDensity.of(context).switchSize.height / 2,
        builder: (context, state) => DelveSwitchTrack(value: value),
      ),
    );
  }
}

/// The non-interactive drawing of a [DelveSwitch], for rows that handle the
/// toggle themselves ([ModifierRow]).
class DelveSwitchTrack extends StatelessWidget {
  /// Draws the track and knob for [value] at the density's size.
  const DelveSwitchTrack({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final size = d.switchSize;
    final knob = d.switchKnob;
    final inset = (size.height - knob) / 2;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: value ? DelveColors.primary : DelveColors.outlineStrong,
        borderRadius: BorderRadius.circular(DelveRadii.pill),
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            top: inset,
            left: value ? size.width - inset - knob : inset,
            width: knob,
            height: knob,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value
                    ? DelveColors.onPrimary
                    : DelveColors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One modifier (Boss in ending room, No combat, Dead end) whose whole row
/// toggles.
///
/// card = true is the desktop card (Main.dc.html line 91): padding 9 x 12,
/// r10, #232C3D border on #182030, gap 10, title Inter 500 14, note 12
/// #8792A8, mono 12/600 effect badge that turns brass when on.
///
/// card = false is a row for [ModifierGroup] (Phone-Generate.dc.html lines
/// 69-71): min height 56, padding 8 x 14, gap 12, title 15/500, note 12.5.
///
/// Disabled (null [onChanged]) rows sit at opacity .45.
class ModifierRow extends StatelessWidget {
  /// A row titled [title] over [note], optionally showing [effect] ("+3").
  const ModifierRow({
    super.key,
    required this.title,
    required this.note,
    this.effect,
    required this.value,
    this.onChanged,
    this.card = false,
    this.semanticEffect,
  });

  final String title;
  final String note;
  final String? effect;

  /// [effect] in words for screen readers ("+3 loot score", "gold times
  /// 2"); defaults to [effect].
  final String? semanticEffect;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return delveDisabledFade(
      enabled: enabled,
      child: DelveTapTarget(
        onTap: enabled ? () => onChanged!(!value) : null,
        button: false,
        toggled: value,
        semanticLabel: title,
        semanticHint: note,
        semanticValue: semanticEffect ?? effect,
        focusRadius: card ? DelveRadii.control : DelveRadii.controlLarge,
        builder: (context, state) => card ? _card() : _row(),
      ),
    );
  }

  Widget _texts({required double titleSize, required double noteSize}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: kitInter(titleSize, weight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(note, style: kitInter(noteSize, color: DelveColors.muted)),
        ],
      );

  Widget _card() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(DelveRadii.control),
          border: Border.all(color: DelveColors.outline),
        ),
        child: Row(
          children: [
            Expanded(child: _texts(titleSize: 14, noteSize: 12)),
            if (effect != null) ...[
              const SizedBox(width: 10),
              Text(
                effect!,
                style: DelveText.mono(12,
                    weight: FontWeight.w600,
                    color: value ? DelveColors.primary : DelveColors.muted),
              ),
            ],
            const SizedBox(width: 10),
            DelveSwitchTrack(value: value),
          ],
        ),
      );

  Widget _row() => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Expanded(child: _texts(titleSize: 15, noteSize: 12.5)),
              if (effect != null) ...[
                const SizedBox(width: 12),
                Text(
                  effect!,
                  style: DelveText.mono(12.5,
                      weight: FontWeight.w600,
                      color: value ? DelveColors.primary : DelveColors.muted),
                ),
              ],
              const SizedBox(width: 12),
              DelveSwitchTrack(value: value),
            ],
          ),
        ),
      );
}

/// The phone's grouped modifier card: r14, #131924, #232C3D border, 1 px
/// #232C3D dividers between rows (Phone-Generate.dc.html line 68).
class ModifierGroup extends StatelessWidget {
  /// Stacks [children] (usually [ModifierRow]s) with dividers.
  const ModifierGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(const SizedBox(
          height: 1,
          child: ColoredBox(color: DelveColors.outline),
        ));
      }
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: DelveColors.surface,
        borderRadius: BorderRadius.circular(DelveRadii.card),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: items,
      ),
    );
  }
}
