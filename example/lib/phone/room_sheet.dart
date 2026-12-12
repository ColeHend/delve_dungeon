import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// The selected room's details for [session]: the Phone-Room.dc.html sheet
/// body. Shared by the portrait [RoomSheet] and the landscape side column.
Widget phoneRoomDetail(DungeonSession session, Dungeon dungeon, int n) =>
    RoomDetail(
      key: ValueKey('room-detail-$n'),
      dungeon: dungeon,
      room: dungeon.layout.roomByNumber(n),
      view: session.view,
      purpose: session.purposeOverrides[n],
      onPurposeChanged: (p) => session.setPurpose(n, p),
      notes: session.notes[n] ?? '',
      onNotesChanged: (t) => session.setNote(n, t),
      onClose: () => session.selectRoom(null),
    );

/// The room sheet over the phone map (Phone-Room.dc.html: a 376 px panel
/// pinned to the bottom, r22 top corners, #131924, padding 8 16 18).
///
/// Shows while the session has a selected room, sliding up in 180 ms and
/// back down when the selection clears. Place it in a [Stack] with
/// `Positioned(left: 0, right: 0, bottom: 0)`; [maxHeight] is the space it
/// may cover (the Stack's height), so it never reaches above that.
///
/// The keyboard pushes it up (it reads `viewInsets.bottom`, so the
/// enclosing Scaffold should not resize for the keyboard) and its content
/// scrolls, so the DM notes field stays visible. Dragging the top of the
/// sheet down closes it.
class RoomSheet extends StatefulWidget {
  /// A sheet no taller than [maxHeight].
  const RoomSheet({super.key, required this.maxHeight});

  /// The sheet's full height in Phone-Room.dc.html.
  static const double designHeight = 376;

  /// How tall the drag strip at the top of the sheet is: the handle and
  /// the room header row.
  static const double dragStripHeight = 72;

  /// Height available to the sheet (the map screen's body); it never grows
  /// past this.
  final double maxHeight;

  @override
  State<RoomSheet> createState() => _RoomSheetState();
}

class _RoomSheetState extends State<RoomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  // What the sheet shows; kept while it slides out after the selection is
  // cleared (the dungeon may already be a new one by then).
  Dungeon? _dungeon;
  int? _room;
  double _height = RoomSheet.designHeight;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = DungeonScope.of(context);
    final n = session.selectedRoom;
    if (n != null) {
      _dungeon = session.dungeon;
      _room = n;
      if (_controller.status != AnimationStatus.forward &&
          _controller.status != AnimationStatus.completed) {
        _controller.forward();
      }
    } else if (_controller.status != AnimationStatus.reverse &&
        _controller.status != AnimationStatus.dismissed) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() => DungeonScope.read(context).selectRoom(null);

  void _onDragUpdate(DragUpdateDetails d) {
    if (_height <= 0) return;
    _controller.value -= d.primaryDelta! / _height;
  }

  void _onDragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v > 300 || _controller.value < 0.6) {
      _close();
    } else {
      _controller.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // The home-indicator inset only applies while the sheet touches the
    // bottom edge; with the keyboard up it sits on the keyboard instead.
    final bottomPad = keyboard > 0 ? 0.0 : mq.viewPadding.bottom;
    // Larger text makes the header and rows taller; the sheet grows with
    // it (up to 1.4x) so it still shows more than the header.
    final grow = mq.textScaler.scale(1).clamp(1.0, 1.4);
    _height = math.max(
        0.0,
        math.min(RoomSheet.designHeight * grow + bottomPad,
            widget.maxHeight - keyboard));

    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        if (_controller.value == 0 && session.selectedRoom == null) {
          return const SizedBox.shrink();
        }
        return FractionalTranslation(
          translation: Offset(0, 1 - _curve.value),
          child: child,
        );
      },
      child: _content(session, keyboard),
    );
  }

  Widget _content(DungeonSession session, double keyboard) {
    final dungeon = _dungeon;
    final n = _room;
    if (dungeon == null || n == null) return const SizedBox.shrink();
    // Always wrapped, with the bottom padding removed only while the
    // keyboard is up: adding the MediaQuery when the keyboard opened would
    // change the tree above the DM notes field, remount it, and drop its
    // focus (closing the keyboard again).
    final sheet = MediaQuery.removeViewPadding(
      context: context,
      removeBottom: keyboard > 0,
      child: DelveSheetSurface(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
        child: SingleChildScrollView(
          child: phoneRoomDetail(session, dungeon, n),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: _height,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          child: Stack(
            children: [
              Positioned.fill(child: sheet),
              // The handle and the header row: dragging here pulls the sheet
              // down. Taps fall through to the close button underneath.
              // Off while the keyboard is up: the content scrolls then, and
              // a drag over it should scroll, not close the sheet.
              if (keyboard == 0)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  // The header row grows with the text size; so does the
                  // strip that pulls the sheet down.
                  height: MediaQuery.textScalerOf(context)
                      .scale(RoomSheet.dragStripHeight)
                      .clamp(RoomSheet.dragStripHeight, 160.0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    excludeFromSemantics: true,
                    onVerticalDragUpdate: _onDragUpdate,
                    onVerticalDragEnd: _onDragEnd,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
