import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/edit_details.dart' as edit;
import '../app/session.dart';
import 'editor_focus.dart';

/// The desktop editor's centre column (Main.dc.html lines 115-168, the
/// `<main>` element; Main-Floors.dc.html and Main-Draw.dc.html): dungeon
/// name and meta line with the floor tabs (several floors), the DM view |
/// Players toggle and the zoom group; a tool hint strip while a drawing
/// tool is active; the map editor in its well; then the legend and a map
/// style picker.
///
/// Padding 18 24 20 and a 14 px gap between the blocks (line 115). Reads
/// everything from the [DungeonScope] session.
///
/// Works with either height constraint: with a bounded height the well
/// takes the room left between the title row and the legend (shrinking to
/// the map when it fits) and scrolls inside; with an unbounded height (the
/// pane inside a scroll view) the well is as tall as the map.
class MapPane extends StatefulWidget {
  /// Creates the pane; it reads the session from [DungeonScope].
  const MapPane({super.key});

  /// Key of the [DungeonMap] (tests read its cell size).
  static const mapKey = ValueKey('desktop-map');

  /// Key of the [DungeonMapEditor] around it.
  static const editorKey = ValueKey('desktop-map-editor');

  /// Key of the Floor 1 | Floor 2 | … tabs.
  static const floorTabsKey = ValueKey('floor-tabs');

  /// Key of the tool hint strip.
  static const toolHintKey = ValueKey('tool-hint');

  /// Key of the Place stairs Up | Down choice in the hint strip.
  static const stairsDirectionKey = ValueKey('stairs-direction');

  /// Key of the map style picker.
  static const paletteKey = ValueKey('map-style');

  /// The well's padding (Main.dc.html line 132: `padding: 16px`).
  static const wellPadding = 16.0;

  /// Map cell size for [layout] at [zoom], the artboard's formula
  /// (Main.dc.html line 352): `clamp(8, 40, round(floor(640 / max(W, H))
  /// * zoom))`. A 25 x 25 grid gives 19, 25, 31 and 38 px at 75, 100, 125
  /// and 150 %.
  static double cellSizeFor(DungeonLayout layout, double zoom) {
    final base = (640 / math.max(layout.width, layout.height)).floor();
    // Dart's round() takes halves away from zero, as JS Math.round does
    // for the positive values here (37.5 -> 38).
    return (base * zoom).round().clamp(8, 40).toDouble();
  }

  /// The stairs Place stairs puts down on floor [floorIndex] of [dungeon]
  /// before the user picks: down when that floor has a floor below and no
  /// stairs down yet, else up.
  static StairsDirection defaultStairsDirection(
          Dungeon dungeon, int floorIndex) =>
      edit.defaultStairsDirection(dungeon, floorIndex);

  /// The hint strip's sentence for [tool] (Main-Draw.dc.html).
  static String toolHint(DelveTool tool) => switch (tool) {
        DelveTool.select => 'Click to select; drag a room to move it',
        DelveTool.drawRoom => 'Drag on the map to draw a room',
        DelveTool.drawCorridor => 'Drag square by square to draw a corridor',
        DelveTool.placeDoor =>
          'Click a wall to add a door; click it again to change its type',
        DelveTool.placeTrap => 'Click a square to add or remove a trap',
        DelveTool.placeStairs => 'Click a floor square to place stairs',
        DelveTool.erase =>
          'Click to remove what is there; drag to erase corridor',
      };

  @override
  State<MapPane> createState() => _MapPaneState();
}

class _MapPaneState extends State<MapPane> {
  // The Up | Down pick for Place stairs: the user's, or the default for
  // the floor when the tool was picked. Reset when the tool or the floor
  // changes.
  StairsDirection? _stairsChoice;
  DelveTool? _lastTool;
  int? _lastFloor;
  FocusNode? _ownMapNode;

  @override
  void dispose() {
    _ownMapNode?.dispose();
    super.dispose();
  }

