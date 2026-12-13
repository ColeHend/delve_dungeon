import 'package:flutter/widgets.dart';

import 'delve_theme.dart';

/// The inline SVG icons drawn in the artboards (Main, Phone-Generate,
/// Phone-Map, Phone-Room, Phone-Loot, Rules), painted from their own path
/// data so they match stroke for stroke.
///
/// Every icon uses a 20 x 20 view box except [logo] (28 x 28).
enum DelveIcons {
  /// Brass dice: Generate dungeon, Regenerate, Roll in range.
  dice,

  /// Two-pip dice on the Reroll / Reroll items buttons.
  reroll,

  /// Two overlapping squares in the seed chip.
  copy,

  /// Download arrow on the desktop Export button.
  export,
  undo,
  redo,

  /// Map tools (Main toolbar, Phone-Map dock).
  select,
  drawRoom,

  /// The landing's "Blank map" button: [drawRoom]'s square, dashed
  /// (Floors-Details.dc.html, stroke-dasharray 2.6 2.4).
  blankMap,
  drawCorridor,
  placeDoor,
  placeTrap,

  /// A flight of steps: Place stairs (Main-Edit-Details.dc.html).
  placeStairs,
  erase,

  /// Chevron left: "Back to settings", "Back to map".
  back,

  /// Chevron right at the end of the phone Grid row.
  chevronRight,

  /// Chevron down on the Rules page's cap pickers; Move down in the room
  /// edit card.
  chevronDown,

  /// Chevrons for Move left and Move up in the room edit card
  /// (Main-Floors.dc.html).
  chevronLeft,
  chevronUp,

  /// The X of close buttons (sheets, New dungeon, Rules remove).
  close,

  /// Three dots: "More actions", and a saved dungeon's "Actions for ..."
  /// button on the landing screen.
  more,
  plus,
  minus,

  /// A pencil: Rename in a saved dungeon's actions (Landing-Actions.dc.html,
  /// Phone-Landing-Actions.dc.html).
  pencil,

  /// A bin: Delete in a saved dungeon's actions (Landing-Actions.dc.html,
  /// Phone-Landing-Actions.dc.html).
  trash,

  /// The 28 px brass arch mark beside the "Delve" wordmark. Its colors are
  /// fixed; [DelveIcon.color] does not change them.
  logo,
}

/// Paints one [DelveIcons] glyph, as the artboards' inline `<svg>`s.
///
/// Decorative (the SVGs are `aria-hidden`), so it adds no semantics; label
/// the control around it instead.
class DelveIcon extends StatelessWidget {
  /// Draws [icon] in a [size] square. [size] falls back to the ambient
  /// [IconTheme] size, then 20 (28 for [DelveIcons.logo]); [color] falls
  /// back to the [IconTheme] color, then [DelveColors.onSurface].
  /// [strokeWidth] overrides the SVG's stroke width (in view-box units).
  const DelveIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.strokeWidth,
  });

  final DelveIcons icon;
  final double? size;
  final Color? color;
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ??
        (icon == DelveIcons.logo ? null : theme.size) ??
        (icon == DelveIcons.logo ? 28.0 : 20.0);
    final c = color ?? theme.color ?? DelveColors.onSurface;
    return SizedBox.square(
      dimension: s,
      child: CustomPaint(
        painter: DelveIconPainter(icon, color: c, strokeWidth: strokeWidth),
      ),
    );
  }
}

/// The painter behind [DelveIcon], usable directly on a canvas (for example
/// inside the map painter).
class DelveIconPainter extends CustomPainter {
  /// Paints [icon] scaled to the canvas size; see [DelveIcon].
  DelveIconPainter(this.icon, {required this.color, this.strokeWidth});

