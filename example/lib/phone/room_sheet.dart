import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/edit_details.dart';
import '../app/session.dart';
import '../desktop/editor_focus.dart';
import 'selection_bar.dart';

/// The selected room's details for [session]: the Phone-Room.dc.html sheet
/// body, with the Phone-Room-Edit.dc.html "Edit room" section in the DM
/// view. Shared by the portrait [RoomSheet] and the landscape side column.
/// The locked and secret doors are buttons that select that door (the
/// room closes and the selection bar takes focus).
Widget phoneRoomDetail(
    BuildContext context, DungeonSession session, Dungeon dungeon, int n) {
  final room = dungeon.roomByNumber(n)!.room;
  final floor = dungeon.floorOf(n) ?? 0;
  return RoomDetail(
    key: ValueKey('room-detail-$n'),
    dungeon: dungeon,
    room: room,
    view: session.view,
    purpose: session.purposeOverrides[n],
    onPurposeChanged: (p) => session.setPurpose(n, p),
    notes: session.notes[n] ?? '',
    onNotesChanged: (t) => session.setNote(n, t),
    onClose: () => session.selectRoom(null),
    onDoorTap: (o) {
      // Doors are selected with Select (a drawing tool may still be on
      // after drawing this room).
      session.setTool(DelveTool.select);
      session.select(OpeningSelection(floor, GridEdge(o.x, o.y, o.vertical)));
      EditorFocus.focusCardSoon(context, within: PhoneSelectionBar.doorTypeKey);
    },
    editSection: PhoneRoomEditSection(
        session: session, dungeon: dungeon, room: room, floor: floor),
  );
}

/// The room sheet's "Edit room" section (Phone-Room-Edit.dc.html): kind
/// pills (the kinds this floor allows, [roomKindChoices]; picking one drops
/// the room's purpose override in the same undo step), Size and Position
/// steppers with 44 px buttons, a red "Delete room" and its note. Edits go
/// through [runRoomEdit]; deleting the room closes the sheet and moves
/// focus into the map.
class PhoneRoomEditSection extends StatelessWidget {
  /// The section for [room], on floor [floor] of [dungeon].
  const PhoneRoomEditSection({
    super.key = sectionKey,
    required this.session,
    required this.dungeon,
    required this.room,
    required this.floor,
  });

  final DungeonSession session;
  final Dungeon dungeon;
  final Room room;
  final int floor;

  /// Key of the section.
  static const sectionKey = ValueKey('phone-room-edit');

  /// Key of "Delete room".
  static const deleteKey = ValueKey('phone-delete-room');

  /// The note under "Delete room".
  static const lootNote = 'Adding or deleting a room re-rolls where loot sits.';

