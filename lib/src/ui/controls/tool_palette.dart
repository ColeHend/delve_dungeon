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
/// with a brass icon. Tools not in [enabledTools] are drawn at opacity .45
/// and say "<Label> — editing coming later".
class ToolPalette extends StatelessWidget {
  /// A palette of [tools] (every [DelveTool] by default). [trailing] (Undo /
  /// Redo on desktop) follows a 1 x 20 #2E3950 divider.
  const ToolPalette({
    super.key,
    required this.selected,
    required this.onSelected,
    this.dock = false,
    this.trailing,
    this.tools = DelveTool.values,
    this.enabledTools = const {DelveTool.select},
    this.showHotkeys = false,
  });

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

  /// Tooltip of a tool button: its label (with its hotkey when
  /// [showHotkeys]), or that it is not ready yet.
  static String tooltipFor(
    DelveTool tool, {
    Set<DelveTool> enabledTools = const {DelveTool.select},
    bool showHotkeys = false,
  }) {
    if (!enabledTools.contains(tool)) {
      return '${tool.label} — editing coming later';
    }
    return showHotkeys ? '${tool.label} (${tool.hotkey})' : tool.label;
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final tool in tools) {
      final enabled = enabledTools.contains(tool);
      if (children.isNotEmpty) children.add(const SizedBox(width: 2));
      children.add(DelveIconButton(
        icon: DelveIcon(tool.icon),
        tooltip: tooltipFor(tool,
            enabledTools: enabledTools, showHotkeys: showHotkeys),
        semanticLabel: tool.label,
        semanticHint: enabled ? null : 'Editing coming later',
        size: dock ? DelveIconButtonSize.dock : DelveIconButtonSize.toolbar,
        color: DelveColors.onSurfaceVariant,
        selected: tool == selected,
        selectable: true,
        onPressed: enabled ? () => onSelected(tool) : null,
      ));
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
    return Semantics(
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
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}
