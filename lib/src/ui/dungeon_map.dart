import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../core/dungeon_generator.dart' show columnLabel;
import '../core/loot_calculator.dart';
import '../core/models.dart';
import 'delve_theme.dart';
import 'map_glyphs.dart';

/// The DM view shows traps, loot, secret doors and which doors are locked.
/// The players view hides all of that.
enum MapView { dm, players }

/// The dungeon map as a widget (Map.dc.html; the map in Main.dc.html and
/// Phone-Map.dc.html). Tap a room to get it back in [onRoomTap].
///
/// The widget is exactly `left + width * cellSize` by
/// `top + height * cellSize`, where left/top are the coordinate gutters.
/// The 2 px wall-coloured rim (and the optional [elevated] shadow) is
/// painted outside that box, so give it 2 px of room on every side when
/// coordinates are off. For pinch zoom on phones use `PhoneMapViewport`.
class DungeonMap extends StatelessWidget {
  /// Creates the map for [layout] (Map.dc.html).
  const DungeonMap({
    super.key,
    required this.layout,
    this.cellSize = 24,
    this.palette = MapPalette.classicBlue,
    this.view = MapView.dm,
    this.selectedRoom,
    this.loot = const [],
    this.showBossMarker = false,
    this.bossRoomNumber,
    this.showCoordinates = false,
    this.elevated = false,
    this.roomLabel,
    this.onRoomTap,
    this.semanticLabel,
    this.tapSelects = true,
    this.floorIndex = 0,
    this.floorCount = 1,
  });

  final DungeonLayout layout;

  /// Whether a pointer tap on a room calls [onRoomTap]. A map editor turns
  /// it off and handles pointers itself; each room's keyboard focus stop
  /// and screen reader node stay, and activating one (Enter, Space or a
  /// screen reader tap) always calls [onRoomTap].
  final bool tapSelects;

  /// Which floor [layout] is (0 is the top): floor 0 draws its stairs as
  /// "Stairs in", deeper floors as "Stairs up".
  final int floorIndex;

  /// How many floors the dungeon has. With more than one, the default
  /// semantic label names the floor.
  final int floorCount;

  /// The whole map's accessible name. Defaults to "Dungeon map, 8 rooms on
  /// a 25 by 25 grid", or with several floors "Dungeon map, floor 2 of 3, 8
  /// rooms on a 25 by 25 grid" ([defaultSemanticLabel]).
  final String? semanticLabel;

  /// Pixels per 5 ft square.
  final double cellSize;
  final MapPalette palette;
  final MapView view;

  /// Number of the highlighted room, if any.
  final int? selectedRoom;

  /// Items to pin on the map in the DM view.
  final List<LootItem> loot;

  /// Draws a skull in the boss's room (DM view, cells of 14 px or more).
  /// Pass `DungeonParams.showsBossMarker`.
  final bool showBossMarker;

  /// Number of the room the skull goes in, normally `Dungeon.finalRoom`.
  /// No skull is drawn when that room is not on [layout] (another floor).
  /// Null picks the layout's own final room: its ending room, else (when it
  /// has no stairs down) its highest-numbered room.
  final int? bossRoomNumber;

  /// Letters across the top and numbers down the side, for calling squares
  /// at the table ("move to K12").
  final bool showCoordinates;

  /// Adds the desktop drop shadow under the map ([DelveShadows.mapDesktop]).
  final bool elevated;

  /// Name read out for each room after its number, e.g. `Dungeon.roomLabel`
  /// ("Boss lair"). Defaults to the room kind's label.
  final String Function(Room room)? roomLabel;
  final ValueChanged<Room>? onRoomTap;

  /// Width of the row-number column (22) plus the 4 px gap before the map
  /// (Main.dc.html: `grid-template-columns: 22px auto; gap: 4px`).
  static const double gutterLeft = rowLabelWidth + coordinateGap;

  /// Height of the column-letter row (18) plus the 4 px gap before the map
  /// (Main.dc.html: `grid-template-rows: 18px auto; gap: 4px`).
  static const double gutterTop = columnLabelHeight + coordinateGap;

  /// Width of the row-number column; numbers are right-aligned in it.
  static const double rowLabelWidth = 22;

  /// Height of the column-letter row; letters are centred in it (y = 9).
  static const double columnLabelHeight = 18;

  /// Gap between the coordinate labels and the map.
  static const double coordinateGap = 4;

  /// Width of the wall-coloured rim painted outside the map rect.
  static const double rimWidth = 2;

  /// The default accessible name of a map of [layout] on floor
  /// [floorIndex] of [floorCount].
  static String defaultSemanticLabel(DungeonLayout layout,
          {int floorIndex = 0, int floorCount = 1}) =>
      'Dungeon map, '
      '${floorCount > 1 ? 'floor ${floorIndex + 1} of $floorCount, ' : ''}'
      '${layout.placedRooms} rooms on a '
      '${layout.width} by ${layout.height} grid';