  final DelveIcons icon;
  final Color color;
  final double? strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final spec = _specs[icon]!;
    canvas.save();
    canvas.scale(size.width / spec.viewBox, size.height / spec.viewBox);
    for (final shape in spec.shapes) {
      shape.paint(canvas, color, strokeWidth);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DelveIconPainter old) =>
      old.icon != icon || old.color != color || old.strokeWidth != strokeWidth;
}

// ---------------------------------------------------------------------------
// Icon data, copied from the artboards' <svg> elements.

class _Spec {
  const _Spec(this.shapes, {this.viewBox = 20});
  final double viewBox;
  final List<_Shape> shapes;
}

abstract class _Shape {
  const _Shape();
  void paint(Canvas canvas, Color current, double? strokeOverride);
}

/// `<path d=... stroke=... fill="none">`.
class _Stroke extends _Shape {
  const _Stroke(
    this.d,
    this.width, {
    this.cap = StrokeCap.round,
    this.join = StrokeJoin.round,
    this.color,
  });

  final String d;
  final double width;
  final StrokeCap cap;
  final StrokeJoin join;

  /// Fixed stroke color; null means currentColor.
  final Color? color;

  @override
  void paint(Canvas canvas, Color current, double? strokeOverride) {
    canvas.drawPath(
      _parsePath(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeOverride ?? width
        ..strokeCap = cap
        ..strokeJoin = join
        ..isAntiAlias = true
        ..color = color ?? current,
    );
  }
}

/// `<circle ... fill="currentColor" stroke="none">`.
class _Dot extends _Shape {
  const _Dot(this.cx, this.cy, this.r);
  final double cx, cy, r;

  @override
  void paint(Canvas canvas, Color current, double? strokeOverride) {
    canvas.drawCircle(Offset(cx, cy), r, Paint()..color = current);
  }
}

/// `<rect x y width height rx>`, stroked with currentColor or filled.
class _Rect extends _Shape {
  const _Rect(this.x, this.y, this.w, this.h, this.rx,
      {this.stroke, this.fill});
  final double x, y, w, h, rx;

  /// Stroke width (currentColor); null for a filled rect.
  final double? stroke;
  final Color? fill;

  @override
  void paint(Canvas canvas, Color current, double? strokeOverride) {
    final rrect = RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(rx));
    final paint = Paint()..isAntiAlias = true;
    if (stroke != null) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeOverride ?? stroke!
        ..strokeJoin = StrokeJoin.miter
        ..color = current;
    } else {
      paint.color = fill ?? current;
    }
    canvas.drawRRect(rrect, paint);
  }
}

// Map tool paths, Main.dc.html line 329 (TOOLS) and Phone-Map.dc.html
// lines 43-48: stroke 1.6, round caps and joins.
const _tool = 1.6;

const _diceBody = _Rect(3.5, 3.5, 13, 13, 3, stroke: 1.7);

