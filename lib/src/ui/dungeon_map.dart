import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/dungeon_generator.dart' show columnLabel;
import '../core/loot_calculator.dart';
import '../core/models.dart';
import 'delve_theme.dart';

/// The DM view shows traps, loot, secret doors and which doors are locked.
/// The players view hides all of that.
enum MapView { dm, players }

/// The dungeon map as a widget. Tap a room to get it back in [onRoomTap].
///
/// Wrap it in an `InteractiveViewer` for pinch zoom on phones.
class DungeonMap extends StatelessWidget {
  const DungeonMap({
    super.key,
    required this.layout,
    this.cellSize = 24,
    this.palette = MapPalette.classicBlue,
    this.view = MapView.dm,
    this.selectedRoom,
    this.loot = const [],
    this.showBossMarker = false,
    this.showCoordinates = false,
    this.onRoomTap,
  });

  final DungeonLayout layout;

  /// Pixels per 5 ft square.
  final double cellSize;
  final MapPalette palette;
  final MapView view;

  /// Number of the highlighted room, if any.
  final int? selectedRoom;

  /// Items to pin on the map in the DM view.
  final List<LootItem> loot;

  /// Draws a skull in the ending room (DM view).
  final bool showBossMarker;

  /// Letters across the top and numbers down the side, for calling squares
  /// at the table ("move to K12").
  final bool showCoordinates;
  final ValueChanged<Room>? onRoomTap;

  static const double gutterLeft = 26;
  static const double gutterTop = 20;

  @override
  Widget build(BuildContext context) {
    final left = showCoordinates ? gutterLeft : 0.0;
    final top = showCoordinates ? gutterTop : 0.0;
    final tap = onRoomTap;
    return Semantics(
      label: 'Dungeon map, ${layout.placedRooms} rooms on a '
          '${layout.width} by ${layout.height} grid',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: tap == null
            ? null
            : (details) {
                final p = details.localPosition;
                final room = layout.roomAt(
                  ((p.dx - left) / cellSize).floor(),
                  ((p.dy - top) / cellSize).floor(),
                );
                if (room != null) tap(room);
              },
        child: CustomPaint(
          size: Size(
            left + layout.width * cellSize,
            top + layout.height * cellSize,
          ),
          painter: DungeonMapPainter(
            layout: layout,
            cellSize: cellSize,
            palette: palette,
            view: view,
            selectedRoom: selectedRoom,
            loot: loot,
            showBossMarker: showBossMarker,
            showCoordinates: showCoordinates,
            offset: Offset(left, top),
          ),
        ),
      ),
    );
  }
}

/// Paints a [DungeonLayout] in the old-school module style: solid rock,
/// floor on a 5 ft grid, thick walls, door blocks, numbered rooms.
class DungeonMapPainter extends CustomPainter {
  DungeonMapPainter({
    required this.layout,
    required this.cellSize,
    this.palette = MapPalette.classicBlue,
    this.view = MapView.dm,
    this.selectedRoom,
    this.loot = const [],
    this.showBossMarker = false,
    this.showCoordinates = false,
    this.offset = Offset.zero,
  });

  final DungeonLayout layout;
  final double cellSize;
  final MapPalette palette;
  final MapView view;
  final int? selectedRoom;
  final List<LootItem> loot;
  final bool showBossMarker;
  final bool showCoordinates;

  /// Top-left corner of the map inside the canvas (room for coordinates).
  final Offset offset;

  static const _pinOutline = Color(0xFF0F1E33);
  static const _coordinateColor = Color(0xFF7C879D);
  static const _selectionGlow = Color(0x47E2A84B);

  @override
  void paint(Canvas canvas, Size size) {
    final s = cellSize;
    final dm = view == MapView.dm;
    if (showCoordinates) _paintCoordinates(canvas);

    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    final number = selectedRoom;
    final selected = number == null ? null : layout.roomByNumberOrNull(number);

    _paintCells(canvas, selected);
    _paintWalls(canvas);
    _paintDoors(canvas, dm);
    _paintStairs(canvas);
    if (dm) _paintTraps(canvas);
    if (selected != null) _paintSelection(canvas, selected);
    if (dm) _paintLoot(canvas);
    _paintLabels(canvas, selected);
    if (dm && showBossMarker && s >= 14 && layout.rooms.isNotEmpty) {
      final end = layout.endingRoom;
      _paintSkull(
        canvas,
        Offset((end.x + end.width / 2) * s - 7, (end.y + end.height / 2) * s + 11),
        14,
      );
    }
    canvas.restore();
  }