  @override
  Widget build(BuildContext context) {
    final left = showCoordinates ? gutterLeft : 0.0;
    final top = showCoordinates ? gutterTop : 0.0;
    final tap = onRoomTap;
    final s = cellSize;
    Widget map = CustomPaint(
      size: Size(left + layout.width * s, top + layout.height * s),
      painter: DungeonMapPainter(
        layout: layout,
        cellSize: s,
        palette: palette,
        view: view,
        selectedRoom: selectedRoom,
        loot: loot,
        showBossMarker: showBossMarker,
        bossRoomNumber: bossRoomNumber,
        showCoordinates: showCoordinates,
        offset: Offset(left, top),
        floorIndex: floorIndex,
        elevated: elevated,
        roomLabel: roomLabel,
        onRoomTap: tap,
        // With taps on, each room's node is its keyboard focus stop below,
        // so focus and the screen reader land on the same node.
        roomSemantics: tap == null,
      ),
    );
    if (tap != null) {
      // Keyboard targets over each room, like the artboard's transparent
      // room buttons, in room-number order for Tab and for screen readers.
      final name = roomLabel;
      map = FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            map,
            for (final room in layout.rooms)
              Positioned(
                // Keyed by number (the Stack's own children, where keys
                // match), so focus stays on a room when an edit reorders
                // or removes rooms.
                key: ValueKey<int>(room.number),
                left: left + room.x * s,
                top: top + room.y * s,
                width: room.width * s,
                height: room.height * s,
                child: FocusTraversalOrder(
                  order: NumericFocusOrder(room.number.toDouble()),
                  child: _RoomFocusTarget(
                    room: room,
                    label: 'Room ${room.number}, '
                        '${name == null ? room.kind.label : name(room)}',
                    selected: room.number == selectedRoom,
                    onActivate: tap,
                    hoverWash: tapSelects,
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel ??
          defaultSemanticLabel(layout,
              floorIndex: floorIndex, floorCount: floorCount),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Each room node has its own tap; the map itself is not a button.
        excludeFromSemantics: true,
        onTapUp: tap == null || !tapSelects
            ? null
            : (details) {
                final p = details.localPosition;
                final room = layout.roomAt(
                  ((p.dx - left) / s).floor(),
                  ((p.dy - top) / s).floor(),
                );
                if (room != null) tap(room);
              },
        child: map,
      ),
    );
  }
}

/// A keyboard focus stop over one room, and its screen reader node ("Room
/// 3, Fight", a button, selected when open): Enter or Space selects it, a
/// 2 px brass outline at offset 2 shows while it has keyboard focus
/// (Main.dc.html `button:focus-visible`), and a faint brass wash while a
/// mouse hovers it.
class _RoomFocusTarget extends StatefulWidget {
  const _RoomFocusTarget({
    required this.room,
    required this.label,
    required this.selected,
    required this.onActivate,
    this.hoverWash = true,
  });

  final Room room;
  final String label;
  final bool selected;
  final ValueChanged<Room> onActivate;

  /// Whether a mouse hover shows the brass wash (off when a click does not
  /// select, as in the map editor).
  final bool hoverWash;

  @override
  State<_RoomFocusTarget> createState() => _RoomFocusTargetState();
}

class _RoomFocusTargetState extends State<_RoomFocusTarget> {
  bool _highlight = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.label,
      textDirection: TextDirection.ltr,
      sortKey: OrdinalSortKey(room.number.toDouble()),
      onTap: () => widget.onActivate(room),
      onTapHint: 'Select room ${room.number}',
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _highlight = v),
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onActivate(room);
              return null;
            },
          ),
        },
        child: _highlight
            ? const Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.fromBorderSide(
                            BorderSide(color: DelveColors.primary, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : _hover && widget.hoverWash
                ? const IgnorePointer(
                    child: SizedBox.expand(
                      child: ColoredBox(color: DelveColors.hoverOverlay),
                    ),
                  )
                : const SizedBox.expand(),
      ),
    );
  }
}

/// Paints a [DungeonLayout] in the old-school module style: solid rock,
/// floor on a 5 ft grid, thick walls, door blocks, numbered rooms
/// (Map.dc.html render script).
class DungeonMapPainter extends CustomPainter {
  /// Creates the painter (Map.dc.html). [offset] is where the map's
  /// top-left corner sits in the canvas, leaving room for coordinates.
  DungeonMapPainter({
    required this.layout,
    required this.cellSize,
    this.palette = MapPalette.classicBlue,
    this.view = MapView.dm,
    this.selectedRoom,
    this.loot = const [],
    this.showBossMarker = false,
    this.bossRoomNumber,
    this.showCoordinates = false,
    this.offset = Offset.zero,
    this.floorIndex = 0,
    this.elevated = false,
    this.roomLabel,
    this.onRoomTap,
    this.roomSemantics = true,
  });