  FocusNode get _mapNode =>
      EditorFocus.maybeOf(context)?.mapNode ??
      (_ownMapNode ??=
          FocusNode(debugLabel: 'Map editor', skipTraversal: true));

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final d = session.dungeon;
    final floorIndex = session.floorIndex.clamp(0, d.floors.length - 1);
    if (session.tool != _lastTool || floorIndex != _lastFloor) {
      // The default is fixed when Place stairs is picked (or the floor
      // changes), so placing stairs down does not flip the next tap to up.
      _stairsChoice = session.tool == DelveTool.placeStairs
          ? MapPane.defaultStairsDirection(d, floorIndex)
          : null;
      _lastTool = session.tool;
      _lastFloor = floorIndex;
    }
    final stairs =
        _stairsChoice ?? MapPane.defaultStairsDirection(d, floorIndex);
    final layout = d.floors[floorIndex];
    final cell = MapPane.cellSizeFor(layout, session.zoom);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
      child: LayoutBuilder(builder: (context, constraints) {
        final title = _TitleRow(session: session);
        Widget well = _Well(
          session: session,
          cell: cell,
          floorIndex: floorIndex,
          stairsDirection: stairs,
          focusNode: _mapNode,
        );
        if (constraints.hasBoundedHeight) {
          // Shrink-wrap the well to the map (border, padding, letter row,
          // cells; the rim is painted in the padding, as the artboard's
          // box-shadow takes no space), never past the space left.
          final natural = 2 +
              2 * MapPane.wellPadding +
              DungeonMap.gutterTop +
              layout.height * cell;
          well = Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: natural),
              child: well,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            title,
            if (session.tool != DelveTool.select) ...[
              const SizedBox(height: 10),
              _ToolHint(
                tool: session.tool,
                stairsDirection: stairs,
                onStairsDirection: (s) => setState(() => _stairsChoice = s),
              ),
              const SizedBox(height: 10),
            ] else
              const SizedBox(height: 14),
            well,
            const SizedBox(height: 14),
            _LegendRow(session: session, floorIndex: floorIndex),
          ],
        );
      }),
    );
  }
}

