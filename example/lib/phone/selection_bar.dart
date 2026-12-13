import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/edit_details.dart';
import '../app/session.dart';
import '../desktop/editor_focus.dart';

/// The compact bar for a selected door, trap or stairs on the phone map
/// (Phone-Selection.dc.html): padding 6 6 12 14, r16, #182030 with a
/// #2E3950 border and a drop shadow; a 4 x 18 brass mark, the title (15/600,
/// one line), a red "Remove" and a 44 px close button; then the door's
/// Arch | Door | Locked | Secret control, or "Go to floor N" for stairs.
///
/// Edits apply to the selection's own floor. Remove, close and "Go to
/// floor N" take the bar away, so focus moves into the map
/// ([EditorFocus.mapNode]).
class PhoneSelectionBar extends StatelessWidget {
  /// The bar for [info], a selection of [session]'s.
  const PhoneSelectionBar(
      {super.key, required this.session, required this.info});

  final DungeonSession session;
  final SelectionCardInfo info;

  /// Key of the bar.
  static const barKey = ValueKey('phone-selection-bar');

  /// Key of the door type control.
  static const doorTypeKey = ValueKey('phone-door-type');

  /// Key of the Remove button.
  static const removeKey = ValueKey('phone-selection-remove');

  /// Key of "Go to floor N".
  static const goToFloorKey = ValueKey('phone-selection-go-to-floor');

  void _focusMap(BuildContext context) {
    final node = EditorFocus.maybeOf(context)?.mapNode;
    if (node != null) EditorFocus.focusFirstSoon(node);
  }

  @override
  Widget build(BuildContext context) {
    final floor = info.floor;
    final edge = info.door;
    final type = info.doorType;
    final target = info.goToFloor;
    // Map edits, so DM view only (as the Room sheet's Edit room).
    final dm = session.view == MapView.dm;
    final Widget? second;
    if (dm && edge != null && type != null) {
      second = Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Door type',
          child: DelveSegmented<DoorType>(
            key: doorTypeKey,
            expand: true,
            height: 38,
            segments: [
              for (final t in DoorType.values)
                DelveSegment(t, DoorChip.typeLabel(t)),
            ],
            selected: type,
            onChanged: (t) {
              session.setFloor(floor);
              runEdit(context, session, SetOpening(edge, t));
            },
          ),
        ),
      );
    } else if (target != null) {
      second = Align(
        alignment: Alignment.centerLeft,
        child: _TextButton(
          key: goToFloorKey,
          label: 'Go to floor ${target + 1}',
          color: DelveColors.primary,
          onPressed: () {
            session.select(null);
            session.setFloor(target);
            _focusMap(context);
          },
        ),
      );
    } else {
      second = null;
    }
    return Semantics(
      key: barKey,
      container: true,
      explicitChildNodes: true,
      label: info.label,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 6, 6, second == null ? 6 : 12),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: DelveColors.outlineStrong),
          boxShadow: const [
            BoxShadow(
                color: Color(0x80000000),
                offset: Offset(0, 10),
                blurRadius: 30),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: DelveColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      info.shortTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.getFont('Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: DelveColors.onSurface),
                    ),
                  ),
                ),
                if (dm) ...[
                  const SizedBox(width: 4),
                  _TextButton(
                    key: removeKey,
                    label: 'Remove',
                    semanticLabel: info.removeLabel,
                    color: DelveColors.danger,
                    onPressed: () {
                      session.setFloor(floor);
                      if (runEdit(context, session, info.remove)) {
                        _focusMap(context);
                      }
                    },
                  ),
                ],
                const SizedBox(width: 4),
                DelveIconButton(
                  icon: const DelveIcon(DelveIcons.close),
                  tooltip: 'Close selection',
                  size: DelveIconButtonSize.phone,
                  onPressed: () {
                    session.select(null);
                    _focusMap(context);
                  },
                ),
              ],
            ),
            if (second != null) ...[const SizedBox(height: 6), second],
          ],
        ),
      ),
    );
  }
}

/// A borderless 44 px text button, padding 0 10, 14/600 in [color].
class _TextButton extends StatelessWidget {
  const _TextButton({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.semanticLabel,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => DelveTapTarget(
        onTap: onPressed,
        semanticLabel: semanticLabel,
        focusRadius: DelveRadii.controlLarge,
        builder: (context, state) => Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.getFont('Inter',
                  fontSize: 14, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ),
      );
}
