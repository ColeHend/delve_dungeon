import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/house_rules.dart';
import '../core/models.dart';
import 'controls/kit_style.dart';
import 'delve_theme.dart';

/// A rarity gem: a square turned 45°, in the rarity's colour
/// (Phone-Loot.dc.html lines 59 and 68-71, Phone-Map.dc.html line 53,
/// Main.dc.html lines 197, 208 and 235).
///
/// The widget's box is [size] square, like the artboards' unrotated span;
/// the turned square and its rings paint past that box, so give it 2 px of
/// margin on each side (the artboards' `margin: 0 2px`).
class RarityDiamond extends StatelessWidget {
  /// A gem for [rarity]. [ring] marks the top prize: a 2 px band of
  /// [ringGap] (the colour behind the gem) and then a 1.5 px band of the
  /// rarity colour, as the artboards' `box-shadow: 0 0 0 2px <gap>,
  /// 0 0 0 3.5px <rarity>`. [color] overrides the rarity colour (the grey
  /// gem of a removed dead-end prize).
  const RarityDiamond({
    super.key,
    required this.rarity,
    this.size = 10,
    this.ring = false,
    this.ringGap = DelveColors.surfaceContainer,
    this.color,
  });

  final Rarity rarity;
  final double size;
  final bool ring;
  final Color ringGap;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: RarityDiamondPainter(
            color: color ?? rarity.color,
            ring: ring,
            ringGap: ringGap,
          ),
        ),
      );
}

/// Paints a [RarityDiamond] centred in its box. Public so the map and
/// tests can reuse it.
class RarityDiamondPainter extends CustomPainter {
  /// See [RarityDiamond].
  const RarityDiamondPainter({
    required this.color,
    this.ring = false,
    this.ringGap = DelveColors.surfaceContainer,
  });

  final Color color;
  final bool ring;
  final Color ringGap;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final c = size.center(Offset.zero);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(math.pi / 4);
    final square =
        Rect.fromCenter(center: Offset.zero, width: side, height: side);
    if (ring) {
      canvas.drawRect(square.inflate(3.5), Paint()..color = color);
      canvas.drawRect(square.inflate(2), Paint()..color = ringGap);
    }
    canvas.drawRect(square, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RarityDiamondPainter old) =>
      old.color != color || old.ring != ring || old.ringGap != ringGap;
}

/// A rarity name beside its gem, both in the rarity's colour: the loot
/// card's "Top prize rarity" value (Phone-Loot.dc.html line 59,
/// Main.dc.html line 197). 9 px gem, 8 px gap, bold label.
class RarityTag extends StatelessWidget {
  /// A tag for [rarity]. [label] and [color] replace the rarity's name and
  /// colour, e.g. the muted "None (dead end)" of Main.dc.html.
  const RarityTag({
    super.key,
    required this.rarity,
    this.fontSize = 14,
    this.weight = FontWeight.w700,
    this.label,
    this.color,
  });

  final Rarity rarity;
  final double fontSize;

  /// The artboards set the label in 700.
  final FontWeight weight;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? rarity.color;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
            child: RarityDiamond(rarity: rarity, size: 9, color: c)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label ?? rarity.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: kitInter(fontSize, weight: weight, color: c),
          ),
        ),
      ],
    );
  }
}

/// How one band of a [RarityLadder] is filled.
enum LadderSegmentFill {
  /// Below the top prize: rarity colour at 45 %.
  below,

  /// The band the top prize comes from: full rarity colour.
  top,

  /// Above the top prize but allowed by the cap: rarity colour at 18 %.
  above,

  /// Over the CR's cap: #3A4458 stripes at 135°.
  overCap,
}

/// One drawn band of a [RarityLadder].
@immutable
class RarityLadderSegment {
  /// A band of [band] drawn as [fill].
  const RarityLadderSegment({required this.band, required this.fill});

  final LadderBand band;
  final LadderSegmentFill fill;

  /// Opacity of the rarity colour (1 for the hatched over-cap fill).
  double get opacity => switch (fill) {
        LadderSegmentFill.below => 0.45,
        LadderSegmentFill.above => 0.18,
        _ => 1,
      };
}

/// The loot score ladder: one bar per rarity band, sized by how many
/// scores it covers, with a needle at the score (Phone-Loot.dc.html lines
/// 44-56, Main.dc.html lines 186-194 and its `ladder` / `markPct` JS).
///
/// 10 px bar, 3 px gaps, r3 segments. Bands below the top prize are at
/// 45 %, the top band full, bands above it but within the cap at 18 %, and
/// bands over the cap hatched. The 4 x 20 r2 #E8ECF3 needle has a 2 px
/// #182030 ring. Under the bar, mono 10.5/600 band letters; the top band's
/// letter takes its colour unless [deadEnd].
class RarityLadder extends StatelessWidget {
  /// A ladder for [score] under [rules], with [topRarity] (after the cap)
  /// lit and bands over [cap] hatched.
  const RarityLadder({
    super.key,
    required this.score,
    required this.topRarity,
    this.cap,
    required this.rules,
    this.deadEnd = false,
    this.markerRing = DelveColors.surfaceContainer,
  });

