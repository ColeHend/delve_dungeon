import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/session.dart';

/// Tooltip on top-bar controls that a later build wires up (House rules,
/// Export).
const String kComingLaterTooltip = 'Coming in a later build';

/// Tooltip and spoken hint of the selected Dungeons tab when it leads back
/// to the landing screen (Landing-Details.dc.html).
const String kBackToAllDungeons = 'Back to all dungeons';

/// The pages of the desktop nav tabs (Rules.dc.html lines 32-36).
enum DelvePage {
  /// The editor (Main.dc.html).
  dungeons,

  /// The House rules page (Rules.dc.html).
  houseRules,
}

/// The House rules page's desktop header (Rules.dc.html lines 27-37): the
/// same #10151F bar as [EditorTopBar] (padding 10 x 20, #232C3D bottom
/// border) holding only the brand and the nav tabs, gap 10 x 24, wrapping.
/// "House rules" is the current tab; "Dungeons" calls [onDungeons].
class RulesTopBar extends StatelessWidget {
  /// The bar; [onDungeons] leaves the page.
  const RulesTopBar({super.key, required this.onDungeons});

  /// The Dungeons tab: back to the editor.
  final VoidCallback onDungeons;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: const BoxDecoration(
          color: DelveColors.bar,
          border: Border(bottom: BorderSide(color: DelveColors.outline)),
        ),
        child: Wrap(
          spacing: 24,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _Brand(),
            _NavTabs(current: DelvePage.houseRules, onOther: onDungeons),
          ],
        ),
      );
}

/// The landing screen's desktop header (Landing.dc.html, Landing-Empty):
/// the [EditorTopBar] shell (#10151F, padding 10 x 20, #232C3D bottom
/// border, groups wrapping like CSS `flex-wrap` with gap 10 x 18 and a
/// `flex: 1 1 20px` spacer) holding the brand, the nav tabs with Dungeons
/// selected (not interactive here), then, pushed to the right, the
/// outlined "Open share code", the outlined "Blank map" when [onBlankMap]
/// is given (Floors-Details.dc.html) and the compact brass "New dungeon"
/// with a 16 px plus, 8 apart.
///
/// The kit's 40 px buttons make this bar 60 tall against the editor's 56.
class LandingTopBar extends StatelessWidget {
  /// The bar. [onHouseRules] opens the House rules page; [onOpenShareCode]
  /// and [onNewDungeon] are the two buttons.
  const LandingTopBar({
    super.key,
    required this.onHouseRules,
    required this.onOpenShareCode,
    required this.onNewDungeon,
    this.onBlankMap,
  });

  /// "Blank map": a new dungeon on an empty grid, or null to leave it out.
  final VoidCallback? onBlankMap;

  /// Key of the "Blank map" button.
  static const blankMapKey = ValueKey('landing-blank-map');

  /// The House rules tab.
  final VoidCallback onHouseRules;

  /// "Open share code".
  final VoidCallback onOpenShareCode;

  /// "New dungeon".
  final VoidCallback onNewDungeon;

  /// Key of the "Open share code" button.
  static const openShareCodeKey = ValueKey('landing-open-share-code');

  /// Key of the "New dungeon" button.
  static const newDungeonKey = ValueKey('landing-new-dungeon');

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: const BoxDecoration(
          color: DelveColors.bar,
          border: Border(bottom: BorderSide(color: DelveColors.outline)),
        ),
        child: _HeaderWrap(
          flexIndex: 2,
          children: [
            const _Brand(),
            _NavTabs(current: DelvePage.dungeons, onOther: onHouseRules),
            const SizedBox.shrink(),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DelveOutlinedButton(
                  key: openShareCodeKey,
                  label: 'Open share code',
                  onPressed: onOpenShareCode,
                ),
                if (onBlankMap != null) ...[
                  const SizedBox(width: 8),
                  DelveOutlinedButton(
                    key: blankMapKey,
                    label: 'Blank map',
                    icon: const DelveIcon(DelveIcons.blankMap),
                    onPressed: onBlankMap,
                  ),
                ],
                const SizedBox(width: 8),
                DelvePrimaryButton(
                  key: newDungeonKey,
                  label: 'New dungeon',
                  compact: true,
                  icon: const DelveIcon(DelveIcons.plus),
                  onPressed: onNewDungeon,
                ),
              ],
            ),
          ],
        ),
      );
}

