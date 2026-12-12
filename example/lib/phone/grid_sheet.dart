import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

/// Whether [p]'s rooms may not all fit on its grid.
///
/// Uses the same area model as [suggestedGridSize] (about 55 squares per
/// room) without its 30-square floor, so the default 25 x 25 grid with 5
/// rooms is not flagged; in a sweep of seeds, grids under this area were
/// the ones that came out crowded.
bool gridMayCrowd(DungeonParams p) => p.gridWidth * p.gridHeight < p.rooms * 55;

/// Opens the phone Grid sheet: Width / Height in squares with the range
/// note and a warning when the rooms may not fit. Every valid edit is
/// reported through [onChanged] at once (the sheet has no Save button).
///
/// There is no phone artboard for this sheet; it is the desktop grid block
/// (Main.dc.html lines 95-107) on the phone sheet surface
/// (Phone-Loot.dc.html / Phone-Room.dc.html).
Future<void> showGridSheet(
  BuildContext context, {
  required DungeonParams draft,
  required ValueChanged<DungeonParams> onChanged,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close grid sheet',
      useSafeArea: true,
      builder: (context) => GridSheet(draft: draft, onChanged: onChanged),
    );

/// The body of [showGridSheet]: a [DelveSheetSurface] with a "Grid"
/// [DelveSheetHeader], two [DelveNumberField]s and a [DangerCallout].
class GridSheet extends StatefulWidget {
  /// A sheet editing [draft]'s grid size.
  const GridSheet({super.key, required this.draft, required this.onChanged});

  final DungeonParams draft;
  final ValueChanged<DungeonParams> onChanged;

  @override
  State<GridSheet> createState() => _GridSheetState();
}

class _GridSheetState extends State<GridSheet> {
  late DungeonParams _draft = widget.draft;

  void _set(DungeonParams next) {
    if (next == _draft) return;
    setState(() => _draft = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final suggested = suggestedGridSize(_draft.rooms);
    final w = _draft.gridWidth;
    final h = _draft.gridHeight;

    Widget sheet = DelveSheetSurface(
      routeName: 'Grid',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DelveSheetHeader(
              title: 'Grid',
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: DelveNumberField(
                    key: const ValueKey('grid-width'),
                    label: 'Width (squares)',
                    semanticLabel: 'Width (squares)',
                    value: w,
                    min: DungeonParams.minGrid,
                    max: DungeonParams.maxGrid,
                    onChanged: (v) => _set(_draft.copyWith(gridWidth: v)),
                  ),
                ),
                const SizedBox(
                  width: 24,
                  height: 38,
                  child: Center(
                    child: ExcludeSemantics(
                      child:
                          Text('×', style: TextStyle(color: DelveColors.muted)),
                    ),
                  ),
                ),
                Expanded(
                  child: DelveNumberField(
                    key: const ValueKey('grid-height'),
                    label: 'Height (squares)',
                    semanticLabel: 'Height (squares)',
                    value: h,
                    min: DungeonParams.minGrid,
                    max: DungeonParams.maxGrid,
                    onChanged: (v) => _set(_draft.copyWith(gridHeight: v)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '1 square = 5 ft. Range '
              '${DungeonParams.minGrid}–${DungeonParams.maxGrid}.',
              style: TextStyle(fontSize: 12, color: DelveColors.muted),
            ),
            if (gridMayCrowd(_draft)) ...[
              const SizedBox(height: 8),
              DangerCallout(
                key: const ValueKey('grid-callout'),
                message:
                    '${_draft.rooms} rooms may not all fit on a $w×$h grid.',
                actionLabel: 'Use $suggested×$suggested',
                onAction: () => _set(_draft.copyWith(
                    gridWidth: suggested, gridHeight: suggested)),
              ),
            ],
          ],
        ),
      ),
    );
    // With the keyboard up the home indicator is covered, so the sheet's own
    // safe-area padding would only add a gap above the keyboard.
    if (keyboard > 0) {
      sheet = MediaQuery.removeViewPadding(
          context: context, removeBottom: true, child: sheet);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: sheet,
    );
  }
}