  static Widget _label(String text, [String? trailing]) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ExcludeSemantics(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 13, color: DelveColors.onSurfaceVariant)),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(trailing,
                  textAlign: TextAlign.end,
                  style: DelveText.mono(12, color: DelveColors.muted)),
            ),
          ],
        ],
      );

  static Widget _stepper({
    required Key key,
    required String label,
    required String value,
    String? increased,
    String? decreased,
    required String decrementLabel,
    required String incrementLabel,
    DelveIcons decrementIcon = DelveIcons.minus,
    DelveIcons incrementIcon = DelveIcons.plus,
    VoidCallback? onDecrement,
    VoidCallback? onIncrement,
  }) =>
      DelveCompactStepper(
        key: key,
        label: label,
        // runEdit reads out every move and resize, from here or a drag on
        // the map.
        announceChanges: false,
        showLabel: false,
        valueText: value,
        increasedValue: increased,
        decreasedValue: decreased,
        decrementLabel: decrementLabel,
        incrementLabel: incrementLabel,
        decrementIcon: decrementIcon,
        incrementIcon: incrementIcon,
        height: 44,
        buttonWidth: 44,
        buttonColor: DelveColors.surfaceContainer,
        valueStyle: _valueStyle,
        valueRadius: DelveRadii.controlLarge,
        onDecrement: onDecrement,
        onIncrement: onIncrement,
      );

  static TextStyle get _valueStyle =>
      DelveText.mono(18, weight: FontWeight.w700);

  /// Two steppers side by side ([between] marks the gap), or one above
  /// the other when the row is too narrow for a two-digit value between
  /// each stepper's 44 px buttons (the landscape room column, large text).
  static Widget _pair(BuildContext context, Widget a, Widget b,
          {String? between}) =>
      LayoutBuilder(builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: '88', style: _valueStyle),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final need = 2 * 44 + painter.width + 16;
        painter.dispose();
        if ((box.maxWidth - 20) / 2 < need) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [a, const SizedBox(height: 8), b],
          );
        }
        return Row(
          children: [
            Expanded(child: a),
            SizedBox(
              width: 20,
              child: between == null
                  ? null
                  : ExcludeSemantics(
                      child: Text(between,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: DelveColors.muted)),
                    ),
            ),
            Expanded(child: b),
          ],
        );
      });

  @override
  Widget build(BuildContext context) {
    final layout = dungeon.floors[floor];
    final n = room.number;

    void edit(EditOp op) => runRoomEdit(context, session, n, op);

    VoidCallback? resize(int dw, int dh) {
      final r = resizedRoomRect(layout, room, dw, dh);
      return r == null ? null : () => edit(ResizeRoom(n, r));
    }

    VoidCallback? move(int dx, int dy) => canMoveRoom(layout, room, dx, dy)
        ? () => edit(MoveRoom(n, dx, dy))
        : null;

    const gap = SizedBox(height: 16);
    const labelGap = SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text('EDIT ROOM',
                style: DelveText.overline(letterSpacing: 1.4)),
          ),
          gap,
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Kind',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _label('Kind'),
                labelGap,
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k
                        in roomKindChoices(room, floor, dungeon.floors.length))
                      DelvePill(
                        key: ValueKey('kind-${k.name}'),
                        label: k.label,
                        // "Fight" is also a purpose chip on this sheet.
                        semanticLabel: '${k.label}, room kind',
                        selected: k == room.kind,
                        height: 36,
                        fontSize: 13,
                        horizontalPadding: 12,
                        // The current kind keeps a callback so it is drawn
                        // enabled.
                        onTap: () {
                          if (k != room.kind) edit(SetRoomKind(n, k));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          gap,
          _label(
              'Size',
              '${room.width} × ${room.height} squares · '
                  '${room.widthFt} × ${room.heightFt} ft'),
          labelGap,
          _pair(
            context,
            _stepper(
              key: const ValueKey('room-width'),
              label: 'Room width (squares)',
              value: '${room.width}',
              increased: '${room.width + 1}',
              decreased: '${room.width - 1}',
              decrementLabel: 'Narrower',
              incrementLabel: 'Wider',
              onDecrement: resize(-1, 0),
              onIncrement: resize(1, 0),
            ),
            _stepper(
              key: const ValueKey('room-height'),
              label: 'Room height (squares)',
              value: '${room.height}',
              increased: '${room.height + 1}',
              decreased: '${room.height - 1}',
              decrementLabel: 'Shorter',
              incrementLabel: 'Taller',
              onDecrement: resize(0, -1),
              onIncrement: resize(0, 1),
            ),
            between: '×',
          ),
          gap,
          _label('Position',
              'Top-left corner at ${columnLabel(room.x)} ${room.y + 1}'),
          labelGap,
          _pair(
            context,
            _stepper(
              key: const ValueKey('room-column'),
              label: 'Column',
              value: columnLabel(room.x),
              increased: columnLabel(room.x + 1),
              decreased: room.x > 0 ? columnLabel(room.x - 1) : null,
              decrementLabel: 'Move left one column',
              incrementLabel: 'Move right one column',
              decrementIcon: DelveIcons.chevronLeft,
              incrementIcon: DelveIcons.chevronRight,
              onDecrement: move(-1, 0),
              onIncrement: move(1, 0),
            ),
            _stepper(
              key: const ValueKey('room-row'),
              label: 'Row',
              value: '${room.y + 1}',
              increased: '${room.y + 2}',
              decreased: '${room.y}',
              decrementLabel: 'Move up one row',
              incrementLabel: 'Move down one row',
              decrementIcon: DelveIcons.chevronUp,
              incrementIcon: DelveIcons.chevronDown,
              onDecrement: move(0, -1),
              onIncrement: move(0, 1),
            ),
          ),
          gap,
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-12, 0),
              child: DelveTapTarget(
                key: deleteKey,
                onTap: () {
                  if (runRoomEdit(context, session, n, DeleteRoom(n))) {
                    final node = EditorFocus.maybeOf(context)?.mapNode;
                    if (node != null) EditorFocus.focusFirstSoon(node);
                  }
                },
                focusRadius: DelveRadii.controlLarge,
                builder: (context, state) => Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DelveIcon(DelveIcons.trash,
                          size: 16, color: DelveColors.danger),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text('Delete room',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: DelveColors.danger)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          const Text(lootNote,
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: DelveColors.muted)),
        ],
      ),
    );
  }
}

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
        // The sides' 16 px are inside the scroll view, so the purpose chips
        // can still run out to the sheet's edges once the content scrolls
        // (the viewport clips then).
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 18),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: phoneRoomDetail(context, session, dungeon, n),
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
