import 'package:flutter/material.dart';

import 'delve_theme.dart';

/// The dark well the desktop map sits in (Main.dc.html: `overflow: auto;
/// border-radius: 14px; background: #0A0E14; border: 1px solid #1D2534;
/// padding: 16px`). Scrolls both ways when the map is bigger than the well
/// and centres it when it fits.
class MapWell extends StatefulWidget {
  /// Creates the well around [child] (Main.dc.html map well).
  const MapWell({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  /// Usually a `DungeonMap` with coordinates on.
  final Widget child;

  /// Space between the border and the child.
  final EdgeInsets padding;

  @override
  State<MapWell> createState() => _MapWellState();
}

class _MapWellState extends State<MapWell> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: DelveColors.mapWell,
        borderRadius: BorderRadius.circular(DelveRadii.card),
        border: Border.all(color: DelveColors.hairline),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final boundedW = constraints.hasBoundedWidth;
        final boundedH = constraints.hasBoundedHeight;
        Widget content = ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: boundedW ? constraints.maxWidth : 0,
            minHeight: boundedH ? constraints.maxHeight : 0,
          ),
          child: Center(
            widthFactor: boundedW ? null : 1,
            heightFactor: boundedH ? null : 1,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        );
        // One scrollbar per axis, both pinned to the well's edges: the
        // horizontal bar listens to the inner (depth 1) scroll view.
        final noAutoBars =
            ScrollConfiguration.of(context).copyWith(scrollbars: false);
        if (boundedW) {
          content = SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: content,
          );
        }
        if (boundedH) {
          content = SingleChildScrollView(
            controller: _vertical,
            child: content,
          );
        }
        content = ScrollConfiguration(behavior: noAutoBars, child: content);
        if (boundedH) {
          content = Scrollbar(controller: _vertical, child: content);
        }
        if (boundedW) {
          content = Scrollbar(
            controller: _horizontal,
            notificationPredicate: (n) => n.depth == (boundedH ? 1 : 0),
            child: content,
          );
        }
        return content;
      }),
    );
  }
}

/// The square, pinch-zoomable map box on the phone (Phone-Map.dc.html:
/// 350x350 with `box-shadow: 0 12px 34px rgba(0,0,0,.5)`). Zoom runs from
/// 1x to [maxScale]; content is clipped to the box.
class PhoneMapViewport extends StatelessWidget {
  /// Creates a [side] x [side] viewport around [child] (Phone-Map.dc.html).
  const PhoneMapViewport({
    super.key,
    required this.side,
    required this.child,
    this.maxScale = 3,
    this.rimColor,
    this.controller,
    this.panEnabled = true,
    this.scaleEnabled = true,
  });

  /// Width and height of the box.
  final double side;

  /// Usually a `DungeonMap` sized to fit: `cellSize = side / gridSize`.
  final Widget child;

  /// Largest zoom.
  final double maxScale;

  /// Draws the map's 2 px rim outside the box (pass the palette's wall
  /// colour). The map paints its own rim outside its bounds, which this box
  /// clips at 1x.
  final Color? rimColor;

  /// Lets the caller read or reset the zoom.
  final TransformationController? controller;

  /// Whether one finger pans the zoomed map. A host with a map editor's
  /// drawing tool turns this and [scaleEnabled] off: the editor then
  /// handles two-finger pan and zoom itself (`DungeonMapEditor`).
  final bool panEnabled;

  /// Whether pinching zooms.
  final bool scaleEnabled;

  @override
  Widget build(BuildContext context) {
    final rim = rimColor;
    return SizedBox.square(
      dimension: side,
      child: DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: DelveShadows.mapPhone,
          border: rim == null
              ? null
              : Border.all(
                  color: rim,
                  width: 2,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
        ),
        child: ClipRect(
          child: InteractiveViewer(
            transformationController: controller,
            panEnabled: panEnabled,
            scaleEnabled: scaleEnabled,
            minScale: 1,
            maxScale: maxScale,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
