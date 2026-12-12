import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'announce.dart';
import 'focus_ring.dart';
import 'icon_button.dart';

/// The desktop zoom group (Main.dc.html lines 126-130): Zoom out, the
/// current zoom as a mono 12 button (min width 54) that resets it, and
/// Zoom in; 32 x 32 r7 buttons in a padding 3 r10 #131924 track.
class ZoomControl extends StatelessWidget {
  /// A zoom group showing [label] ("100%"). Null callbacks disable their
  /// button (for example at the smallest or largest zoom).
  const ZoomControl({
    super.key,
    required this.label,
    this.onZoomOut,
    this.onZoomIn,
    this.onReset,
  });

  final String label;
  final VoidCallback? onZoomOut;
  final VoidCallback? onZoomIn;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: DelveColors.surface,
          borderRadius: BorderRadius.circular(DelveRadii.control),
          border: Border.all(color: DelveColors.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.minus),
              tooltip: 'Zoom out',
              size: DelveIconButtonSize.zoom,
              onPressed: onZoomOut,
            ),
            const SizedBox(width: 2),
            // "Zoom 125%" is spoken after Zoom in / out: the button's label
            // stays "Reset zoom", so a live region would not be read.
            DelveAnnounceOnChange(
              message: 'Zoom $label',
              child: delveDisabledFade(
                enabled: onReset != null,
                child: DelveTapTarget(
                  onTap: onReset,
                  semanticLabel: 'Reset zoom',
                  semanticValue: label,
                  focusRadius: DelveRadii.toggleDesktop,
                  builder: (context, state) => Container(
                    constraints:
                        const BoxConstraints(minWidth: 54, minHeight: 32),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(label,
                          style: DelveText.mono(12,
                              color: DelveColors.onSurfaceSoft)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.plus),
              tooltip: 'Zoom in',
              size: DelveIconButtonSize.zoom,
              onPressed: onZoomIn,
            ),
          ],
        ),
      );
}
