import 'package:flutter/material.dart';

import '../../core/house_rules.dart';
import '../../core/models.dart';
import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// The five-cell dungeon size picker (S M L H G) with each size's room
/// range underneath (Phone-Generate.dc.html lines 28-34, Main.dc.html
/// lines 53-57).
///
/// Phone: track #131924 r14, padding 3, gap 3, 48 px r11 cells, letter
/// 16/700, range mono 10.5. Desktop: track #0F141D r12, 44 px r9 cells,
/// letter 15/700, range mono 10. The selected cell is brass with a
/// #1B1408 letter and #4A3510 range; other ranges are #8792A8.
class SizePicker extends StatelessWidget {
  /// A picker showing [rules]' room range for each size.
  const SizePicker({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.rules,
  });

  final DungeonSize selected;
  final ValueChanged<DungeonSize> onChanged;
  final HouseRules rules;

  /// "Small, 2 to 4 rooms" / "Gargantuan, 15 to 20 or more rooms", the
  /// aria-labels of Phone-Generate.dc.html.
  static String semanticLabelFor(DungeonSize size, HouseRules rules) {
    final b = rules.band(size);
    final more = b.stepperMaxRooms > b.maxRooms ? ' or more' : '';
    return '${size.label}, ${b.minRooms} to ${b.maxRooms}$more rooms';
  }

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final desktop = d.isDesktop;
    final cellRadius = desktop ? DelveRadii.toggle : DelveRadii.segment;

    final cells = <Widget>[];
    for (final size in DungeonSize.values) {
      final on = size == selected;
      if (cells.isNotEmpty) cells.add(const SizedBox(width: 3));
      cells.add(Expanded(
        child: DelveTapTarget(
          onTap: () {
            if (!on) onChanged(size);
          },
          selected: on,
          inMutuallyExclusiveGroup: true,
          semanticLabel: semanticLabelFor(size, rules),
          // Main.dc.html: title="{{z.label}}".
          tooltip: size.label,
          focusRadius: cellRadius,
          builder: (context, state) => AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            // A minimum, not a fixed height, so large text sizes grow the
            // cell instead of overflowing it.
            constraints: BoxConstraints(minHeight: d.segmentHeight),
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: on ? DelveColors.primary : const Color(0x00000000),
              borderRadius: BorderRadius.circular(cellRadius),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  size.letter,
                  style: kitInter(desktop ? 15 : 16,
                      weight: FontWeight.w700,
                      height: desktop ? 1.1 : null,
                      color:
                          on ? DelveColors.onPrimary : DelveColors.onSurface),
                ),
                SizedBox(height: desktop ? 1 : 2),
                // Shrinks to fit a narrow cell at large text sizes rather
                // than running into the next cell's range.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    rules.band(size).roomsLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: DelveText.mono(desktop ? 10 : 10.5,
                            color: on
                                ? DelveColors.onPrimaryMuted
                                : DelveColors.muted)
                        .copyWith(height: desktop ? 1.2 : null),
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: desktop ? DelveColors.surfaceSunken : DelveColors.surface,
        borderRadius: BorderRadius.circular(
            desktop ? DelveRadii.controlLarge : DelveRadii.card),
        border: Border.all(color: DelveColors.outline),
      ),
      child: Row(children: cells),
    );
  }
}