final Map<DelveIcons, _Spec> _specs = {
  // Phone-Generate.dc.html:84, Main.dc.html:70/111, Phone-Map.dc.html:27.
  // stroke-width 1.7, no linecap (butt).
  DelveIcons.dice: const _Spec([
    _diceBody,
    _Dot(7.3, 7.3, 1.2),
    _Dot(10, 10, 1.2),
    _Dot(12.7, 12.7, 1.2),
  ]),
  // Main.dc.html:204, Phone-Loot.dc.html (Reroll button).
  DelveIcons.reroll: const _Spec([
    _diceBody,
    _Dot(7.3, 7.3, 1.2),
    _Dot(12.7, 12.7, 1.2),
  ]),
  // Main.dc.html:44.
  DelveIcons.copy: const _Spec([_Stroke('M7 7h9v9H7zM4 13V4h9', 1.6)]),
  // Main.dc.html:45.
  DelveIcons.export:
      const _Spec([_Stroke('M10 3v10M6 9l4 4 4-4M4 16.5h12', 1.7)]),
  // Main.dc.html:40.
  DelveIcons.undo: const _Spec(
      [_Stroke('M7 5L3.5 8.5 7 12M3.5 8.5H12a4 4 0 0 1 0 8h-2', _tool)]),
  // Main.dc.html:41.
  DelveIcons.redo: const _Spec(
      [_Stroke('M13 5l3.5 3.5L13 12M16.5 8.5H8a4 4 0 0 0 0 8h2', _tool)]),
  DelveIcons.select:
      const _Spec([_Stroke('M5 3l11 6.5-4.6 1.4L9.6 15.5z', _tool)]),
  DelveIcons.drawRoom: const _Spec([_Stroke('M4 4h12v12H4z', _tool)]),
  // Floors-Details.dc.html: 'M4 4h12v12H4z' with stroke-dasharray 2.6 2.4,
  // written out as its dashes.
  DelveIcons.blankMap: const _Spec([
    _Stroke(
        'M4 4h2.6M9 4h2.6M14 4h2v.6M16 7v2.6M16 12v2.6M15 16h-2.6'
        'M10 16h-2.6M5 16h-1v-1.6M4 12v-2.6M4 7v-2.6',
        _tool)
  ]),
  DelveIcons.drawCorridor: const _Spec([_Stroke('M3 6h10v11M3 10h6v7', _tool)]),
  DelveIcons.placeDoor:
      const _Spec([_Stroke('M2 10h3M15 10h3M5 8h10v4H5z', _tool)]),
  DelveIcons.placeTrap:
      const _Spec([_Stroke('M4 4h12v12H4zM7 7.5h6M10 7.5V13', _tool)]),
  // Main-Edit-Details.dc.html (Place stairs).
  DelveIcons.placeStairs:
      const _Spec([_Stroke('M3 16.5h4V13h3.5V9.5H14V6h3', _tool)]),
  DelveIcons.erase:
      const _Spec([_Stroke('M3.5 12.5l7-7 5 5-4.5 4.5H8zM9 16h8', _tool)]),
  // Phone-Map.dc.html:22, Phone-Room.dc.html (Back to map).
  DelveIcons.back: const _Spec([_Stroke('M12.5 4.5L7 10l5.5 5.5', 1.9)]),
  // Phone-Generate.dc.html:74.
  DelveIcons.chevronRight: const _Spec([_Stroke('M8 5l5 5-5 5', 1.8)]),
  // Rules.dc.html (cap pickers).
  DelveIcons.chevronDown: const _Spec([_Stroke('M5 8l5 5 5-5', 2)]),
  // Main-Floors.dc.html (room edit card: Move left, Move up).
  DelveIcons.chevronLeft: const _Spec([_Stroke('M12 5l-5 5 5 5', 1.8)]),
  DelveIcons.chevronUp: const _Spec([_Stroke('M5 12l5-5 5 5', 1.8)]),
  // Phone-Generate.dc.html:21, Phone-Loot.dc.html, Phone-Room.dc.html.
  // stroke-linecap round, no linejoin.
  DelveIcons.close: const _Spec(
      [_Stroke('M5 5l10 10M15 5L5 15', 1.8, join: StrokeJoin.miter)]),
  // Phone-Map.dc.html:28.
  DelveIcons.more: const _Spec([
    _Dot(4.5, 10, 1.6),
    _Dot(10, 10, 1.6),
    _Dot(15.5, 10, 1.6),
  ]),
  // Phone-Generate.dc.html:43, Main.dc.html:66/129.
  DelveIcons.plus:
      const _Spec([_Stroke('M5 10h10M10 5v10', 2, join: StrokeJoin.miter)]),
  // Phone-Generate.dc.html:41, Main.dc.html:64/127.
  DelveIcons.minus:
      const _Spec([_Stroke('M5 10h10', 2, join: StrokeJoin.miter)]),
  // Landing-Actions.dc.html, Phone-Landing-Actions.dc.html (Rename).
  DelveIcons.pencil: const _Spec(
      [_Stroke('M4 16l.9-3.6L13 4.3 15.7 7l-8.1 8.1zM11.3 6l2.7 2.7', 1.6)]),
  // Landing-Actions.dc.html, Phone-Landing-Actions.dc.html (Delete).
  DelveIcons.trash: const _Spec([
    _Stroke(
        'M3.5 5.5h13M8 5.5V3.8h4v1.7M5.3 5.5l.8 10.7h7.8l.8-10.7'
        'M8.4 8.6v4.8M11.6 8.6v4.8',
        1.6)
  ]),
  // Main.dc.html:26, Rules.dc.html header.
  DelveIcons.logo: const _Spec(viewBox: 28, [
    _Rect(1, 1, 26, 26, 7, fill: DelveColors.primary),
    _Stroke('M9 21v-8a5 5 0 0 1 10 0v8', 2.2,
        cap: StrokeCap.butt,
        join: StrokeJoin.miter,
        color: DelveColors.onPrimary),
    _Stroke('M6 21h16', 2.2,
        join: StrokeJoin.miter, color: DelveColors.onPrimary),
  ]),
};