/// Main.dc.html lines 25-28 (Rules.dc.html lines 28-31): 28 px mark, gap
/// 10, Fraunces 22/700 "Delve".
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ExcludeSemantics(child: DelveIcon(DelveIcons.logo, size: 28)),
          const SizedBox(width: 10),
          Semantics(
            header: true,
            child: Text('Delve', style: DelveText.wordmark()),
          ),
        ],
      );
}

/// What the desktop Export menu's items do.
@immutable
class ExportMenuActions {
  /// The three Export menu actions.
  const ExportMenuActions({
    required this.onCopyShareCode,
    required this.onSaveMapPng,
    required this.onPasteShareCode,
    this.onSaveAllFloorsPng,
  });

  /// "Copy share code".
  final VoidCallback onCopyShareCode;

  /// "Save map PNG": the floor on screen.
  final VoidCallback onSaveMapPng;

  /// "Save all floors (PNG)", shown when the dungeon has several floors
  /// (Floors-Details.dc.html); null hides it.
  final VoidCallback? onSaveAllFloorsPng;

  /// "Paste share code" (below the divider).
  final VoidCallback onPasteShareCode;
}

/// The desktop editor's header (Main.dc.html lines 24-47, with the nav tabs
/// of Rules.dc.html lines 32-36 in place of Main's breadcrumb).
///
/// A #10151F bar with a #232C3D bottom border and padding 10 x 20. Its
/// groups flow like the artboard's `flex-wrap` header (gap 10 vertical,
/// 18 horizontal, a `flex: 1 1 20px` spacer after the nav): brand mark and
/// "Delve" wordmark; "Dungeons | House rules" tabs; the map tool group with
/// Undo / Redo; the seed chip and Export. On narrow windows the right-hand
/// groups drop to a second line instead of overflowing.
///
/// With [onDungeons] (the landing's dungeon route), the selected Dungeons
/// tab is a button back to all dungeons (Landing-Details.dc.html): it takes
/// focus, shows the tooltip "Back to all dungeons" and the hover wash.
///
/// Reads the session from [DungeonScope].
class EditorTopBar extends StatelessWidget {
  /// Creates the bar. When [onHouseRules] or [onExport] is null, that
  /// control is drawn at opacity .45 with the tooltip
  /// [kComingLaterTooltip] (the editor passes both). When [onDungeons] is
  /// null the Dungeons tab is a plain, non-interactive label.
  const EditorTopBar(
      {super.key, this.onHouseRules, this.onExport, this.onDungeons});

  /// Opens the House rules page, or null to show the tab disabled.
  final VoidCallback? onHouseRules;

  /// The selected Dungeons tab: back to the landing screen, or null when
  /// there is none.
  final VoidCallback? onDungeons;

