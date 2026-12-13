import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'announce.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// A labelled number stepper: [−] value [+] (Challenge rating and Rooms in
/// Phone-Generate.dc.html lines 38-53 and Main.dc.html lines 61-76).
///
/// The heights are minimums, so large text sizes grow the value box (and
/// the buttons with it) instead of clipping the number.
///
/// Phone: label 14/600, gap 8; 44 x 48 r12 buttons, 48 px r12 #131924 value
/// box, 16 px icons. Desktop: a 24 px label row at 13/600, gap 6; 34 x 40
/// r10 buttons, 40 px r10 #0F141D value box, 15 px icons. Buttons have a
/// #2E3950 border on #182030; the value is mono 24/700. A button with a
/// null callback is disabled and drawn at opacity .45.
class DelveStepper extends StatelessWidget {
  /// [decrementLabel] / [incrementLabel] are the buttons' accessible names
  /// ("Lower challenge rating" / "Raise challenge rating", "Fewer rooms" /
  /// "More rooms"). [labelAction] sits at the right end of the label row
  /// (the Rooms dice, [DelveDiceButton]).
  const DelveStepper({
    super.key,
    required this.label,
    required this.value,
    this.onDecrement,
    this.onIncrement,
    required this.decrementLabel,
    required this.incrementLabel,
    this.labelAction,
  });