  void _paintCells(Canvas canvas, Room? selected) {
    final s = cellSize;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, layout.width * s, layout.height * s),
      Paint()..color = palette.rock,
    );
    final floor = Paint()..color = palette.paper;
    final selectedFloor = Paint()..color = palette.selectedFloor;
    final floorGrid = Paint()..color = palette.grid;
    final rockGrid = Paint()..color = palette.rockGrid;
    for (var y = 0; y < layout.height; y++) {
      for (var x = 0; x < layout.width; x++) {
        final v = layout.cellAt(x, y);
        final isFloor = v != DungeonLayout.rockCell;
        final left = x * s;
        final top = y * s;
        if (isFloor) {
          final inSelection = selected != null && v == selected.index;
          canvas.drawRect(
              Rect.fromLTWH(left, top, s, s), inSelection ? selectedFloor : floor);
        }
        final line = isFloor ? floorGrid : rockGrid;
        canvas.drawRect(Rect.fromLTWH(left + s - 1, top, 1, s), line);
        canvas.drawRect(Rect.fromLTWH(left, top + s - 1, s, 1), line);
      }
    }
  }

  void _paintWalls(Canvas canvas) {
    final s = cellSize;
    final ww = s >= 18 ? 3.0 : 2.0;
    final paint = Paint()..color = palette.wall;
    for (final w in layout.walls) {
      final length = (w.to - w.from) * s + ww;
      final rect = w.horizontal
          ? Rect.fromLTWH(w.from * s - ww / 2, w.at * s - ww / 2, length, ww)
          : Rect.fromLTWH(w.at * s - ww / 2, w.from * s - ww / 2, ww, length);
      canvas.drawRect(rect, paint);
    }
  }

  void _paintDoors(Canvas canvas, bool dm) {
    final s = cellSize;
    final depth = math.max(5.0, (s * 0.34).roundToDouble());
    final fill = Paint()..color = palette.paper;
    final lockedFill = Paint()..color = palette.wall;
    final border = Paint()
      ..color = palette.wall
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final o in layout.openings.values) {
      if (o.type == DoorType.door || o.type == DoorType.locked) {
        final rect = o.vertical
            ? Rect.fromLTWH(o.x * s - depth / 2, o.y * s, depth, s)
            : Rect.fromLTWH(o.x * s, o.y * s - depth / 2, s, depth);
        final locked = o.type == DoorType.locked && dm;
        canvas.drawRect(rect, locked ? lockedFill : fill);
        canvas.drawRect(rect.deflate(1), border);
      } else if (o.type == DoorType.secret && dm) {
        final center = o.vertical
            ? Offset(o.x * s, o.y * s + s / 2)
            : Offset(o.x * s + s / 2, o.y * s);
        final box = Rect.fromCenter(center: center, width: 12, height: 14);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(2)),
          Paint()..color = palette.paper,
        );
        _text(canvas, 'S', _label(10, palette.wall), center);
      }
    }
  }

  void _paintStairs(Canvas canvas) {
    if (layout.rooms.isEmpty) return;
    final s = cellSize;
    final inset = s >= 18 ? 3.0 : 2.0;
    final step = s >= 18 ? 5.0 : 4.0;
    final box = Rect.fromLTWH(
      layout.stairs.x * s + inset,
      layout.stairs.y * s + inset,
      s - inset * 2,
      s - inset * 2,
    );
    final paint = Paint()..color = palette.wall;
    for (var x = box.left; x + 2 <= box.right; x += step) {
      canvas.drawRect(Rect.fromLTWH(x, box.top, 2, box.height), paint);
    }
  }

  void _paintTraps(Canvas canvas) {
    final s = cellSize;
    final side = math.max(8.0, (s * 0.6).roundToDouble());
    final stroke = Paint()
      ..color = DelveColors.trap
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final style = _label(math.max(7.0, (s * 0.4).roundToDouble()), DelveColors.trap);
    for (final t in layout.traps) {
      final center = Offset((t.x + 0.5) * s, (t.y + 0.5) * s);
      final rect = Rect.fromCenter(center: center, width: side, height: side);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(0.75), const Radius.circular(2)),
        stroke,
      );
      _text(canvas, 'T', style, center);
    }
  }

  void _paintSelection(Canvas canvas, Room room) {
    final s = cellSize;
    final rect = Rect.fromLTWH(
      room.x * s - 4,
      room.y * s - 4,
      room.width * s + 8,
      room.height * s + 8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(6)),
      Paint()
        ..color = _selectionGlow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(4)),
      Paint()
        ..color = DelveColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  /// Loot pins fill each room's top row from the right, then the next row.
  void _paintLoot(Canvas canvas) {
    final s = cellSize;
    final perRoom = <int, int>{};
    for (final item in loot) {
      final room = layout.roomByNumberOrNull(item.roomNumber);
      if (room == null) continue;
      final k = perRoom[item.roomNumber] ?? 0;
      perRoom[item.roomNumber] = k + 1;
      final center = Offset(
        (room.x + room.width - 1 - (k % room.width) + 0.5) * s,
        (room.y + k ~/ room.width + 0.5) * s,
      );
      final side =
          math.max(7.0, (s * 0.4).roundToDouble()) + (item.isTopPrize ? 2 : 0);
      _paintDiamond(canvas, center, side, item.rarity.color, ring: item.isTopPrize);
    }
  }

  void _paintDiamond(Canvas canvas, Offset center, double side, Color color,
      {bool ring = false}) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.pi / 4);
    final rect = Rect.fromCenter(center: Offset.zero, width: side, height: side);
    if (ring) {
      canvas.drawRect(rect.inflate(3.5), Paint()..color = color);
      canvas.drawRect(rect.inflate(2), Paint()..color = palette.paper);
    }
    canvas.drawRect(rect, Paint()..color = color);
    canvas.drawRect(
      rect.deflate(0.75),
      Paint()
        ..color = _pinOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();
  }

  void _paintLabels(Canvas canvas, Room? selected) {
    final s = cellSize;
    final big = s >= 20;
    final pillHeight = big ? 18.0 : 15.0;
    final pillMinWidth = big ? 20.0 : 16.0;
    for (final room in layout.rooms) {
      final isSelected = selected != null && room.index == selected.index;
      final painter = TextPainter(
        text: TextSpan(
          text: '${room.number}',
          style: _label(big ? 12 : 10,
              isSelected ? DelveColors.onPrimary : palette.wall),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final center = Offset(
        (room.x + room.width / 2) * s,
        (room.y + room.height / 2) * s,
      );
      final pill = Rect.fromCenter(
        center: center,
        width: math.max(pillMinWidth, painter.width + 6),
        height: pillHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, const Radius.circular(4)),
        Paint()..color = isSelected ? DelveColors.primary : palette.paper,
      );
      painter.paint(canvas,
          Offset(center.dx - painter.width / 2, center.dy - painter.height / 2));
      painter.dispose();
    }
  }

  void _paintSkull(Canvas canvas, Offset topLeft, double size) {
    final stroke = Paint()
      ..color = DelveColors.trap
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fill = Paint()..color = DelveColors.trap;
    final c = Offset(topLeft.dx + size / 2, topLeft.dy + size * 0.42);
    canvas.drawCircle(c, size * 0.34, stroke);
    canvas.drawRect(
      Rect.fromLTWH(c.dx - size * 0.2, c.dy + size * 0.3, size * 0.4, size * 0.22),
      stroke,
    );
    canvas.drawCircle(Offset(c.dx - size * 0.13, c.dy), size * 0.08, fill);
    canvas.drawCircle(Offset(c.dx + size * 0.13, c.dy), size * 0.08, fill);
  }

  void _paintCoordinates(Canvas canvas) {
    final s = cellSize;
    final every = s >= 14 ? 1 : 5;
    final style = DelveText.mono(s >= 20 ? 11 : 10, color: _coordinateColor);
    for (var i = 0; i < layout.width; i++) {
      if (i % every != 0 && i != layout.width - 1) continue;
      _text(canvas, columnLabel(i), style,
          Offset(offset.dx + (i + 0.5) * s, offset.dy / 2));
    }
    for (var i = 0; i < layout.height; i++) {
      if ((i + 1) % every != 0 && i != 0) continue;
      _text(canvas, '${i + 1}', style,
          Offset(offset.dx - 4, offset.dy + (i + 0.5) * s),
          alignX: 1);
    }
  }

  TextStyle _label(double size, Color color) =>
      DelveText.mono(size, weight: FontWeight.w700, color: color);

  void _text(Canvas canvas, String text, TextStyle style, Offset anchor,
      {double alignX = 0.5}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas,
        Offset(anchor.dx - painter.width * alignX, anchor.dy - painter.height / 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant DungeonMapPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.cellSize != cellSize ||
      oldDelegate.palette != palette ||
      oldDelegate.view != view ||
      oldDelegate.selectedRoom != selectedRoom ||
      !identical(oldDelegate.loot, loot) ||
      oldDelegate.showBossMarker != showBossMarker ||
      oldDelegate.showCoordinates != showCoordinates ||
      oldDelegate.offset != offset;
}
