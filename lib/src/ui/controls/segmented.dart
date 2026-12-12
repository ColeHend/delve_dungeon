import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// One choice in a [DelveSegmented].
@immutable
class DelveSegment<T> {
  /// A segment showing [label]; [semanticLabel] replaces it for screen
  /// readers when the visible text is not enough.
  const DelveSegment(this.value, this.label, {this.semanticLabel});

  final T value;
  final String label;
  final String? semanticLabel;
}

/// Look of a [DelveSegmented].
enum DelveSegmentedVariant {
  /// A tracked toggle: DM view / Players (Main, Phone-Map, Phone-Room) and
  /// the desktop Loot / Rooms tabs (Main).
  toggle,

  /// Header navigation links without a track (Rules.dc.html top nav).
  navTabs,
}

/// A single-choice segmented control from the artboards.
///
/// Toggle: track padding 3, gap 2, 1 px #232C3D border. Phone track r12
/// #131924 with 36 px r9 segments at 13.5/600; desktop track r10 with 32 px
/// r7 segments at 13/600. Selected segment #2A3448 with #E8ECF3 text,
/// others transparent with #A3ADBF.
///
/// navTabs (Rules.dc.html): 36 px r9 links at 13/600, gap 4, current one on
/// #1B2332.
class DelveSegmented<T> extends StatelessWidget {
  /// [expand] stretches the control to its parent's width and gives each
  /// segment an equal share (the desktop Loot / Rooms tabs). [height] and
  /// [trackColor] override the density defaults (the Loot / Rooms tabs use
  /// 34 and [DelveColors.surfaceSunken]).
  const DelveSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.variant = DelveSegmentedVariant.toggle,
    this.height,
    this.trackColor,
  });

  final List<DelveSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;
  final DelveSegmentedVariant variant;
  final double? height;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final nav = variant == DelveSegmentedVariant.navTabs;
    final desktop = d.isDesktop;
    final h = height ?? (nav ? 36.0 : d.toggleHeight);
    final radius = nav ? DelveRadii.toggle : d.toggleRadius;
    final fontSize = nav || desktop ? 13.0 : 13.5;
    final padX = nav || desktop ? 12.0 : 14.0;
    final selectedBg =
        nav ? DelveColors.controlRaised : DelveColors.segmentSelected;

    final children = <Widget>[];
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      final on = s.value == selected;
      Widget seg = DelveTapTarget(
        onTap: () {
          if (!on) onChanged(s.value);
        },
        selected: on,
        inMutuallyExclusiveGroup: true,
        semanticLabel: s.semanticLabel,
        focusRadius: radius,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          // A minimum, so large text sizes grow the segment.
          constraints: BoxConstraints(minHeight: h),
          padding: EdgeInsets.symmetric(horizontal: padX, vertical: 2),
          decoration: BoxDecoration(
            color: on ? selectedBg : const Color(0x00000000),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Align(
            heightFactor: 1,
            child: Text(
              s.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: kitInter(fontSize,
                  weight: FontWeight.w600,
                  color: on
                      ? DelveColors.onSurface
                      : DelveColors.onSurfaceVariant),
            ),
          ),
        ),
      );
      if (expand) seg = Expanded(child: seg);
      if (i > 0) children.add(SizedBox(width: nav ? 4 : 2));
      children.add(seg);
    }

    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
    if (nav) return row;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor ?? DelveColors.surface,
        borderRadius: BorderRadius.circular(d.trackRadius),
        border: Border.all(color: DelveColors.outline),
      ),
      child: row,
    );
  }
}