  final String label;
  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final String decrementLabel;
  final String incrementLabel;
  final Widget? labelAction;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final desktop = d.isDesktop;
    // Read once, on the value node below; wraps to a second line at large
    // text sizes rather than losing letters.
    final labelText = ExcludeSemantics(
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: kitInter(desktop ? 13 : 14, weight: FontWeight.w600),
      ),
    );
    Widget labelRow = Row(
      children: [
        Expanded(child: labelText),
        if (labelAction != null) labelAction!,
      ],
    );
    if (desktop) {
      labelRow = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: labelRow,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        labelRow,
        SizedBox(height: desktop ? 6 : 8),
        // The value box grows with the text size; the buttons match it.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepButton(
                icon: DelveIcons.minus,
                label: decrementLabel,
                onTap: onDecrement,
              ),
              const SizedBox(width: 4),
              Expanded(
                // "Rooms 6" is spoken after each change: Android reads a
                // live region only when its label changes, and this label
                // stays "Rooms".
                child: DelveAnnounceOnChange(
                  message: '$label $value',
                  child: Semantics(
                    container: true,
                    label: label,
                    value: '$value',
                    increasedValue: onIncrement == null ? null : '${value + 1}',
                    decreasedValue: onDecrement == null ? null : '${value - 1}',
                    onIncrease: onIncrement,
                    onDecrease: onDecrement,
                    child: ExcludeSemantics(
                      child: Container(
                        constraints:
                            BoxConstraints(minHeight: d.stepperValueHeight),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: desktop
                              ? DelveColors.surfaceSunken
                              : DelveColors.surface,
                          borderRadius: BorderRadius.circular(d.controlRadius),
                          border: Border.all(color: DelveColors.outline),
                        ),
                        child: Text(
                          '$value',
                          maxLines: 1,
                          style: DelveText.mono(24, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _StepButton(
                icon: DelveIcons.plus,
                label: incrementLabel,
                onTap: onIncrement,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final DelveIcons icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    return delveDisabledFade(
      enabled: onTap != null,
      child: DelveTapTarget(
        onTap: onTap,
        semanticLabel: label,
        focusRadius: d.controlRadius,
        builder: (context, state) => Container(
          width: d.stepperButton.width,
          constraints: BoxConstraints(minHeight: d.stepperButton.height),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DelveColors.surfaceContainer,
            borderRadius: BorderRadius.circular(d.controlRadius),
            border: Border.all(color: DelveColors.outlineStrong),
          ),
          child: DelveIcon(icon,
              size: d.isDesktop ? 15 : 16, color: DelveColors.onSurface),
        ),
      ),
    );
  }
}

/// A small labelled stepper: a 12 px #8792A8 label over [−] value [+]
/// (Main-Floors.dc.html's room edit card: 30 x 32 r8 buttons on #1B2332,
/// a mono 15/700 value on #0F141D; Floors-Details.dc.html's Check a
/// dungeon Floors field: 30 x 38 buttons on #182030, a mono 13 value).
///
/// [valueText] is what the box shows ("K" for a map column); [semanticValue]
/// is read in its place (defaults to [valueText]). The icons default to
/// minus and plus. The heights are minimums. A button with a null
/// callback is disabled and drawn at opacity .45.
class DelveCompactStepper extends StatelessWidget {
  /// A stepper labelled [label] showing [valueText].
  const DelveCompactStepper({
    super.key,
    required this.label,
    this.semanticLabel,
    required this.valueText,
    this.semanticValue,
    this.onDecrement,
    this.onIncrement,
    required this.decrementLabel,
    required this.incrementLabel,
    this.decrementIcon = DelveIcons.minus,
    this.incrementIcon = DelveIcons.plus,
    this.height = 32,
    this.buttonWidth = 30,
    this.buttonColor = DelveColors.controlRaised,
    this.valueStyle,
    this.valueBorder = DelveColors.outline,
    this.valueRadius = DelveRadii.small,
    this.showLabel = true,
    this.increasedValue,
    this.decreasedValue,
    this.announceChanges = true,
  });

  final String label;

  /// Whether a change of the value is read out ("Column K"). Off where the
  /// change is read out elsewhere, whatever made it (a room's position and
  /// size, which keyboard nudges and map drags change too).
  final bool announceChanges;

  /// The name read out, when it must differ from the visible [label] (two
  /// "Width (squares)" fields on one screen).
  final String? semanticLabel;
  final String valueText;
  final String? semanticValue;

  /// The value read after an increase, when it can be. With it (and
  /// [decreasedValue]) the value node is adjustable, as [DelveStepper]'s.
  final String? increasedValue;

  /// The value read after a decrease.
  final String? decreasedValue;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final String decrementLabel;
  final String incrementLabel;
  final DelveIcons decrementIcon;
  final DelveIcons incrementIcon;

  /// Height of the buttons and the value box.
  final double height;

  /// Width of each button (30 in the artboards; narrower where three
  /// fields share a narrow card).
  final double buttonWidth;

  /// Fill of the two buttons.
  final Color buttonColor;

  /// Style of the value; mono 15/700 by default.
  final TextStyle? valueStyle;

  /// Border of the value box.
  final Color valueBorder;

  /// Corner radius of the value box.
  final double valueRadius;

  /// Whether the visible label is drawn above (it, or [semanticLabel], is
  /// always the name read out).
  final bool showLabel;

  Widget _button(DelveIcons icon, String name, VoidCallback? onTap) =>
      delveDisabledFade(
        enabled: onTap != null,
        child: DelveTapTarget(
          onTap: onTap,
          semanticLabel: name,
          focusRadius: DelveRadii.small,
          builder: (context, state) => Container(
            width: buttonWidth,
            constraints: BoxConstraints(minHeight: height),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: buttonColor,
              borderRadius: BorderRadius.circular(DelveRadii.small),
              border: Border.all(color: DelveColors.outlineStrong),
            ),
            child: DelveIcon(icon, size: 14, color: DelveColors.onSurface),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final spoken = semanticValue ?? valueText;
    final name = semanticLabel ?? label;
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _button(decrementIcon, decrementLabel, onDecrement),
          const SizedBox(width: 4),
          Expanded(
            child: DelveAnnounceOnChange(
              message: announceChanges ? '$name $spoken' : null,
              child: Semantics(
                container: true,
                label: name,
                value: spoken,
                increasedValue: onIncrement == null ? null : increasedValue,
                decreasedValue: onDecrement == null ? null : decreasedValue,
                onIncrease: increasedValue == null ? null : onIncrement,
                onDecrease: decreasedValue == null ? null : onDecrement,
                child: ExcludeSemantics(
                  child: Container(
                    constraints: BoxConstraints(minHeight: height),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: DelveColors.surfaceSunken,
                      borderRadius: BorderRadius.circular(valueRadius),
                      border: Border.all(color: valueBorder),
                    ),
                    child: Text(
                      valueText,
                      maxLines: 1,
                      style: valueStyle ??
                          DelveText.mono(15, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _button(incrementIcon, incrementLabel, onIncrement),
        ],
      ),
    );
    if (!showLabel) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: kitInter(12, color: DelveColors.muted)),
        ),
        const SizedBox(height: 4),
        row,
      ],
    );
  }
}
