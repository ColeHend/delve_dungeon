import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/loot_calculator.dart';
import '../core/models.dart';
import 'delve_theme.dart';
import 'dungeon_map.dart';

/// Renders the dungeon map to PNG bytes, for "Save map PNG".
///
/// Paints [DungeonMapPainter] with no coordinates, no drop shadow and no
/// selection unless [selectedRoom] is given. [loot] pins items in the DM
/// [view]; [showBossMarker] draws the skull in the boss's room (DM view,
/// cells of 14 px or more), so pass `DungeonParams.showsBossMarker`, and
/// [bossRoomNumber] says which room that is (see
/// [DungeonMap.bossRoomNumber]; pass `Dungeon.finalRoom`'s number).
/// [roomLabel] is accepted for symmetry with [DungeonMap]; a PNG carries no
/// semantics, so it does not change the pixels.
///
/// [floorIndex] picks the stairs glyphs as [DungeonMap] does: "Stairs in"
/// on floor 0, "Stairs up" deeper, plus "Stairs down" wherever the layout
/// has them. [floorCount] is accepted for symmetry with [DungeonMap] (it
/// only changes that widget's semantic label).
///
/// The image is exactly `layout.width * cellSize * pixelRatio` by
/// `layout.height * cellSize * pixelRatio` pixels (rounded), for example
/// 1200 x 1200 for a 25 x 25 grid at the defaults. The painter's 2 px
/// wall-coloured rim lies outside the map rect, so it is clipped: the image
/// edges show the outer rock, not the rim. The generator keeps rooms off the
/// edge, so no wall or door is lost.
///
/// Uses [ui.Picture.toImage], which needs a running engine: in widget tests
/// call it inside `tester.runAsync`. Throws [ArgumentError] when [cellSize]
/// or [pixelRatio] is not positive.
Future<Uint8List> renderDungeonMapPng({
  required DungeonLayout layout,
  required MapPalette palette,
  required MapView view,
  LootResult? loot,
  bool showBossMarker = true,
  int? bossRoomNumber,
  int? selectedRoom,
  double cellSize = 24,
  double pixelRatio = 2,
  String Function(Room)? roomLabel,
  int floorIndex = 0,
  int floorCount = 1,
}) async {
  if (!(cellSize > 0)) {
    throw ArgumentError.value(cellSize, 'cellSize', 'must be positive');
  }
  if (!(pixelRatio > 0)) {
    throw ArgumentError.value(pixelRatio, 'pixelRatio', 'must be positive');
  }
  final size = Size(layout.width * cellSize, layout.height * cellSize);
  final width = (size.width * pixelRatio).round();
  final height = (size.height * pixelRatio).round();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
      recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  canvas.clipRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  canvas.scale(pixelRatio);
  DungeonMapPainter(
    layout: layout,
    cellSize: cellSize,
    palette: palette,
    view: view,
    selectedRoom: selectedRoom,
    loot: loot?.items ?? const [],
    showBossMarker: showBossMarker,
    bossRoomNumber: bossRoomNumber,
    roomLabel: roomLabel,
    floorIndex: floorIndex,
  ).paint(canvas, size);
  final picture = recorder.endRecording();

  final image = await picture.toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('The engine could not encode the map as PNG');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}
