import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/session.dart';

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
    _show(context, GridSheet(draft: draft, onChanged: onChanged));

/// Opens the Grid size sheet in apply mode (Phone-Grid-Apply.dc.html), from
/// the More menu on a custom map: the fields edit a draft and nothing
/// changes until Apply, which resizes every floor of [session] through
/// [DungeonSession.apply] (one undo step). The note names the smallest
/// grid that keeps the drawing ([DungeonSession.minGrid]); Apply is off
/// while the draft is under it or not a valid size.
Future<void> showGridApplySheet(BuildContext context, DungeonSession session) =>
    _show(
      context,
      GridSheet.apply(
        draft: session.params,
        minGrid: session.minGrid,
        floors: session.dungeon.floors.length,
        onApply: (p) {
          final was = session.params;
          session.apply(
              was.copyWith(gridWidth: p.gridWidth, gridHeight: p.gridHeight));
          // Read out, as a hand edit is ("Grid is now 30 by 28").
          final now = session.params;
          if (context.mounted &&
              (now.gridWidth, now.gridHeight) !=
                  (was.gridWidth, was.gridHeight) &&
              now.gridWidth == p.gridWidth &&
              now.gridHeight == p.gridHeight) {
            delveAnnounce(
                context, 'Grid is now ${now.gridWidth} by ${now.gridHeight}');
          }
        },
      ),
    );

Future<void> _show(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close grid sheet',
      useSafeArea: true,
      builder: (context) => sheet,
    );

/// The body of [showGridSheet]: a [DelveSheetSurface] with a "Grid"
/// [DelveSheetHeader], two [DelveNumberField]s and a [DangerCallout]. In
/// apply mode ([GridSheet.apply], [showGridApplySheet]) it is "Grid size"
/// with the minimum-size note, Cancel and Apply.
class GridSheet extends StatefulWidget {
  /// A sheet editing [draft]'s grid size.
  const GridSheet({super.key, required this.draft, required this.onChanged})
      : onApply = null,
        minGrid = null,
        floors = 1;

  /// A sheet that edits [draft]'s grid size as a draft and hands it to
  /// [onApply] on Apply; [minGrid] is the smallest size that keeps the
  /// drawing on all [floors].
  const GridSheet.apply({
    super.key,
    required this.draft,
    required GridSize this.minGrid,
    required ValueChanged<DungeonParams> this.onApply,
    this.floors = 1,
  }) : onChanged = null;

  final DungeonParams draft;
  final ValueChanged<DungeonParams>? onChanged;

  /// Apply mode: called with the draft when Apply is pressed.
  final ValueChanged<DungeonParams>? onApply;

  /// Apply mode: the smallest grid the drawing fits.
  final GridSize? minGrid;

  /// Apply mode: how many floors the resize covers.
  final int floors;

  /// Key of the minimum-size note (apply mode).
  static const minNoteKey = ValueKey('grid-min-note');

  /// Key of Apply (apply mode).
  static const applyKey = ValueKey('grid-apply');

  /// Key of Cancel (apply mode).
  static const cancelKey = ValueKey('grid-cancel');

  /// Key of the apply mode's range line ("Squares, 10–60 · 30 × 25 =
  /// 150 × 125 ft").
  static const rangeKey = ValueKey('grid-range');

  @override
  State<GridSheet> createState() => _GridSheetState();
}

class _GridSheetState extends State<GridSheet> {
  late DungeonParams _draft = widget.draft;

  // Apply mode: what is typed, valid or not.
  late int? _typedW = widget.draft.gridWidth;
  late int? _typedH = widget.draft.gridHeight;

  bool get _applyMode => widget.onApply != null;

  void _set(DungeonParams next) {
    if (next == _draft) return;
    setState(() => _draft = next);
    widget.onChanged?.call(next);
  }

  bool _valid(int? v, int min) =>
      v != null && v >= min && v <= DungeonParams.maxGrid;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final suggested = suggestedGridSize(_draft.rooms);
    final w = _draft.gridWidth;
    final h = _draft.gridHeight;
    final min = widget.minGrid;
    final minW = math.max(DungeonParams.minGrid, min?.width ?? 0);
    final minH = math.max(DungeonParams.minGrid, min?.height ?? 0);
    final canApply = _valid(_typedW, minW) &&
        _valid(_typedH, minH) &&
        (_typedW != widget.draft.gridWidth ||
            _typedH != widget.draft.gridHeight);

    Widget field(String key, String label, int value, ValueChanged<int?> typed,
            ValueChanged<int> changed) =>
        _applyMode
            ? _DraftField(
                key: ValueKey(key),
                // Phone-Grid-Apply.dc.html: "Width" and "Height"; the range
                // line under the fields says they count squares.
                label: label.replaceAll(' (squares)', ''),
                semanticLabel: label,
                value: value,
                onTyped: typed,
              )
            : DelveNumberField(
                key: ValueKey(key),
                label: label,
                semanticLabel: label,
                value: value,
                min: DungeonParams.minGrid,
                max: DungeonParams.maxGrid,
                onChanged: changed,
              );

