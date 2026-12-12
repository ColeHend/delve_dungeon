import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// One child of a [CssFlexWrap], with its CSS `flex: <grow> 1 <basis>`.
class FlexWrapItem extends ParentDataWidget<FlexWrapParentData> {
  /// Places [child] with a [basis] (its starting width; [double.infinity]
  /// for `100%`, a line of its own) and a [grow] factor for the free space
  /// of its line.
  const FlexWrapItem({
    super.key,
    required this.basis,
    this.grow = 1,
    required super.child,
  });

  /// `flex-basis` in logical pixels; infinity for `100%`.
  final double basis;

  /// `flex-grow`.
  final double grow;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as FlexWrapParentData;
    if (data.basis != basis || data.grow != grow) {
      data
        ..basis = basis
        ..grow = grow;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => CssFlexWrap;
}

/// A CSS `display: flex; flex-wrap: wrap` row with `gap`, as the House
/// rules page uses it (Rules.dc.html lines 49-50 and 121).
///
/// Children are [FlexWrapItem]s (others count as `flex: 0 1 auto` with a
/// zero basis). Lines break greedily by basis; each line's free space goes
/// to its items by grow factor, and an item whose basis is wider than the
/// line shrinks to the line (`min-width: 0`). With [stretch] (CSS's default
/// `align-items: stretch`) the items of a line all take the line's height;
/// otherwise they sit at its top (`align-items: flex-start`).
class CssFlexWrap extends MultiChildRenderObjectWidget {
  /// A wrapping flex row of [children].
  const CssFlexWrap({
    super.key,
    this.gap = 20,
    this.runGap,
    this.stretch = true,
    required super.children,
  });

  /// Horizontal gap between items.
  final double gap;

  /// Vertical gap between lines; [gap] when null.
  final double? runGap;

  /// Whether items stretch to their line's height.
  final bool stretch;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderCssFlexWrap(gap, runGap ?? gap, stretch);

  @override
  void updateRenderObject(
      BuildContext context, RenderCssFlexWrap renderObject) {
    renderObject
      ..gap = gap
      ..runGap = runGap ?? gap
      ..stretch = stretch;
  }
}

/// Parent data of a [CssFlexWrap] child: its basis and grow factor.
class FlexWrapParentData extends ContainerBoxParentData<RenderBox> {
  /// `flex-basis`.
  double basis = 0;

  /// `flex-grow`.
  double grow = 0;
}

/// The render object of [CssFlexWrap].
class RenderCssFlexWrap extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, FlexWrapParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, FlexWrapParentData> {
  /// See [CssFlexWrap].
  RenderCssFlexWrap(this._gap, this._runGap, this._stretch);

  double _gap;

  /// Horizontal gap.
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  double _runGap;

  /// Vertical gap.
  set runGap(double v) {
    if (v == _runGap) return;
    _runGap = v;
    markNeedsLayout();
  }

  bool _stretch;

  /// Whether items stretch to their line's height.
  set stretch(bool v) {
    if (v == _stretch) return;
    _stretch = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! FlexWrapParentData) {
      child.parentData = FlexWrapParentData();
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

  /// Item widths, line by line, for a container [maxW] wide.
  List<List<(int, double)>> _lines(double maxW) {
    final kids = _kids;
    final lines = <List<(int, double)>>[];
    var current = <int>[];
    var used = 0.0;
    double basisOf(int i) =>
        math.min((kids[i].parentData! as FlexWrapParentData).basis, maxW);
    void close() {
      if (current.isEmpty) return;
      final gaps = _gap * (current.length - 1);
      final free = maxW - used - gaps;
      final grow = current.fold<double>(0, (g, i) {
        return g + (kids[i].parentData! as FlexWrapParentData).grow;
      });
      lines.add([
        for (final i in current)
          (
            i,
            basisOf(i) +
                (free > 0 && grow > 0
                    ? free *
                        (kids[i].parentData! as FlexWrapParentData).grow /
                        grow
                    : 0),
          ),
      ]);
      current = <int>[];
      used = 0;
    }

    for (var i = 0; i < kids.length; i++) {
      final b = basisOf(i);
      // A little slack so items whose bases add up to the width exactly
      // (the item pools grid) are not pushed down by rounding.
      if (current.isNotEmpty &&
          used + _gap * current.length + b > maxW + 0.01) {
        close();
      }
      current.add(i);
      used += b;
    }
    close();
    return lines;
  }

  @override
  void performLayout() {
    final maxW = constraints.maxWidth;
    assert(maxW.isFinite, 'CssFlexWrap needs a bounded width');
    final kids = _kids;
    var y = 0.0;
    final lines = _lines(maxW);
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l];
      var lineH = 0.0;
      for (final (i, w) in line) {
        kids[i].layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        lineH = math.max(lineH, kids[i].size.height);
      }
      var x = 0.0;
      for (final (i, w) in line) {
        if (_stretch && kids[i].size.height != lineH) {
          // A minimum height, not a tight one: tight constraints would make
          // the item a relayout boundary, so when its content grew later
          // (an inline error, an added row) it would overflow its old
          // height instead of asking this wrap to lay the line out again.
          kids[i].layout(
              BoxConstraints(minWidth: w, maxWidth: w, minHeight: lineH),
              parentUsesSize: true);
        }
        (kids[i].parentData! as FlexWrapParentData).offset = Offset(x, y);
        x += w + _gap;
      }
      y += lineH + (l < lines.length - 1 ? _runGap : 0);
    }
    size = constraints.constrain(Size(maxW, y));
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