  /// The Export menu's actions, or null to show the button disabled. The
  /// Export button opens an [ExportMenu] anchored under it.
  final ExportMenuActions? onExport;

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: const BoxDecoration(
        color: DelveColors.bar,
        border: Border(bottom: BorderSide(color: DelveColors.outline)),
      ),
      child: _HeaderWrap(
        flexIndex: 2,
        children: [
          const _Brand(),
          _NavTabs(
            current: DelvePage.dungeons,
            onOther: onHouseRules,
            onCurrent: onDungeons,
          ),
          // Main.dc.html line 34: `flex: 1 1 20px`.
          const SizedBox.shrink(),
          // Main-Edit-Details.dc.html: every tool is live, its tooltip
          // names its hotkey.
          ToolPalette(
            selected: session.tool,
            onSelected: session.setTool,
            tools: DelveTool.values,
            enabledTools: DelveTool.values.toSet(),
            showHotkeys: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DelveIconButton(
                  icon: const DelveIcon(DelveIcons.undo),
                  tooltip: 'Undo',
                  size: DelveIconButtonSize.toolbar,
                  color: DelveColors.onSurfaceVariant,
                  onPressed: session.canUndo ? session.undo : null,
                ),
                const SizedBox(width: 2),
                DelveIconButton(
                  icon: const DelveIcon(DelveIcons.redo),
                  tooltip: 'Redo',
                  size: DelveIconButtonSize.toolbar,
                  color: DelveColors.onSurfaceVariant,
                  onPressed: session.canRedo ? session.redo : null,
                ),
              ],
            ),
          ),
          // Main.dc.html lines 43-46: seed chip and Export, gap 8.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Floors-Details.dc.html: "· edited" once the map has hand
              // edits; a blank start has no seed to copy.
              if (session.blankOrigin)
                const CustomMapLabel()
              else
                SeedChip(seed: session.params.seed, edited: session.custom),
              const SizedBox(width: 8),
              _maybeComingLater(
                enabled: onExport != null,
                child: onExport == null
                    ? const DelveRaisedButton(
                        label: 'Export',
                        icon: DelveIcon(DelveIcons.export),
                      )
                    : ExportMenu(
                        actions: onExport!,
                        allFloors: session.dungeon.floors.length > 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Export button and its menu (no artboard; built from the kit): a
/// #182030 panel, r10, #2E3950 border, 4 px padding, opening 6 px under
/// the button. Rows are 36 px tall with padding 0 12, a 16 px icon and
/// Inter 13/600; hover and keyboard focus light them #1B2332. Items:
/// "Copy share code", "Save map PNG", a divider, "Paste share code".
///
/// Opening the menu focuses its first row; arrow keys move between rows,
/// Enter or Space activates one and Escape closes the menu.
class ExportMenu extends StatefulWidget {
  /// The Export button for [actions]. [allFloors] adds "Save all floors
  /// (PNG)" when [ExportMenuActions.onSaveAllFloorsPng] is given.
  const ExportMenu({super.key, required this.actions, this.allFloors = false});

  /// What the rows do.
  final ExportMenuActions actions;

  /// Whether the dungeon has several floors.
  final bool allFloors;

  /// Key of the "Save all floors (PNG)" row.
  static const saveAllKey = ValueKey('export-save-all-floors');

  /// Key of the "Copy share code" row.
  static const copyKey = ValueKey('export-copy-share-code');

  /// Key of the "Save map PNG" row.
  static const saveKey = ValueKey('export-save-png');

  /// Key of the "Paste share code" row.
  static const pasteKey = ValueKey('export-paste-share-code');

  @override
  State<ExportMenu> createState() => _ExportMenuState();
}

class _ExportMenuState extends State<ExportMenu> {
  final _controller = MenuController();
  final _firstItem = FocusNode(debugLabel: 'Export menu first item');

  @override
  void dispose() {
    _firstItem.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_controller.isOpen) {
      _controller.close();
    } else {
      _controller.open();
    }
  }

  void _focusFirst() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.isOpen) _firstItem.requestFocus();
      });

  static ButtonStyle _itemStyle() => ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(180, 36)),
        maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 36)),
        padding:
            const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        textStyle: WidgetStatePropertyAll(GoogleFonts.getFont('Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: DelveText.interNormal)),
        foregroundColor: const WidgetStatePropertyAll(DelveColors.onSurface),
        iconColor: const WidgetStatePropertyAll(DelveColors.onSurfaceSoft),
        iconSize: const WidgetStatePropertyAll(16),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)
                ? DelveColors.controlRaised
                : const Color(0x00000000)),
        overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
        // Material menus show the click cursor on the web only; every other
        // desktop control shows it.
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DelveRadii.small)))),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );

  Widget _item({
    required Key key,
    required String label,
    required VoidCallback onPressed,
    DelveIcons? icon,
    FocusNode? focusNode,
  }) =>
      MenuItemButton(
        key: key,
        focusNode: focusNode,
        style: _itemStyle(),
        leadingIcon: SizedBox(
          width: 16,
          height: 16,
          child: icon == null ? null : DelveIcon(icon, size: 16),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    return MenuAnchor(
      controller: _controller,
      onOpen: _focusFirst,
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(DelveColors.surfaceContainer),
        surfaceTintColor: WidgetStatePropertyAll(Color(0x00000000)),
        shadowColor: WidgetStatePropertyAll(Color(0x66000000)),
        elevation: WidgetStatePropertyAll(8),
        padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(DelveRadii.control)),
          side: BorderSide(color: DelveColors.outlineStrong),
        )),
      ),
      menuChildren: [
        _item(
          key: ExportMenu.copyKey,
          label: 'Copy share code',
          icon: DelveIcons.copy,
          focusNode: _firstItem,
          onPressed: actions.onCopyShareCode,
        ),
        _item(
          key: ExportMenu.saveKey,
          label:
              widget.allFloors ? 'Save map PNG (this floor)' : 'Save map PNG',
          icon: DelveIcons.export,
          onPressed: actions.onSaveMapPng,
        ),
        if (widget.allFloors && actions.onSaveAllFloorsPng != null)
          _item(
            key: ExportMenu.saveAllKey,
            label: 'Save all floors (PNG)',
            icon: DelveIcons.export,
            onPressed: actions.onSaveAllFloorsPng!,
          ),
        Container(
          height: 1,
          margin: const EdgeInsets.symmetric(vertical: 4),
          color: DelveColors.outline,
        ),
        _item(
          key: ExportMenu.pasteKey,
          label: 'Paste share code',
          onPressed: actions.onPasteShareCode,
        ),
      ],
      builder: (context, controller, _) => DelveRaisedButton(
        label: 'Export',
        icon: const DelveIcon(DelveIcons.export),
        expanded: controller.isOpen,
        onPressed: _toggle,
      ),
    );
  }
}

