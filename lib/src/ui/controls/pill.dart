import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// A stadium choice chip with no checkmark: the Danger chips
/// (Phone-Generate.dc.html lines 57-63, Main.dc.html line 82) and the room
/// purpose chips (Phone-Room.dc.html).
///
/// Unselected: 1 px #2E3950 border, #C9D0DC text. Selected: brass fill and
/// border, #1B1408 text. Phone 40 px, padding 0 11, 13.5/600; desktop
/// 34 px, padding 0 13, 13/600. Room purpose chips are
/// `DelvePill(height: 36, fontSize: 13, horizontalPadding: 12, ...)`.
class DelvePill extends StatelessWidget {
  /// A chip labelled [label]. [height], [fontSize] and [horizontalPadding]
  /// default to the density's values. [semanticLabel] replaces the label
  /// for screen readers (when two groups on one screen share a word).
  const DelvePill({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.height,
    this.fontSize,
    this.horizontalPadding,
    this.exclusive = true,
    this.semanticLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double? height;
  final double? fontSize;
  final double? horizontalPadding;

  /// One choice out of its group (Danger, room purpose, Map style), read
  /// as such by screen readers. Every pill in the design is.
  final bool exclusive;

  /// What screen readers read instead of [label], or null for [label].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final desktop = d.isDesktop;
    final h = height ?? d.pillHeight;
    return delveDisabledFade(
      enabled: onTap != null,
      child: DelveTapTarget(
        onTap: onTap,
        selected: selected,
        inMutuallyExclusiveGroup: exclusive,
        semanticLabel: semanticLabel,
        focusRadius: h / 2,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: BoxConstraints(minHeight: h),
          padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding ?? (desktop ? 13 : 11),
              vertical: 2),
          decoration: ShapeDecoration(
            color: selected ? DelveColors.primary : const Color(0x00000000),
            shape: StadiumBorder(
              side: BorderSide(
                  color: selected
                      ? DelveColors.primary
                      : DelveColors.outlineStrong),
            ),
          ),
          child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                style: kitInter(fontSize ?? (desktop ? 13 : 13.5),
                    weight: FontWeight.w600,
                    color: selected
                        ? DelveColors.onPrimary
                        : DelveColors.onSurfaceSoft),
              )),
        ),
      ),
    );
  }
}