// ---------------------------------------------------------------------------
// A small SVG path-data parser: M m L l H h V v Z z A a, with implicit
// repeated coordinates, which is everything the artboards' icons use.

final Map<String, Path> _pathCache = {};

Path _parsePath(String d) =>
    _pathCache.putIfAbsent(d, () => _PathParser(d).parse());

class _PathParser {
  _PathParser(this.d);

  final String d;
  int _i = 0;

  static final _number = RegExp(r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?');

  Path parse() {
    final path = Path();
    var cur = Offset.zero;
    var start = Offset.zero;
    String? cmd;
    while (true) {
      _skip();
      if (_i >= d.length) break;
      final ch = d[_i];
      if (RegExp(r'[A-Za-z]').hasMatch(ch)) {
        cmd = ch;
        _i++;
      } else if (cmd == null) {
        throw FormatException('Path data must start with a command', d, _i);
      }
      final rel = cmd.toLowerCase() == cmd;
      switch (cmd.toUpperCase()) {
        case 'M':
          final p = _point(rel ? cur : Offset.zero);
          path.moveTo(p.dx, p.dy);
          cur = start = p;
          // Further pairs after a moveto are implicit linetos.
          cmd = rel ? 'l' : 'L';
        case 'L':
          cur = _point(rel ? cur : Offset.zero);
          path.lineTo(cur.dx, cur.dy);
        case 'H':
          final x = _num();
          cur = Offset(rel ? cur.dx + x : x, cur.dy);
          path.lineTo(cur.dx, cur.dy);
        case 'V':
          final y = _num();
          cur = Offset(cur.dx, rel ? cur.dy + y : y);
          path.lineTo(cur.dx, cur.dy);
        case 'Z':
          path.close();
          cur = start;
        case 'A':
          final rx = _num(), ry = _num(), rotation = _num();
          final large = _num() != 0, sweep = _num() != 0;
          final end = _point(rel ? cur : Offset.zero);
          path.arcToPoint(end,
              radius: Radius.elliptical(rx, ry),
              rotation: rotation,
              largeArc: large,
              clockwise: sweep);
          cur = end;
        default:
          throw FormatException('Unsupported path command $cmd', d, _i);
      }
    }
    return path;
  }

  void _skip() {
    while (_i < d.length && (d[_i] == ' ' || d[_i] == ',')) {
      _i++;
    }
  }

  double _num() {
    _skip();
    final m = _number.matchAsPrefix(d, _i);
    if (m == null) throw FormatException('Expected a number', d, _i);
    _i = m.end;
    return double.parse(m.group(0)!);
  }

  Offset _point(Offset origin) {
    final x = _num(), y = _num();
    return origin + Offset(x, y);
  }
}

/// Exposed for tests: the bounds of an icon's path data in view-box units.
@visibleForTesting
Rect delveIconPathBounds(String d) => _parsePath(d).getBounds();
