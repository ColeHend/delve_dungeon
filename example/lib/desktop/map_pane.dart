import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// The desktop editor's centre column (Main.dc.html lines 115-168, the
/// `<main>` element): dungeon name and meta line with the DM view | Players
/// toggle and the zoom group, the map in its well, then the legend and a
/// map style picker.
///
/// Padding 18 24 20 and a 14 px gap between the three blocks (line 115).
/// Reads everything from the [DungeonScope] session.
///
/// Works with either height constraint: with a bounded height the well
/// takes the room left between the title row and the legend (shrinking to
/// the map when it fits) and scrolls inside; with an unbounded height (the
/// pane inside a scroll view) the well is as tall as the map.
class MapPane extends StatelessWidget {
  /// Creates the pane; it reads the session from [DungeonScope].
  const MapPane({super.key});

  /// Key of the [DungeonMap] (tests read its cell size).
  static const mapKey = ValueKey('desktop-map');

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

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final d = session.dungeon;
    final cell = cellSizeFor(d.layout, session.zoom);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
      child: LayoutBuilder(builder: (context, constraints) {
        final title = _TitleRow(session: session);
        Widget well = _Well(session: session, cell: cell);
        if (constraints.hasBoundedHeight) {
          // Shrink-wrap the well to the map (border, padding, letter row,
          // cells; the rim is painted in the padding, as the artboard's
          // box-shadow takes no space), never past the space left.
          final natural = 2 +
              2 * wellPadding +
              DungeonMap.gutterTop +
              d.layout.height * cell;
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
            const SizedBox(height: 14),
            well,
            const SizedBox(height: 14),
            _LegendRow(session: session),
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
            Text(
              d.meta,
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
class _Well extends StatelessWidget {
  const _Well({required this.session, required this.cell});

  final DungeonSession session;
  final double cell;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final layout = d.layout;
    final map = DungeonMap(
      key: MapPane.mapKey,
      layout: layout,
      cellSize: cell,
      palette: session.palette,
      view: session.view,
      selectedRoom: session.selectedRoom,
      loot: d.loot.items,
      showBossMarker: d.params.showsBossMarker,
      bossRoomNumber: d.finalRoom?.number,
      showCoordinates: true,
      elevated: true,
      roomLabel: d.roomLabel,
      // Line 141: role="img" aria-label="Dungeon map: {{meta}}".
      semanticLabel: 'Dungeon map: ${d.meta}',
      // Line 155: picking a room selects it and opens the Rooms tab.
      onRoomTap: (r) => session.selectRoom(r.number, openRoomsTab: true),
    );
    return MapWell(
      padding: const EdgeInsets.all(MapPane.wellPadding),
      child: Stack(
        children: [
          map,
          // Click cursor over each room (the artboard's room buttons).
          // Translucent regions: taps fall through to the map.
          for (final room in layout.rooms)
            Positioned(
              left: DungeonMap.gutterLeft + room.x * cell,
              top: DungeonMap.gutterTop + room.y * cell,
              width: room.width * cell,
              height: room.height * cell,
              child: const MouseRegion(
                opaque: false,
                cursor: SystemMouseCursors.click,
              ),
            ),
        ],
      ),
    );
  }
}

/// The legend (Main.dc.html lines 158-166: wrap, gap 8 18, 12 px #A3ADBF)
/// and the map style picker. The artboard has no visible picker (its map
/// style is a canvas prop, line 244), so the picker flows as the legend's
/// last item: at 1440x940 it shares the note's line and the editor still
/// fits without scrolling, as the artboard does.
class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.session});

  final DungeonSession session;

  // Line 165: the DM-only note is part of the legend in both views; it
  // explains which marks the players view leaves out.
  @override
  Widget build(BuildContext context) => MapLegend(
        palette: session.palette,
        trailing: [_MapStylePicker(session: session)],
      );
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
