import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Speaks [message] through the screen reader, when one is running.
///
/// For changes a live region cannot carry: Android only reads a live
/// region when its label changes, so a value that changes under a fixed
/// label (a stepper's "Rooms", the zoom percentage) is announced this way.
void delveAnnounce(BuildContext context, String message) {
  if (message.isEmpty || !SemanticsBinding.instance.semanticsEnabled) return;
  final view = View.maybeOf(context);
  if (view == null) return;
  SemanticsService.sendAnnouncement(
      view, message, Directionality.maybeOf(context) ?? TextDirection.ltr);
}

/// Announces [message] ([delveAnnounce]) each time it changes after the
/// first build, then shows [child] unchanged.
///
/// Nothing is read while [child] is out of sight: a route covered by
/// another keeps building with its tickers off ([TickerMode]), and a hidden
/// form's "Floors 3" would repeat what the screen on top already said.
///
/// Wrap the control whose result should be read out: "Rooms 6" after More
/// rooms, "Zoom 125%" after Zoom in, "Room 8, Boss lair" when a room opens.
class DelveAnnounceOnChange extends StatefulWidget {
  /// Announces [message] when it changes. A null or empty message is
  /// remembered but not read.
  const DelveAnnounceOnChange({
    super.key,
    required this.message,
    required this.child,
  });

  final String? message;
  final Widget child;

  @override
  State<DelveAnnounceOnChange> createState() => _DelveAnnounceOnChangeState();
}

class _DelveAnnounceOnChangeState extends State<DelveAnnounceOnChange> {
  @override
  void didUpdateWidget(DelveAnnounceOnChange old) {
    super.didUpdateWidget(old);
    final m = widget.message;
    if (m != null && m != old.message && TickerMode.of(context)) {
      delveAnnounce(context, m);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