/// The seed chip's place on a map started blank (Floors-Details.dc.html):
/// "Custom map" in mono 12.5 #C9D0DC, 36 px, padding 0 12, r10, a dashed
/// #2E3950 border on #131924. Not a button: there is no seed to copy.
class CustomMapLabel extends StatelessWidget {
  /// The label.
  const CustomMapLabel({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DashedRRectPainter(),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DelveColors.surface,
            borderRadius: BorderRadius.circular(DelveRadii.control),
          ),
          child: Text('Custom map',
              style: DelveText.mono(12.5, color: DelveColors.onSurfaceSoft)),
        ),
      );
}

class _DashedRRectPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5),
        const Radius.circular(DelveRadii.control));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = DelveColors.outlineStrong;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(
            metric.extractPath(d, math.min(d + 4, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter oldDelegate) => false;
}

Widget _maybeComingLater({required bool enabled, required Widget child}) =>
    enabled
        ? child
        : Tooltip(
            message: kComingLaterTooltip,
            excludeFromSemantics: true,
            child: child,
          );

/// "Dungeons | House rules" (Rules.dc.html lines 32-36, without its
/// Settings tab): gap 4, 36 px tabs with padding 0 12, r9, 13/600. The
/// [current] page sits on #1B2332 in #E8ECF3 (announced as selected); the
/// other is #A3ADBF and calls [onOther], or is drawn disabled with
/// [kComingLaterTooltip] when that is null.
///
/// The current tab is not interactive unless [onCurrent] is given (the
/// editor inside the landing's dungeon route, Landing-Details.dc.html):
/// then it is a selected button that calls it, with the hover wash, the
/// focus ring and the tooltip [kBackToAllDungeons], also read as its hint.
class _NavTabs extends StatelessWidget {
  const _NavTabs(
      {required this.current, required this.onOther, this.onCurrent});

  final DelvePage current;
  final VoidCallback? onOther;
  final VoidCallback? onCurrent;

  static String _label(DelvePage page) =>
      page == DelvePage.dungeons ? 'Dungeons' : 'House rules';

  Widget _tab(DelvePage page) {
    final label = _label(page);
    if (page == current && onCurrent != null) {
      return DelveTapTarget(
        key: const ValueKey('nav-tab-current'),
        onTap: onCurrent,
        selected: true,
        semanticLabel: label,
        semanticHint: kBackToAllDungeons,
        tooltip: kBackToAllDungeons,
        focusRadius: DelveRadii.toggle,
        builder: (context, state) => _NavTabBox(label: label, active: true),
      );
    }
    if (page == current) {
      return Semantics(
        container: true,
        selected: true,
        label: label,
        child: ExcludeSemantics(child: _NavTabBox(label: label, active: true)),
      );
    }
    return delveDisabledFade(
      enabled: onOther != null,
      child: DelveTapTarget(
        onTap: onOther,
        semanticLabel: label,
        // The tooltip is not read; the reason goes in the hint.
        semanticHint: onOther == null ? kComingLaterTooltip : null,
        selected: false,
        tooltip: onOther == null ? kComingLaterTooltip : null,
        // The tab text brightens on hover itself.
        hoverOverlay: false,
        focusRadius: DelveRadii.toggle,
        builder: (context, state) => _NavTabBox(
          label: label,
          active: false,
          hovered: state.hovered,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Main',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _tab(DelvePage.dungeons),
            const SizedBox(width: 4),
            _tab(DelvePage.houseRules),
          ],
        ),
      );
}

class _NavTabBox extends StatelessWidget {
  const _NavTabBox(
      {required this.label, required this.active, this.hovered = false});

  final String label;
  final bool active;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.labelMedium!;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? DelveColors.controlRaised : const Color(0x00000000),
        borderRadius: BorderRadius.circular(DelveRadii.toggle),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: base.copyWith(
          color: active || hovered
              ? DelveColors.onSurface
              : DelveColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A CSS `flex-wrap: wrap; align-items: center` row: children keep their
/// natural size, lines break greedily with [_RenderHeaderWrap.hGap]
/// between items and [_RenderHeaderWrap.vGap] between lines, and the child
/// at [flexIndex] is a spacer with a 20 px basis that takes the free space
/// of its line (pushing what follows to the right edge).
class _HeaderWrap extends MultiChildRenderObjectWidget {
  const _HeaderWrap({required this.flexIndex, required super.children});

  final int flexIndex;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeaderWrap(flexIndex);

  @override
  void updateRenderObject(
          BuildContext context, _RenderHeaderWrap renderObject) =>
      renderObject.flexIndex = flexIndex;
}

class _WrapParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeaderWrap extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WrapParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WrapParentData> {
  _RenderHeaderWrap(this._flexIndex);

  static const double hGap = 18;
  static const double vGap = 10;
  static const double flexBasis = 20;

  int _flexIndex;
  int get flexIndex => _flexIndex;
  set flexIndex(int v) {
    if (v == _flexIndex) return;
    _flexIndex = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WrapParentData) {
      child.parentData = _WrapParentData();
    }
  }

  List<RenderBox> get _kids {
    final out = <RenderBox>[];
    var child = firstChild;
    while (child != null) {
      out.add(child);
      child = childAfter(child);
    }
    return out;
  }

  Size _run(BoxConstraints constraints, {required bool dry}) {
    final maxW = constraints.maxWidth;
    final kids = _kids;
    final childConstraints = BoxConstraints(maxWidth: maxW);
    final sizes = <Size>[];
    for (var i = 0; i < kids.length; i++) {
      final child = kids[i];
      if (i == _flexIndex) {
        if (!dry) child.layout(BoxConstraints.tight(Size.zero));
        sizes.add(const Size(flexBasis, 0));
      } else if (dry) {
        sizes.add(child.getDryLayout(childConstraints));
      } else {
        child.layout(childConstraints, parentUsesSize: true);
        sizes.add(child.size);
      }
    }

    // Greedy line breaking, as flex-wrap does with `gap`.
    final lines = <List<int>>[];
    final lineWidths = <double>[];
    var current = <int>[];
    var width = 0.0;
    for (var i = 0; i < sizes.length; i++) {
      final w = sizes[i].width;
      if (current.isNotEmpty && width + hGap + w > maxW) {
        lines.add(current);
        lineWidths.add(width);
        current = <int>[];
        width = 0;
      }
      width += (current.isEmpty ? 0 : hGap) + w;
      current.add(i);
    }
    if (current.isNotEmpty) {
      lines.add(current);
      lineWidths.add(width);
    }

    var y = 0.0;
    var widest = 0.0;
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      final lineH =
          line.fold<double>(0, (h, i) => math.max(h, sizes[i].height));
      final extra = maxW.isFinite && line.contains(_flexIndex)
          ? math.max(0.0, maxW - lineWidths[l])
          : 0.0;
      var x = 0.0;
      for (final i in line) {
        if (!dry) {
          (kids[i].parentData! as _WrapParentData).offset =
              Offset(x, y + (lineH - sizes[i].height) / 2);
        }
        x += sizes[i].width + (i == _flexIndex ? extra : 0) + hGap;
      }
      widest = math.max(widest, lineWidths[l] + extra);
      y += lineH + (l < lines.length - 1 ? vGap : 0);
    }
    return constraints.constrain(Size(maxW.isFinite ? maxW : widest, y));
  }

  @override
  void performLayout() => size = _run(constraints, dry: false);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _run(constraints, dry: true);

  @override
  double computeMinIntrinsicWidth(double height) => _kids.fold(
      0, (w, c) => math.max(w, c.getMinIntrinsicWidth(double.infinity)));

  @override
  double computeMaxIntrinsicWidth(double height) {
    final kids = _kids;
    var w = 0.0;
    for (var i = 0; i < kids.length; i++) {
      w += i == _flexIndex
          ? flexBasis
          : kids[i].getMaxIntrinsicWidth(double.infinity);
    }
    return w + hGap * math.max(0, kids.length - 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _run(BoxConstraints(maxWidth: width), dry: true).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
