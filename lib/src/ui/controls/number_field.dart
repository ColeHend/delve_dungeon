import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// A digits-only number input: the desktop grid Width / Height fields
/// (Main.dc.html lines 98-100) and, with [compact], the Rules page's table
/// fields (Rules.dc.html `.fld`).
///
/// Regular: 38 px r10, padding 0 10, #2E3950 border on #0F141D, mono 15
/// #E8ECF3. Compact: 30 px r7, padding 0 6, mono 13, centred.
///
/// Only values in [min]..[max] reach [onChanged]; anything else stays in
/// the box while it has focus and reverts to [value] when focus leaves.
class DelveNumberField extends StatefulWidget {
  /// A field showing [value]. [semanticLabel] is its accessible name
  /// ("Width (squares)", "Small rooms, minimum"); [label], when given, is
  /// also drawn above the box (12 px #8792A8, gap 4) as in Main. [width]
  /// fixes the box width; by default it fills the parent.
  const DelveNumberField({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 9999,
    required this.semanticLabel,
    this.semanticHint,
    this.width,
    this.label,
    this.compact = false,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final String semanticLabel;

  /// Read after the value, e.g. the unit a table shows beside the box.
  final String? semanticHint;
  final double? width;
  final String? label;
  final bool compact;

  @override
  State<DelveNumberField> createState() => _DelveNumberFieldState();
}

class _DelveNumberFieldState extends State<DelveNumberField> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.value}');
  final FocusNode _focus = FocusNode(debugLabel: 'DelveNumberField');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(DelveNumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value &&
        int.tryParse(_controller.text) != widget.value) {
      _controller.text = '${widget.value}';
    }
  }

  void _onFocus() {
    if (!_focus.hasFocus) {
      final v = int.tryParse(_controller.text);
      if (v == null || v < widget.min || v > widget.max) {
        _controller.text = '${widget.value}';
      }
    }
    setState(() {});
  }

  void _onText(String text) {
    final v = int.tryParse(text);
    if (v != null && v >= widget.min && v <= widget.max && v != widget.value) {
      widget.onChanged(v);
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final radius = compact ? DelveRadii.toggleDesktop : DelveRadii.control;
    final digits = '${widget.max}'.length;
    final fontSize = compact ? 13.0 : 15.0;
    // The design's height, grown with the text size so the digits are
    // never cut (mono's normal line height is 1.32).
    final line = MediaQuery.textScalerOf(context).scale(fontSize) * 1.32;
    final height = math.max(compact ? 30.0 : 38.0, line + 6);
    final Widget box = DelveFocusRing(
      focused: _focus.hasFocus,
      radius: radius,
      child: Container(
        width: widget.width,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: DelveColors.surfaceSunken,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: MergeSemantics(
          child: Semantics(
            label: widget.semanticLabel,
            hint: widget.semanticHint,
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              decoration: null,
              keyboardType: TextInputType.number,
              textAlign: compact ? TextAlign.center : TextAlign.start,
              textAlignVertical: TextAlignVertical.center,
              maxLines: 1,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(digits),
              ],
              cursorColor: DelveColors.primary,
              style: DelveText.mono(fontSize),
              onChanged: _onText,
              onSubmitted: (_) => _focus.unfocus(),
            ),
          ),
        ),
      ),
    );
    if (widget.label == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(widget.label!,
              style: kitInter(12, color: DelveColors.muted)),
        ),
        const SizedBox(height: 4),
        box,
      ],
    );
  }
}
