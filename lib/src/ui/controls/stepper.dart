import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// A labelled number stepper: [−] value [+] (Challenge rating and Rooms in
/// Phone-Generate.dc.html lines 38-53 and Main.dc.html lines 61-76).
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
    // One line: the desktop label row is a fixed 24 px, and two steppers
    // share 264 px there, so large text sizes would wrap and clip.
    final labelText = Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: kitInter(desktop ? 13 : 14, weight: FontWeight.w600),
    );
    Widget labelRow = Row(
      children: [
        Expanded(child: labelText),
        if (labelAction != null) labelAction!,
      ],
    );
    if (desktop) labelRow = SizedBox(height: 24, child: labelRow);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        labelRow,
        SizedBox(height: desktop ? 6 : 8),
        Row(
          children: [
            _StepButton(
              icon: DelveIcons.minus,
              label: decrementLabel,
              onTap: onDecrement,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                container: true,
                label: label,
                value: '$value',
                liveRegion: true,
                child: ExcludeSemantics(
                  child: Container(
                    height: d.stepperValueHeight,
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
            const SizedBox(width: 4),
            _StepButton(
              icon: DelveIcons.plus,
              label: incrementLabel,
              onTap: onIncrement,
            ),
          ],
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
          height: d.stepperButton.height,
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