  final DungeonLayout layout;
  final double cellSize;
  final MapPalette palette;
  final MapView view;
  final int? selectedRoom;
  final List<LootItem> loot;
  final bool showBossMarker;

  /// See [DungeonMap.bossRoomNumber].
  final int? bossRoomNumber;
  final bool showCoordinates;

  /// Top-left corner of the map inside the canvas (room for coordinates).
  final Offset offset;

  /// See [DungeonMap.floorIndex]: 0 draws "Stairs in", deeper "Stairs up".
  final int floorIndex;

  /// Paints [DelveShadows.mapDesktop] under the map.
  final bool elevated;

  /// Room name for semantics; defaults to the room kind's label.
  final String Function(Room room)? roomLabel;

  /// Called by a screen reader's tap on a room.
  final ValueChanged<Room>? onRoomTap;

  /// Whether the painter gives each room a semantics node. [DungeonMap]
  /// turns it off when its rooms are tappable: their keyboard focus stops
  /// carry the nodes instead.
  final bool roomSemantics;

  /// Cells under 18 px use the compact marks of Map.dc.html (phone).
  bool get _small => cellSize < 18;

  Rect get _mapRect =>
      offset & Size(layout.width * cellSize, layout.height * cellSize);

  @override
  void paint(Canvas canvas, Size size) {
    final s = cellSize;
    final dm = view == MapView.dm;
    if (showCoordinates) _paintCoordinates(canvas);
    _paintRim(canvas);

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
    final end = dm && showBossMarker && s >= 14 ? _bossRoom() : null;
    if (end != null) {
      MapGlyphs.bossSkull(
        canvas,
        Offset(
            (end.x + end.width / 2) * s - 7, (end.y + end.height / 2) * s + 11),
      );
    }
    canvas.restore();
  }

  Room? _bossRoom() {
    final n = bossRoomNumber;
    if (n != null) return layout.roomByNumberOrNull(n);
    final end = layout.endingRoom;
    if (end != null || layout.stairsDown != null || layout.rooms.isEmpty) {
      return end;
    }
    return layout.rooms.reduce((a, b) => b.number > a.number ? b : a);
  }

  /// `box-shadow: 0 0 0 2px wall[, 0 14px 40px rgba(0,0,0,.5)]`: a solid
  /// 2 px rim outside the map rect, over the optional drop shadow.
  void _paintRim(Canvas canvas) {
    final rect = _mapRect;
    if (elevated) {
      for (final shadow in DelveShadows.mapDesktop) {
        canvas.drawRect(
          rect.shift(shadow.offset).inflate(shadow.spreadRadius),
          shadow.toPaint(),
        );
      }
    }
    canvas.drawRect(
        rect.inflate(DungeonMap.rimWidth), Paint()..color = palette.wall);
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
          canvas.drawRect(Rect.fromLTWH(left, top, s, s),
              inSelection ? selectedFloor : floor);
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
    final badge = MapGlyphs.secretBadgeSize(small: _small);
    final badgeFont = MapGlyphs.secretBadgeFontSize(small: _small);
    for (final o in layout.openings.values) {
      if (o.type == DoorType.door || o.type == DoorType.locked) {
        final rect = o.vertical
            ? Rect.fromLTWH(o.x * s - depth / 2, o.y * s, depth, s)
            : Rect.fromLTWH(o.x * s, o.y * s - depth / 2, s, depth);
        MapGlyphs.door(canvas, rect, palette,
            locked: o.type == DoorType.locked && dm);
      } else if (o.type == DoorType.secret && dm) {
        final center = o.vertical
            ? Offset(o.x * s, o.y * s + s / 2)
            : Offset(o.x * s + s / 2, o.y * s);
        MapGlyphs.secretDoor(
          canvas,
          Rect.fromCenter(
              center: center, width: badge.width, height: badge.height),
          palette,
          fontSize: badgeFont,
        );
      }
    }
  }

  void _paintStairs(Canvas canvas) {
    if (layout.rooms.isEmpty) return;
    final s = cellSize;
    final inset = s >= 18 ? 3.0 : 2.0;
    final step = s >= 18 ? 5.0 : 4.0;
    final badge = MapGlyphs.stairsBadgeSize(s);
    Rect box(GridPoint p) => Rect.fromLTWH(
          p.x * s + inset,
          p.y * s + inset,
          s - inset * 2,
          s - inset * 2,
        );
    final stairs = layout.stairs;
    if (stairs != null) {
      if (floorIndex == 0) {
        MapGlyphs.stairs(canvas, box(stairs), palette, step: step);
      } else {
        MapGlyphs.stairsUp(canvas, box(stairs), palette,
            step: step, badge: badge);
      }
    }
    final down = layout.stairsDown;
    if (down != null) {
      MapGlyphs.stairsDown(canvas, box(down), palette,
          step: step, badge: badge);
    }
  }