/// Name, meta and the view and zoom controls (Main.dc.html lines 116-131):
/// a wrapping row, items aligned to the bottom, space between, gap 12. The
/// name is [DungeonSession.displayName]: a saved entry's title, else the
/// generated name.
class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 12,
      children: [
        // Lines 117-120: column, gap 4.
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Live: Generate replaces the name, and the new one is read
            // out while focus stays on the button.
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                session.displayName,
                key: const ValueKey('dungeon-name'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: DelveText.dungeonTitle(),
              ),
            ),
            const SizedBox(height: 4),
            // Main-Floors.dc.html: with several floors the line is the
            // floor-aware summary without the grid ("CR 6 · Large · 3
            // floors · 24 rooms · Horde"); one floor keeps the grid.
            Text(
              d.floors.length > 1 ? d.summary : d.meta,
              key: const ValueKey('dungeon-meta'),
              style: DelveText.mono(12.5, color: DelveColors.onSurfaceVariant),
            ),
          ],
        ),
        // Lines 121-130: wrap, centred, gap 10.
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Main-Floors.dc.html: the floor tabs come first, several
            // floors only.
            if (d.floors.length > 1)
              DelveSegmented<int>(
                key: MapPane.floorTabsKey,
                segments: [
                  for (var i = 0; i < d.floors.length; i++)
                    DelveSegment(i, 'Floor ${i + 1}'),
                ],
                selected: session.floorIndex,
                onChanged: session.setFloor,
              ),
            DelveSegmented<MapView>(
              key: const ValueKey('map-view'),
              segments: const [
                DelveSegment(MapView.dm, 'DM view'),
                DelveSegment(MapView.players, 'Players'),
              ],
              selected: session.view,
              onChanged: session.setView,
            ),
            ZoomControl(
              key: const ValueKey('zoom-control'),
              label: session.zoomLabel,
              onZoomOut: session.canZoomOut ? session.zoomOut : null,
              onReset: session.resetZoom,
              onZoomIn: session.canZoomIn ? session.zoomIn : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// The map well (Main.dc.html lines 132-157): `overflow: auto`, r14,
/// #0A0E14, 1 px #1D2534, padding 16, map centred, with the coordinate
/// gutter, the drop shadow and a "Select room N" target per room.
///
/// The map is a [DungeonMapEditor] for the floor on screen: the session's
/// tool and selection drive it, its edits go through
/// [DungeonSession.edit] (a refusal shows in a snack bar and is read out)
/// and it sets the mouse cursor. A pointer down focuses [focusNode], so the
/// map shortcuts work after a click.
class _Well extends StatelessWidget {
  const _Well({
    required this.session,
    required this.cell,
    required this.floorIndex,
    required this.stairsDirection,
    required this.focusNode,
  });

  final DungeonSession session;
  final double cell;
  final int floorIndex;
  final StairsDirection stairsDirection;
  final FocusNode focusNode;

  void _select(MapSelection? s) {
    if (s is RoomSelection) {
      // Line 155: picking a room selects it and opens the Rooms tab.
      session.selectRoom(s.number, openRoomsTab: true);
    } else {
      session.select(s);
      // A door, trap or stairs opens its card, which lives on the Rooms
      // tab (Main-Edit-Details.dc.html).
      if (s != null) session.setInspectorTab(InspectorTab.rooms);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final count = d.floors.length;
    final layout = d.floors[floorIndex];
    final finalRoom = d.finalRoom;
    final editor = DungeonMapEditor(
      key: MapPane.editorKey,
      mapKey: MapPane.mapKey,
      layout: layout,
      tool: session.tool,
      selection: session.selection,
      floorIndex: floorIndex,
      floorCount: count,
      view: session.view,
      cellSize: cell,
      showCoordinates: true,
      palette: session.palette,
      stairsDirection: stairsDirection,
      // Only on the final room's floor: a floor without an end room or
      // stairs down would otherwise get a skull on its last room.
      showBossMarker: d.params.showsBossMarker &&
          finalRoom != null &&
          d.floorOf(finalRoom.number) == floorIndex,
      bossRoomNumber:
          finalRoom != null && d.floorOf(finalRoom.number) == floorIndex
              ? finalRoom.number
              : null,
      loot: [
        for (final item in d.loot.items)
          if (d.floorOf(item.roomNumber) == floorIndex) item,
      ],
      elevated: true,
      roomLabel: d.roomLabel,
      // Line 141: role="img" aria-label="Dungeon map: {{meta}}".
      semanticLabel: count > 1
          ? 'Dungeon map, floor ${floorIndex + 1} of $count: ${d.meta}'
          : 'Dungeon map: ${d.meta}',
      onEdit: (op) => runEdit(context, session, op),
      onSelect: _select,
      onRefused: (reason) => showEditRefusal(context, reason),
    );
    return MapWell(
      padding: const EdgeInsets.all(MapPane.wellPadding),
      child: Focus(
        focusNode: focusNode,
        includeSemantics: false,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            if (!EditorFocus.holds(focusNode)) focusNode.requestFocus();
          },
          child: editor,
        ),
      ),
    );
  }
}

/// The strip under the title row while a drawing tool is active
/// (Main-Draw.dc.html): one calm line on #10151F, r9, a #232C3D border,
/// at least 30 tall, 12.5 px #C9D0DC: the tool's hint in #E8ECF3, then
/// "Esc to stop" and "Shift+arrows resize the selection" with key caps.
/// With Place stairs it holds a small Up | Down choice.
class _ToolHint extends StatelessWidget {
  const _ToolHint({
    required this.tool,
    required this.stairsDirection,
    required this.onStairsDirection,
  });

  final DelveTool tool;
  final StairsDirection stairsDirection;
  final ValueChanged<StairsDirection> onStairsDirection;

