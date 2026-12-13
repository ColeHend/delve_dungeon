import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'delve_theme.dart';

/// Drawing helpers for the marks on the dungeon map: doors, secret doors,
/// traps, stairs (in, up and down), loot gems, the boss skull and room number pills.
///
/// From the render script in Map.dc.html and Main.dc.html. The map painter
/// and the legend (Main.dc.html, under the map) share these, so a legend
/// swatch always matches what the map draws.
class MapGlyphs {
  MapGlyphs._();

  /// Bold mono for marks drawn on the map (S, T, room numbers).
  static TextStyle markStyle(double size, Color color) =>
      DelveText.mono(size, weight: FontWeight.w700, color: color);

  /// Paints [text] centred vertically on [anchor]. [alignX] 0.5 centres it
  /// horizontally, 1 puts its right edge on the anchor.
  static void text(Canvas canvas, String text, TextStyle style, Offset anchor,
      {double alignX = 0.5}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
        canvas,
        Offset(anchor.dx - painter.width * alignX,
            anchor.dy - painter.height / 2));
    painter.dispose();
  }

  /// A door block: paper fill, 2 px wall border inside [rect]. A locked
  /// door fills with the wall colour instead.
  static void door(Canvas canvas, Rect rect, MapPalette palette,
      {bool locked = false}) {
    canvas.drawRect(
        rect, Paint()..color = locked ? palette.wall : palette.paper);
    canvas.drawRect(
      rect.deflate(1),
      Paint()
        ..color = palette.wall
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  /// A locked door: [door] filled with the wall colour.
  static void lockedDoor(Canvas canvas, Rect rect, MapPalette palette) =>
      door(canvas, rect, palette, locked: true);

  /// Size of the secret-door badge on the map: 12x14, or 10x12 when cells
  /// are under 18 px (Map.dc.html at phone size).
  static Size secretBadgeSize({required bool small}) =>
      small ? const Size(10, 12) : const Size(12, 14);

  /// Font size of the S in the secret-door badge: 10, or 9 when small.
  static double secretBadgeFontSize({required bool small}) => small ? 9 : 10;

  /// The secret-door badge: a paper box with a bold wall-coloured S.
  static void secretDoor(Canvas canvas, Rect box, MapPalette palette,
      {double fontSize = 10, double radius = DelveRadii.marker}) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(radius)),
      Paint()..color = palette.paper,
    );
    text(canvas, 'S', markStyle(fontSize, palette.wall), box.center);
  }

  /// A trap: a 1.5 px red square of [side] with a bold T inside.
  static void trap(Canvas canvas, Offset center, double side,
      {required double fontSize}) {
    final rect = Rect.fromCenter(center: center, width: side, height: side);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          rect.deflate(0.75), const Radius.circular(DelveRadii.marker)),
      Paint()
        ..color = DelveColors.trap
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    text(canvas, 'T', markStyle(fontSize, DelveColors.trap), center);
  }

  /// Stairs in: vertical wall-coloured stripes [stripe] wide every [step]
  /// px across [box], like CSS `repeating-linear-gradient(90deg, wall 0 2px,
  /// transparent 2px 5px)`. The last stripe is clipped at the right edge.
  static void stairs(Canvas canvas, Rect box, MapPalette palette,
      {double step = 5, double stripe = 2}) {
    final paint = Paint()..color = palette.wall;
    for (var x = box.left; x < box.right; x += step) {
      canvas.drawRect(
        Rect.fromLTRB(x, box.top, math.min(x + stripe, box.right), box.bottom),
        paint,
      );
    }
  }

  /// Diameter of the stairs badge on a map with [cellSize] px squares:
  /// `max(9, round(cell * .62))` (Map.dc.html), so 15 at 24 px and 9 at the
  /// phone's 14 px.
  static double stairsBadgeSize(double cellSize) =>
      math.max(9.0, (cellSize * 0.62).roundToDouble());

  /// Stairs up, the way in on floors 2 and below: the [stairs] stripes plus
  /// a round paper badge of [badge] px (1.5 px wall border; default 2 px
  /// under [box]'s side, as in the legend) centred on [box], holding a wall-coloured triangle pointing up (Map.dc.html
  /// `upBadge`, Floors-Details.dc.html).
  static void stairsUp(Canvas canvas, Rect box, MapPalette palette,
      {double step = 5, double stripe = 2, double? badge}) {
    stairs(canvas, box, palette, step: step, stripe: stripe);
    _stairsBadge(canvas, box.center, badge ?? box.shortestSide - 2,
        fill: palette.paper,
        mark: palette.wall,
        up: true,
        border: palette.wall);
  }

  /// Stairs down, in the floor's Stairs down room: horizontal wall-coloured
  /// stripes ([stripe] px every [step] px, like CSS
  /// `repeating-linear-gradient(0deg, ...)`) plus a wall-filled badge of
  /// [badge] px holding a paper triangle pointing down (Map.dc.html
  /// `hasDown`, Floors-Details.dc.html).
  static void stairsDown(Canvas canvas, Rect box, MapPalette palette,
      {double step = 5, double stripe = 2, double? badge}) {
    final paint = Paint()..color = palette.wall;
    // CSS 0deg runs bottom to top, so the first stripe sits on the bottom.
    for (var y = box.bottom; y > box.top; y -= step) {
      canvas.drawRect(
        Rect.fromLTRB(box.left, math.max(y - stripe, box.top), box.right, y),
        paint,
      );
    }
    _stairsBadge(canvas, box.center, badge ?? box.shortestSide - 2,
        fill: palette.wall, mark: palette.paper, up: false);
  }

  /// The round badge of [stairsUp] and [stairsDown]: [size] across, filled
  /// with [fill], an optional 1.5 px [border], and a [mark]-coloured
  /// triangle `max(2.5, round(size * .24))` px each side of centre and
  /// `max(3, round(size * .32))` px tall, nudged half a pixel toward its
  /// tip like the artboard's `margin-top: ∓1px`.
  static void _stairsBadge(Canvas canvas, Offset center, double size,
      {required Color fill,
      required Color mark,
      required bool up,
      Color? border}) {
    final r = size / 2;
    canvas.drawCircle(center, r, Paint()..color = fill);
    if (border != null) {
      canvas.drawCircle(
        center,
        r - 0.75,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    final half = math.max(2.5, (size * 0.24).roundToDouble());
    final height = math.max(3.0, (size * 0.32).roundToDouble());
    final cy = center.dy + (up ? -0.5 : 0.5);
    final top = cy - height / 2;
    final bottom = cy + height / 2;
    final path = up
        ? (Path()
          ..moveTo(center.dx - half, bottom)
          ..lineTo(center.dx + half, bottom)
          ..lineTo(center.dx, top)
          ..close())
        : (Path()
          ..moveTo(center.dx - half, top)
          ..lineTo(center.dx + half, top)
          ..lineTo(center.dx, bottom)
          ..close());
    canvas.drawPath(path, Paint()..color = mark);
  }

  /// A loot gem: a [color] square of [side] turned 45 degrees with a 1.5 px
  /// dark outline. The top prize adds a 2 px paper gap and a ring of
  /// [color] out to 3.5 px.
  static void lootGem(Canvas canvas, Offset center, double side, Color color,
      MapPalette palette,
      {bool topPrize = false}) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.pi / 4);
    final rect =
        Rect.fromCenter(center: Offset.zero, width: side, height: side);
    if (topPrize) {
      canvas.drawRect(rect.inflate(3.5), Paint()..color = color);
      canvas.drawRect(rect.inflate(2), Paint()..color = palette.paper);
    }
    canvas.drawRect(rect, Paint()..color = color);
    canvas.drawRect(
      rect.deflate(0.75),
      Paint()
        ..color = DelveColors.pinOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();
  }

  /// The skull outline from Main.dc.html's 20x20 SVG (viewBox units).
  static final Path _skullOutline = Path()
    ..moveTo(10, 2.5)
    ..arcToPoint(const Offset(3.5, 9),
        radius: const Radius.circular(6.5), clockwise: false)
    ..cubicTo(3.5, 11.2, 4.5, 12.6, 5.8, 13.4)
    ..lineTo(5.8, 16.4)
    ..lineTo(14.2, 16.4)
    ..lineTo(14.2, 13.4)
    ..cubicTo(15.5, 12.6, 16.5, 11.2, 16.5, 9)
    ..arcToPoint(const Offset(10, 2.5),
        radius: const Radius.circular(6.5), clockwise: false)
    ..close()
    ..moveTo(8.3, 16.4)
    ..lineTo(8.3, 18)
    ..moveTo(11.7, 16.4)
    ..lineTo(11.7, 18);

  /// The boss skull, [size] px square with its top-left at [topLeft]: the
  /// artboard's SVG (stroke 1.8 in a 20-unit box, round caps, two filled
  /// eyes) scaled to [size].
  static void bossSkull(Canvas canvas, Offset topLeft,
      {double size = 14, Color color = DelveColors.trap}) {
    canvas.save();
    canvas.translate(topLeft.dx, topLeft.dy);
    canvas.scale(size / 20);
    canvas.drawPath(
      _skullOutline,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    final eye = Paint()..color = color;
    canvas.drawCircle(const Offset(7.6, 9.3), 1.3, eye);
    canvas.drawCircle(const Offset(12.4, 9.3), 1.3, eye);
    canvas.restore();
  }

  /// A room number pill centred on [center]: 18 high with 12 px digits
  /// ([big]) or 15 high with 10 px digits, at least 20 / 16 wide,
  /// [padding] px wider than the digits in total. Selected pills are brass
  /// with dark digits.
  static void roomPill(
    Canvas canvas,
    Offset center,
    String label,
    MapPalette palette, {
    bool selected = false,
    bool big = true,
    double padding = 8,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: markStyle(
            big ? 12 : 10, selected ? DelveColors.onPrimary : palette.wall),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pill = Rect.fromCenter(
      center: center,
      width: math.max(big ? 20.0 : 16.0, painter.width + padding),
      height: big ? 18.0 : 15.0,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(DelveRadii.mapLabel)),
      Paint()..color = selected ? DelveColors.primary : palette.paper,
    );
    painter.paint(canvas,
        Offset(center.dx - painter.width / 2, center.dy - painter.height / 2));
    painter.dispose();
  }
}