    final children = <Widget>[
      DelveSheetHeader(
        title: _applyMode ? 'Grid size' : 'Grid',
        closeLabel: _applyMode ? 'Close grid size' : 'Close',
        onClose: () => Navigator.of(context).pop(),
      ),
      if (_applyMode) ...[
        const SizedBox(height: 2),
        Text(
          'Custom map · now ${widget.draft.gridWidth} × '
          '${widget.draft.gridHeight}'
          '${widget.floors > 1 ? ' · all ${widget.floors} floors' : ''}',
          style: DelveText.mono(12, color: DelveColors.muted),
        ),
      ],
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: field(
                'grid-width',
                'Width (squares)',
                w,
                (v) => setState(() => _typedW = v),
                (v) => _set(_draft.copyWith(gridWidth: v))),
          ),
          SizedBox(
            width: 24,
            height: _applyMode ? 48 : 38,
            child: const Center(
              child: ExcludeSemantics(
                child: Text('×', style: TextStyle(color: DelveColors.muted)),
              ),
            ),
          ),
          Expanded(
            child: field(
                'grid-height',
                'Height (squares)',
                h,
                (v) => setState(() => _typedH = v),
                (v) => _set(_draft.copyWith(gridHeight: v))),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (_applyMode)
        Text(
          'Squares, ${DungeonParams.minGrid}–${DungeonParams.maxGrid}'
          '${_typedW != null && _typedH != null ? ' · $_typedW × $_typedH = '
              '${_typedW! * 5} × ${_typedH! * 5} ft' : ''}',
          key: GridSheet.rangeKey,
          style: DelveText.mono(12.5, color: DelveColors.muted),
        )
      else
        const Text(
          '1 square = 5 ft. Range '
          '${DungeonParams.minGrid}–${DungeonParams.maxGrid}.',
          style: TextStyle(fontSize: 12, color: DelveColors.muted),
        ),
    ];
    if (_applyMode && min != null) {
      children.addAll([
        const SizedBox(height: 14),
        Container(
          key: GridSheet.minNoteKey,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: DelveColors.surfaceContainer,
            borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
            border: Border.all(color: DelveColors.outline),
          ),
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Your drawing needs at least '),
              TextSpan(
                text: '$minW × $minH',
                style: DelveText.mono(13,
                    weight: FontWeight.w600, color: DelveColors.onSurface),
              ),
              TextSpan(
                  text: '${widget.floors > 1 ? ' across its ${widget.floors} '
                          'floors' : ''}. Rooms and corridors stay where they '
                      'are.'),
            ]),
            style: const TextStyle(
                fontSize: 13, height: 1.45, color: DelveColors.onSurfaceSoft),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Nothing changes while you type. The map resizes when you tap '
          'Apply, and Undo puts it back.',
          style: TextStyle(
              fontSize: 13, height: 1.45, color: DelveColors.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            // Phone-Grid-Apply.dc.html: 1 : 1.4, both 52 tall.
            Expanded(
              flex: 10,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: DelveOutlinedButton(
                  key: GridSheet.cancelKey,
                  label: 'Cancel',
                  large: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 14,
              child: DelvePrimaryButton(
                key: GridSheet.applyKey,
                label: 'Apply',
                onPressed: canApply
                    ? () {
                        Navigator.of(context).pop();
                        widget.onApply!(widget.draft
                            .copyWith(gridWidth: _typedW, gridHeight: _typedH));
                      }
                    : null,
              ),
            ),
          ],
        ),
      ]);
    } else if (gridMayCrowd(_draft)) {
      children.addAll([
        const SizedBox(height: 8),
        DangerCallout(
          key: const ValueKey('grid-callout'),
          message: '${_draft.rooms} rooms may not all fit on a $w×$h grid.',
          actionLabel: 'Use $suggested×$suggested',
          onAction: () => _set(
              _draft.copyWith(gridWidth: suggested, gridHeight: suggested)),
        ),
      ]);
    }

    Widget sheet = DelveSheetSurface(
      routeName: _applyMode ? 'Grid size' : 'Grid',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: children,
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

/// A grid size field for apply mode: the [DelveNumberField] look, but every
/// keystroke reports what is typed ([onTyped], null when it is not a
/// number), so Apply can follow it; nothing is clamped or reverted.
class _DraftField extends StatefulWidget {
  const _DraftField({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.value,
    required this.onTyped,
  });

  final String label;
  final String semanticLabel;
  final int value;
  final ValueChanged<int?> onTyped;

  @override
  State<_DraftField> createState() => _DraftFieldState();
}

class _DraftFieldState extends State<_DraftField> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.value}');
  final FocusNode _focus = FocusNode(debugLabel: 'Grid size field');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Phone-Grid-Apply.dc.html: 48 px fields, mono 18/600, labels 13/600.
    final line = MediaQuery.textScalerOf(context).scale(18) * 1.32;
    final height = math.max(48.0, line + 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(widget.label,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: DelveColors.onSurfaceSoft)),
        ),
        const SizedBox(height: 6),
        DelveFocusRing(
          focused: _focus.hasFocus,
          radius: DelveRadii.controlLarge,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DelveColors.surfaceSunken,
              borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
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
                  textAlignVertical: TextAlignVertical.center,
                  maxLines: 1,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(
                        '${DungeonParams.maxGrid}'.length),
                  ],
                  cursorColor: DelveColors.primary,
                  style: DelveText.mono(18, weight: FontWeight.w600),
                  onChanged: (t) => widget.onTyped(int.tryParse(t)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
