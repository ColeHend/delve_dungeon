import 'package:flutter/material.dart';

import '../delve_theme.dart';

/// The design's keyboard focus mark: `outline: 2px solid #E2A84B;
/// outline-offset: 2px` on `:focus-visible` (Main.dc.html, Rules.dc.html).
///
/// Paints outside the child's box, so it never changes layout. With
/// [inset] it paints the same 2 px ring 2 px inside the box instead, for a
/// control inside a clipped list (a row of a rounded card), where a ring
/// outside the row would cross the card's border.
class DelveFocusRing extends StatelessWidget {
  /// Draws the ring around [child] while [focused]. [radius] is the child's
  /// own corner radius; the ring follows it, grown by the offset (shrunk by
  /// it when [inset]). [borderRadius], when given, replaces [radius] with
  /// one radius per corner.
  const DelveFocusRing({
    super.key,
    required this.child,
    required this.focused,
    this.radius = 10,
    this.borderRadius,
    this.inset = false,
  });

  final Widget child;
  final bool focused;
  final double radius;
  final BorderRadius? borderRadius;
  final bool inset;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: focused
            ? _RingPainter(borderRadius ?? BorderRadius.circular(radius), inset)
            : null,
        child: child,
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.radius, this.inset);
  final BorderRadius radius;
  final bool inset;

  // 2 px offset plus half the 2 px stroke.
  static const _grow = 3.0;

  static Radius _adjust(Radius r, double by) => Radius.elliptical(
      (r.x + by).clamp(0.0, double.infinity),
      (r.y + by).clamp(0.0, double.infinity));

  @override
  void paint(Canvas canvas, Size size) {
    final by = inset ? -_grow : _grow;
    final rect = (Offset.zero & size).inflate(by);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        rect,
        topLeft: _adjust(radius.topLeft, by),
        topRight: _adjust(radius.topRight, by),
        bottomLeft: _adjust(radius.bottomLeft, by),
        bottomRight: _adjust(radius.bottomRight, by),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = DelveColors.primary,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.radius != radius || old.inset != inset;
}

/// Interaction state handed to a [DelveTapTarget] builder.
@immutable
class DelveTapState {
  /// See [DelveTapTarget].
  const DelveTapState({
    required this.enabled,
    required this.hovered,
    required this.pressed,
    required this.focused,
  });

  final bool enabled;
  final bool hovered;
  final bool pressed;

  /// Keyboard focus (the design's `:focus-visible`), not pointer focus.
  final bool focused;
}

/// The behavior every custom control in the kit shares: tap and pointer
/// press, Enter / Space activation, keyboard focus with [DelveFocusRing],
/// a click (or not-allowed when disabled) cursor, an optional tooltip, and
/// one semantics node carrying the control's role and state.
///
/// Built for the artboards' `<button>`s (Main, Phone-Generate, Phone-Map,
/// Rules). The hit target is the whole built box.
class DelveTapTarget extends StatefulWidget {
  /// Builds an interactive box. [onTap] null disables it: no taps, not
  /// focusable, semantics enabled = false.
  ///
  /// [semanticLabel] replaces the text of the built child for screen
  /// readers (the design's aria-label); without it the child's own text is
  /// read. [toggled], [selected] and [expanded] set those semantics flags
  /// when non-null ([expanded] for buttons that open a menu). [link] marks
  /// a text link: read as a link, not a button.
  ///
  /// [hoverOverlay] paints the theme's 6 % brass wash
  /// ([DelveColors.hoverOverlay]) over the control while a mouse hovers it
  /// on desktop; turn it off for controls whose builder draws its own
  /// hover state from [DelveTapState.hovered].
  ///
  /// [focusBorderRadius], when given, replaces [focusRadius] with one radius
  /// per corner for both the ring and the hover wash; [focusInset] draws the
  /// ring inside the box ([DelveFocusRing.inset]).
  const DelveTapTarget({
    super.key,
    required this.builder,
    this.onTap,
    this.semanticLabel,
    this.semanticHint,
    this.semanticValue,
    this.tooltip,
    this.focusRadius = 10,
    this.focusBorderRadius,
    this.focusInset = false,
    this.button = true,
    this.toggled,
    this.selected,
    this.inMutuallyExclusiveGroup = false,
    this.expanded,
    this.link = false,
    this.hoverOverlay = true,
    this.focusNode,
    this.autofocus = false,
  });

  final Widget Function(BuildContext context, DelveTapState state) builder;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final String? semanticHint;
  final String? semanticValue;
  final String? tooltip;
  final double focusRadius;
  final BorderRadius? focusBorderRadius;
  final bool focusInset;
  final bool button;
  final bool? toggled;
  final bool? selected;
  final bool inMutuallyExclusiveGroup;
  final bool? expanded;
  final bool link;
  final bool hoverOverlay;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<DelveTapTarget> createState() => _DelveTapTargetState();
}

class _DelveTapTargetState extends State<DelveTapTarget> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  void _setPressed(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  void didUpdateWidget(DelveTapTarget old) {
    super.didUpdateWidget(old);
    if (!_enabled) {
      _pressed = false;
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    final state = DelveTapState(
      enabled: enabled,
      hovered: enabled && _hovered,
      pressed: enabled && _pressed,
      focused: enabled && _focused,
    );
    Widget content = widget.builder(context, state);
    if (widget.semanticLabel != null) {
      content = ExcludeSemantics(child: content);
    }
    if (widget.hoverOverlay && state.hovered) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          color: DelveColors.hoverOverlay,
          borderRadius: widget.focusBorderRadius ??
              BorderRadius.circular(widget.focusRadius),
        ),
        child: content,
      );
    }
    content = DelveFocusRing(
      focused: state.focused,
      radius: widget.focusRadius,
      borderRadius: widget.focusBorderRadius,
      inset: widget.focusInset,
      child: content,
    );
    content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: enabled ? widget.onTap : null,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      child: content,
    );
    content = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      mouseCursor:
          enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onTap?.call();
          return null;
        }),
      },
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      child: content,
    );
    // The tooltip sits inside the control's semantics node, so the two
    // share one node instead of the tooltip adding an empty parent.
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      content = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        child: content,
      );
    }
    content = Semantics(
      container: true,
      button: widget.button && !widget.link,
      link: widget.link ? true : null,
      enabled: enabled,
      toggled: widget.toggled,
      selected: widget.selected,
      expanded: widget.expanded,
      inMutuallyExclusiveGroup: widget.inMutuallyExclusiveGroup ? true : null,
      label: widget.semanticLabel,
      hint: widget.semanticHint,
      value: widget.semanticValue,
      onTap: enabled ? widget.onTap : null,
      child: content,
    );
    return content;
  }
}

/// Fades a disabled control to [DelveOpacity.disabled] (`opacity: .45` in
/// the artboards).
Widget delveDisabledFade({required bool enabled, required Widget child}) =>
    enabled ? child : Opacity(opacity: DelveOpacity.disabled, child: child);