  static const _dot = ExcludeSemantics(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: Text('·', style: TextStyle(color: DelveColors.hintSeparator)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(const TextStyle(
        fontSize: 12.5, height: 1.4, color: DelveColors.onSurfaceSoft));
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: MapPane.toolHintKey,
        constraints: const BoxConstraints(minHeight: 30),
        padding: EdgeInsets.symmetric(
            horizontal: 12, vertical: tool == DelveTool.placeStairs ? 0 : 3),
        decoration: BoxDecoration(
          color: DelveColors.bar,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: DelveColors.outline),
        ),
        child: DefaultTextStyle(
          style: base,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              ExcludeSemantics(
                child: DelveIcon(DelveIcons.values.byName(tool.name),
                    size: 15, color: DelveColors.primary),
              ),
              const SizedBox(width: 10),
              Text(MapPane.toolHint(tool),
                  style: const TextStyle(
                      color: DelveColors.onSurface,
                      fontWeight: FontWeight.w500)),
              if (tool == DelveTool.placeStairs) ...[
                const SizedBox(width: 10),
                DelveSegmented<StairsDirection>(
                  key: MapPane.stairsDirectionKey,
                  height: 20,
                  segments: const [
                    DelveSegment(StairsDirection.up, 'Up',
                        semanticLabel: 'Stairs up'),
                    DelveSegment(StairsDirection.down, 'Down',
                        semanticLabel: 'Stairs down'),
                  ],
                  selected: stairsDirection,
                  onChanged: onStairsDirection,
                ),
              ],
              _dot,
              Semantics(
                label: 'Escape to stop',
                excludeSemantics: true,
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  _Kbd('Esc'),
                  Text(' to stop'),
                ]),
              ),
              _dot,
              Semantics(
                label: 'Shift and arrows resize the selection',
                excludeSemantics: true,
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  _Kbd('Shift'),
                  Text('+'),
                  _Kbd('arrows'),
                  Text(' resize the selection'),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A key cap in the hint strip: mono 11, padding 0 5, r4, #2E3950 border on
/// #0F141D.
class _Kbd extends StatelessWidget {
  const _Kbd(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: Text(label,
            style: DelveText.mono(11, color: DelveColors.onSurfaceSoft)),
      );
}

/// The legend (Main.dc.html lines 158-166: wrap, gap 8 18, 12 px #A3ADBF)
/// and the map style picker. The artboard has no visible picker (its map
/// style is a canvas prop, line 244), so the picker flows as the legend's
/// last item: at 1440x940 it shares the note's line and the editor still
/// fits without scrolling, as the artboard does.
class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.session, required this.floorIndex});

  final DungeonSession session;
  final int floorIndex;

  // Line 165: the DM-only note is part of the legend in both views; it
  // explains which marks the players view leaves out. A floor of several
  // shows its own stairs (Floors-Details.dc.html).
  @override
  Widget build(BuildContext context) {
    final floors = session.dungeon.floors;
    // While a drawing tool is active the hint strip takes a line over the
    // map, so the legend gives one back: just its marks, on one line at
    // 1440 (Main-Draw.dc.html shows no legend at all). The note and the
    // map style picker return with Select.
    final drawing = session.tool != DelveTool.select;
    return MapLegend(
      palette: session.palette,
      entries: MapLegend.entriesFor(floors[floorIndex],
          floorIndex: floorIndex, floorCount: floors.length),
      showDmNote: !drawing,
      trailing: drawing ? const [] : [_MapStylePicker(session: session)],
    );
  }
}

/// "Map style" label and a compact Classic blue | Parchment | Night
/// toggle ([MapPalette.all]; the artboard's `mapStyle` prop, line 244).
class _MapStylePicker extends StatelessWidget {
  const _MapStylePicker({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: 'Map style',
        explicitChildNodes: true,
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const ExcludeSemantics(
              child: Text('Map style',
                  style: TextStyle(
                      fontSize: 12, color: DelveColors.onSurfaceVariant)),
            ),
            DelveSegmented<MapPalette>(
              key: MapPane.paletteKey,
              height: 26,
              segments: [
                for (final p in MapPalette.all) DelveSegment(p, p.name),
              ],
              selected: session.palette,
              onChanged: session.setPalette,
            ),
          ],
        ),
      );
}
