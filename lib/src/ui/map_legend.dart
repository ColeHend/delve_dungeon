import 'package:flutter/material.dart';

import '../core/models.dart';
import 'delve_theme.dart';
import 'map_glyphs.dart';

/// The marks a [MapLegend] can explain. A one-floor map shows the six of
/// [MapLegend.defaultEntries]; deeper floors swap "Stairs in" for "Stairs
/// up" and add "Stairs down" ([MapLegend.entriesFor]).
enum MapLegendEntry {
  door('Door'),
  locked('Locked'),
  secretDoor('Secret door'),
  trap('Trap'),
  stairs('Stairs in'),
  stairsUp('Stairs up'),
  stairsDown('Stairs down'),
  loot('Loot, colored by rarity');

  const MapLegendEntry(this.label);

  /// Text next to the swatch, as in Main.dc.html.
  final String label;
}

/// The key under the desktop map (Main.dc.html, after the map well): 26x18
/// paper swatches drawn with [MapGlyphs] and their labels, then the DM-only
/// note.
class MapLegend extends StatelessWidget {
  /// Creates the legend in [palette]'s paper and wall colours
  /// (Main.dc.html). For a floor of a multi-floor dungeon pass
  /// [entriesFor] as [entries] (Floors-Details.dc.html).
  const MapLegend({
    super.key,
    this.palette = MapPalette.classicBlue,
    this.showDmNote = true,
    this.trailing = const [],
    this.entries = defaultEntries,
  });

  /// The six marks of a one-floor map, in the artboard's order.
  static const defaultEntries = [
    MapLegendEntry.door,
    MapLegendEntry.locked,
    MapLegendEntry.secretDoor,
    MapLegendEntry.trap,
    MapLegendEntry.stairs,
    MapLegendEntry.loot,
  ];

  /// The marks for floor [floorIndex] of [floorCount] showing [layout]:
  /// [defaultEntries] for one floor; otherwise the floor's way in ("Stairs
  /// in" on the top floor, "Stairs up" below it) in place of the stairs,
  /// followed by "Stairs down" when [layout] has stairs down.
  static List<MapLegendEntry> entriesFor(DungeonLayout layout,
      {int floorIndex = 0, int floorCount = 1}) {
    if (floorCount <= 1) return defaultEntries;
    return [
      for (final e in defaultEntries)
        if (e == MapLegendEntry.stairs) ...[
          floorIndex == 0 ? MapLegendEntry.stairs : MapLegendEntry.stairsUp,
          if (layout.stairsDown != null) MapLegendEntry.stairsDown,
        ] else
          e,
    ];
  }

  /// The marks shown, in order.
  final List<MapLegendEntry> entries;

  /// Paper and wall colours of the swatches.
  final MapPalette palette;

  /// Extra items flowing after the note in the same wrap (the desktop map
  /// pane puts its map style picker here, so it takes no line of its own).
  final List<Widget> trailing;

  /// Shows "DM view only: traps, loot, secret and locked doors".
  final bool showDmNote;

  /// The note at the end of the legend, copied from Main.dc.html.
  static const dmNote = 'DM view only: traps, loot, secret and locked doors';

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodySmall ?? const TextStyle();
    final label =
        base.copyWith(fontSize: 12, color: DelveColors.onSurfaceVariant);
    return Wrap(
      spacing: 18,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final entry in entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size(26, 18),
                painter: MapLegendSwatchPainter(entry, palette),
              ),
              const SizedBox(width: 7),
              Text(entry.label, style: label),
            ],
          ),
        if (showDmNote)
          Text(dmNote, style: label.copyWith(color: DelveColors.muted)),
        ...trailing,
      ],
    );
  }
}

/// Paints one 26x18 legend swatch: a paper box with radius 4 and the mark
/// at the size Main.dc.html's legend uses.
class MapLegendSwatchPainter extends CustomPainter {
  /// Creates the swatch for [entry] (Main.dc.html legend).
  const MapLegendSwatchPainter(this.entry, this.palette);

  final MapLegendEntry entry;
  final MapPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final c = box.center;
    if (entry == MapLegendEntry.secretDoor) {
      // The whole swatch is the badge: S at 11 px.
      MapGlyphs.secretDoor(canvas, box, palette,
          fontSize: 11, radius: DelveRadii.mapLabel);
      return;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(DelveRadii.mapLabel)),
      Paint()..color = palette.paper,
    );
    switch (entry) {
      case MapLegendEntry.door:
        MapGlyphs.door(
            canvas, Rect.fromCenter(center: c, width: 14, height: 7), palette);
      case MapLegendEntry.locked:
        MapGlyphs.lockedDoor(
            canvas, Rect.fromCenter(center: c, width: 14, height: 7), palette);
      case MapLegendEntry.trap:
        MapGlyphs.trap(canvas, c, 12, fontSize: 8);
      case MapLegendEntry.stairs:
        MapGlyphs.stairs(
            canvas, Rect.fromCenter(center: c, width: 12, height: 12), palette);
      case MapLegendEntry.stairsUp:
        MapGlyphs.stairsUp(
            canvas, Rect.fromCenter(center: c, width: 12, height: 12), palette);
      case MapLegendEntry.stairsDown:
        MapGlyphs.stairsDown(
            canvas, Rect.fromCenter(center: c, width: 12, height: 12), palette);
      case MapLegendEntry.loot:
        MapGlyphs.lootGem(canvas, c, 8, Rarity.uncommon.color, palette);
      case MapLegendEntry.secretDoor:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant MapLegendSwatchPainter oldDelegate) =>
      oldDelegate.entry != entry || oldDelegate.palette != palette;
}