  final int score;
  final Rarity topRarity;
  final Rarity? cap;
  final HouseRules rules;
  final bool deadEnd;

  /// The colour behind the ladder, used for the needle's ring.
  final Color markerRing;

  /// The bands as drawn, lowest first.
  static List<RarityLadderSegment> segmentsFor({
    required HouseRules rules,
    required Rarity topRarity,
    Rarity? cap,
  }) =>
      [
        for (final band in rules.scoreLadder())
          RarityLadderSegment(
            band: band,
            fill: cap != null && band.rarity.index > cap.index
                ? LadderSegmentFill.overCap
                : band.rarity == topRarity
                    ? LadderSegmentFill.top
                    : band.rarity.index < topRarity.index
                        ? LadderSegmentFill.below
                        : LadderSegmentFill.above,
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final segments = segmentsFor(rules: rules, topRarity: topRarity, cap: cap);
    final value = 'Loot score $score, ${topRarity.label}'
        '${deadEnd ? ', dead end' : ''}';
    return Semantics(
      container: true,
      label: 'Rarity ladder',
      value: value,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 10,
              child: CustomPaint(
                painter: RarityLadderPainter(
                  segments: segments,
                  markerFraction: rules.ladderPosition(score),
                  markerRing: markerRing,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = 0; i < segments.length; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    flex: segments[i].band.width,
                    child: Text(
                      segments[i].band.rarity.short,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: DelveText.mono(10.5,
                          weight: FontWeight.w600,
                          color: segments[i].fill == LadderSegmentFill.top &&
                                  !deadEnd
                              ? segments[i].band.rarity.color
                              : DelveColors.muted),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints the bar and needle of a [RarityLadder].
class RarityLadderPainter extends CustomPainter {
  /// Bands in [segments], needle at [markerFraction] of the bar's width.
  const RarityLadderPainter({
    required this.segments,
    required this.markerFraction,
    this.markerRing = DelveColors.surfaceContainer,
  });

  final List<RarityLadderSegment> segments;

  /// 0 to 1 along the whole bar, gaps included (the artboards' `left: %`).
  final double markerFraction;
  final Color markerRing;

  static const gap = 3.0;

  /// The rectangle each segment occupies in a bar of [size].
  List<Rect> segmentRects(Size size) {
    final total = segments.fold<int>(0, (s, e) => s + e.band.width);
    if (total == 0) return const [];
    final free = math.max(0.0, size.width - gap * (segments.length - 1));
    final rects = <Rect>[];
    var x = 0.0;
    for (final s in segments) {
      final w = free * s.band.width / total;
      rects.add(Rect.fromLTWH(x, 0, w, size.height));
      x += w + gap;
    }
    return rects;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rects = segmentRects(size);
    for (var i = 0; i < rects.length; i++) {
      final s = segments[i];
      final rrect = RRect.fromRectAndRadius(
          rects[i], const Radius.circular(DelveRadii.handle));
      if (s.fill == LadderSegmentFill.overCap) {
        _hatch(canvas, rrect);
      } else {
        canvas.drawRRect(rrect,
            Paint()..color = s.band.rarity.color.withValues(alpha: s.opacity));
      }
    }
    // Needle: 4 x 20, r2, centred on the score, 5 px over each edge.
    final x = markerFraction * size.width;
    final needle = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x, size.height / 2), width: 4, height: 20),
      const Radius.circular(DelveRadii.marker),
    );
    canvas.drawRRect(needle.inflate(2), Paint()..color = markerRing);
    canvas.drawRRect(needle, Paint()..color = DelveColors.onSurface);
  }

  /// `repeating-linear-gradient(135deg, #3A4458 0 3px, transparent 3px 6px)`:
  /// 3 px stripes every 6 px measured along the down-right diagonal, so
  /// the stripes run bottom-left to top-right.
  void _hatch(Canvas canvas, RRect rrect) {
    final r = rrect.outerRect;
    canvas.save();
    canvas.clipRRect(rrect);
    final paint = Paint()..color = DelveColors.handle;
    final h = r.height;
    // Along the gradient, t = (x + y) / sqrt2 from the top-left corner.
    const step = 6 * math.sqrt2;
    const stripe = 3 * math.sqrt2;
    for (var s = 0.0; s < r.width + h; s += step) {
      final path = Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.left + s + stripe, r.top)
        ..lineTo(r.left + s + stripe - h, r.top + h)
        ..lineTo(r.left + s - h, r.top + h)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RarityLadderPainter old) =>
      old.markerFraction != markerFraction ||
      old.markerRing != markerRing ||
      !_sameSegments(old.segments, segments);

  static bool _sameSegments(
      List<RarityLadderSegment> a, List<RarityLadderSegment> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].fill != b[i].fill ||
          a[i].band.rarity != b[i].band.rarity ||
          a[i].band.width != b[i].band.width) {
        return false;
      }
    }
    return true;
  }
}