  void _paintTraps(Canvas canvas) {
    final s = cellSize;
    final side = math.max(8.0, (s * 0.6).roundToDouble());
    final font = math.max(7.0, (s * 0.4).roundToDouble());
    for (final t in layout.traps) {
      MapGlyphs.trap(canvas, Offset((t.x + 0.5) * s, (t.y + 0.5) * s), side,
          fontSize: font);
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
    // Map.dc.html (phone sizes) uses a .30 halo, Main.dc.html .28.
    final glow = _small
        ? DelveColors.primary.withValues(alpha: 0.30)
        : DelveColors.selectionGlow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(6)),
      Paint()
        ..color = glow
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
      MapGlyphs.lootGem(canvas, center, side, item.rarity.color, palette,
          topPrize: item.isTopPrize);
    }
  }

  void _paintLabels(Canvas canvas, Room? selected) {
    final s = cellSize;
    for (final room in layout.rooms) {
      MapGlyphs.roomPill(
        canvas,
        Offset((room.x + room.width / 2) * s, (room.y + room.height / 2) * s),
        '${room.number}',
        palette,
        selected: selected != null && room.index == selected.index,
        big: s >= 20,
        padding: _small ? 6 : 8,
      );
    }
  }

  void _paintCoordinates(Canvas canvas) {
    final s = cellSize;
    final every = s >= 14 ? 1 : 5;
    final style =
        DelveText.mono(s >= 20 ? 11 : 10, color: DelveColors.coordinate);
    // Letters centred in the 18 px row above the gap; numbers right-aligned
    // in the column left of the gap.
    final letterY =
        offset.dy - DungeonMap.coordinateGap - DungeonMap.columnLabelHeight / 2;
    final numberX = offset.dx - DungeonMap.coordinateGap;
    for (var i = 0; i < layout.width; i++) {
      if (i % every != 0 && i != layout.width - 1) continue;
      MapGlyphs.text(canvas, columnLabel(i), style,
          Offset(offset.dx + (i + 0.5) * s, letterY));
    }
    for (var i = 0; i < layout.height; i++) {
      if ((i + 1) % every != 0 && i != 0) continue;
      MapGlyphs.text(
          canvas, '${i + 1}', style, Offset(numberX, offset.dy + (i + 0.5) * s),
          alignX: 1);
    }
  }

  @override
  SemanticsBuilderCallback? get semanticsBuilder =>
      roomSemantics ? _roomSemantics : null;

  /// One node per placed room: "Room 3, Fight", a button, selected when it
  /// is [selectedRoom]. A tap calls [onRoomTap] (Main.dc.html room buttons,
  /// aria-label "Select room N").
  List<CustomPainterSemantics> _roomSemantics(Size size) {
    final s = cellSize;
    final tap = onRoomTap;
    final name = roomLabel;
    return [
      for (final room in layout.rooms)
        CustomPainterSemantics(
          key: ValueKey<String>('room-${room.number}'),
          rect: Rect.fromLTWH(offset.dx + room.x * s, offset.dy + room.y * s,
              room.width * s, room.height * s),
          properties: SemanticsProperties(
            sortKey: OrdinalSortKey(room.number.toDouble()),
            label: 'Room ${room.number}, '
                '${name == null ? room.kind.label : name(room)}',
            textDirection: TextDirection.ltr,
            button: true,
            selected: room.number == selectedRoom,
            onTap: tap == null ? null : () => tap(room),
            hintOverrides: tap == null
                ? null
                : SemanticsHintOverrides(
                    onTapHint: 'Select room ${room.number}'),
          ),
        ),
    ];
  }

  @override
  bool shouldRebuildSemantics(covariant DungeonMapPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.cellSize != cellSize ||
      oldDelegate.offset != offset ||
      oldDelegate.selectedRoom != selectedRoom ||
      oldDelegate.roomLabel != roomLabel ||
      oldDelegate.onRoomTap != onRoomTap ||
      oldDelegate.roomSemantics != roomSemantics;

  @override
  bool shouldRepaint(covariant DungeonMapPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.cellSize != cellSize ||
      oldDelegate.palette != palette ||
      oldDelegate.view != view ||
      oldDelegate.selectedRoom != selectedRoom ||
      !identical(oldDelegate.loot, loot) ||
      oldDelegate.showBossMarker != showBossMarker ||
      oldDelegate.bossRoomNumber != bossRoomNumber ||
      oldDelegate.showCoordinates != showCoordinates ||
      oldDelegate.offset != offset ||
      oldDelegate.floorIndex != floorIndex ||
      oldDelegate.elevated != elevated;
}
