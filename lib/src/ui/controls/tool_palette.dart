import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'icon_button.dart';
import 'tool.dart';

/// The icon each map tool draws (Main.dc.html line 329, TOOLS).
extension DelveToolIcon on DelveTool {
  /// The artboards' glyph for this tool.
  DelveIcons get icon => switch (this) {
        DelveTool.select => DelveIcons.select,
        DelveTool.drawRoom => DelveIcons.drawRoom,
        DelveTool.drawCorridor => DelveIcons.drawCorridor,
        DelveTool.placeDoor => DelveIcons.placeDoor,
        DelveTool.placeTrap => DelveIcons.placeTrap,
        DelveTool.placeStairs => DelveIcons.placeStairs,
        DelveTool.erase => DelveIcons.erase,
      };
}

/// The map tool group: desktop toolbar (Main.dc.html lines 35-42) or, with
/// [dock], the phone tool dock (Phone-Map.dc.html lines 42-49).
///
/// Desktop: padding 3, r10, #131924, #232C3D border, gap 2, 36 x 34 r8
/// buttons with 18 px icons. Dock: padding 4, r16, 44 px r12 buttons with
/// 20 px icons. Resting icons #A3ADBF; the selected tool sits on #232C3D
/// with a brass icon. Tools not in [enabledTools] are drawn disabled, at
/// opacity .45.
///
/// With [perRow] the buttons wrap into rows of that many (the phone's
/// landscape side column, Phone-Edit-Landscape.dc.html: a 4 + 3 dock); the
/// track keeps its padding and fill around the rows.
class ToolPalette extends StatelessWidget {
  /// A palette of [tools] (every [DelveTool] by default), all of them
  /// enabled unless [enabledTools] says otherwise. [trailing] (Undo / Redo
  /// on desktop) follows a 1 x 20 #2E3950 divider.
  const ToolPalette({
    super.key,
    required this.selected,
    required this.onSelected,
    this.dock = false,
    this.trailing,
    this.tools = DelveTool.values,
    this.enabledTools = allTools,
    this.showHotkeys = false,
    this.perRow,
  }) : assert(perRow == null || perRow > 0);

  /// Every tool: the default [enabledTools].
  static const allTools = {
    DelveTool.select,
    DelveTool.drawRoom,
    DelveTool.drawCorridor,
    DelveTool.placeDoor,
    DelveTool.placeTrap,
    DelveTool.placeStairs,
    DelveTool.erase,
  };

  final DelveTool selected;
  final ValueChanged<DelveTool> onSelected;
  final bool dock;
  final Widget? trailing;

  /// The tools shown, in order.
  final List<DelveTool> tools;

  /// The tools that can be picked; the rest are drawn disabled.
  final Set<DelveTool> enabledTools;

  /// Adds each enabled tool's hotkey to its tooltip: "Draw room (R)"
  /// (Main-Edit-Details.dc.html).
  final bool showHotkeys;

  /// How many buttons go on a row before the next row starts; null keeps
  /// them on one row. [trailing] is not shown in rows.
  final int? perRow;

  /// Tooltip of a tool button: its label, with its hotkey when
  /// [showHotkeys].
  static String tooltipFor(DelveTool tool, {bool showHotkeys = false}) =>
      showHotkeys ? '${tool.label} (${tool.hotkey})' : tool.label;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      for (final tool in tools)
        DelveIconButton(
          icon: DelveIcon(tool.icon),
          tooltip: enabledTools.contains(tool)
              ? tooltipFor(tool, showHotkeys: showHotkeys)
              : tool.label,
          semanticLabel: tool.label,
          size: dock ? DelveIconButtonSize.dock : DelveIconButtonSize.toolbar,
          color: DelveColors.onSurfaceVariant,
          selected: tool == selected,
          selectable: true,
          onPressed:
              enabledTools.contains(tool) ? () => onSelected(tool) : null,
        ),
    ];
    final rows = perRow;
    if (rows != null && rows < buttons.length) {
      // Phone-Edit-Landscape.dc.html: `flex-wrap: wrap; gap: 2px` in a box
      // [rows] buttons wide.
      return _track(Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < buttons.length; i += rows) ...[
            if (i > 0) const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var j = i; j < buttons.length && j < i + rows; j++) ...[
                  if (j > i) const SizedBox(width: 2),
                  buttons[j],
                ],
              ],
            ),
          ],
        ],
      ));
    }
    final children = <Widget>[];
    for (final b in buttons) {
      if (children.isNotEmpty) children.add(const SizedBox(width: 2));
      children.add(b);
    }
    if (trailing != null) {
      children
        ..add(const SizedBox(width: 2))
        ..add(Container(
          width: 1,
          height: 20,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          color: DelveColors.outlineStrong,
        ))
        ..add(const SizedBox(width: 2))
        ..add(trailing!);
    }
    return _track(Row(mainAxisSize: MainAxisSize.min, children: children));
  }

  Widget _track(Widget child) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Map tools',
        child: Container(
          padding: EdgeInsets.all(dock ? 4 : 3),
          decoration: BoxDecoration(
            color: DelveColors.surface,
            borderRadius: BorderRadius.circular(
                dock ? DelveRadii.cardLarge : DelveRadii.control),
            border: Border.all(color: DelveColors.outline),
          ),
          child: child,
        ),
      );
}
