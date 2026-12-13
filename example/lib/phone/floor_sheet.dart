import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/edit_announcements.dart';
import '../app/session.dart';
import '../app/share_actions.dart' show floorRooms;
import '../app/undo_snack_bar.dart';
import '../desktop/editor_focus.dart';

/// Opens the Floors sheet over the phone map (Phone-Floor-Sheet.dc.html):
/// a modal bottom sheet behind the scrim, from the map's floor chip.
Future<void> showFloorSheet(BuildContext context) {
  final session = DungeonScope.read(context);
  final mapNode = EditorFocus.maybeOf(context)?.mapNode;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    barrierColor: DelveColors.scrim,
    barrierLabel: 'Close floors',
    builder: (context) => FloorSheet(session: session, mapNode: mapNode),
  );
}

TextStyle _inter(double size, FontWeight weight, Color color) =>
    GoogleFonts.getFont('Inter',
        fontSize: size, fontWeight: weight, color: color);

/// The Floors sheet body (Phone-Floor-Sheet.dc.html): "Floors" (Fraunces
/// 21) over "3 of 5 · 15 rooms" with Close; a 56 px row per floor (a 50 px
/// Players-view thumbnail, "Floor 2", "Rooms 6–10 · Stairs down"), the
/// floor on the map checked on a brass tint; "Add floor below" (dashed)
/// and a red "Remove floor 3"; a caption.
///
/// A row shows its floor and closes the sheet. Add and Remove go through
/// [DungeonSession.apply] (one undo step each; removing a floor with rooms
/// or notes shows the cleared-work snackbar, so Remove closes the sheet
/// to leave its Undo in reach). Add is disabled at
/// [DungeonParams.maxFloors]; Remove is hidden on one floor.
class FloorSheet extends StatelessWidget {
  /// The sheet for [session]'s dungeon.
  /// [mapNode], the map screen's map, takes focus when Remove leaves one
  /// floor (the floor chip that opened the sheet is gone then).
  const FloorSheet({super.key, required this.session, this.mapNode});

  final DungeonSession session;
  final FocusNode? mapNode;

  /// Key of floor [i]'s row (0 is the top).
  static ValueKey<String> rowKey(int i) => ValueKey('floor-row-$i');

  /// Key of "Add floor below".
  static const addKey = ValueKey('floor-add');

  /// Key of "Remove floor N".
  static const removeKey = ValueKey('floor-remove');

  /// The note after a floor's rooms: "Entrance" on the top floor, the
  /// final room's label on the last ("Boss lair"), else "Stairs down".
  static String floorNote(Dungeon d, int i) {
    if (i == 0) return 'Entrance';
    if (i == d.floors.length - 1) {
      final last = d.finalRoom;
      return last != null && d.floorOf(last.number) == i
          ? d.roomLabel(last)
          : 'Ending';
    }
    return 'Stairs down';
  }

  static String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// Sets the floor count to [count] ([DungeonSession.apply]) and reads
  /// out what changed ("Floor 3 added"), unless the cleared-work snack bar
  /// shows and says it ("Floor 3 removed · Undo").
  void _applyFloors(BuildContext context, int count) {
    final was = session.dungeon.floors.length;
    final cleared = session.clearedCount;
    session.apply(session.dungeon.params.copyWith(floors: count));
    if (session.clearedCount != cleared && UndoNotesSnackBar.isAbove(context)) {
      return;
    }
    final message = floorCountAnnouncement(was, session.dungeon.floors.length);
    if (message != null) delveAnnounce(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return DelveSheetSurface(
      routeName: 'Floors',
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final d = session.dungeon;
          final n = d.floors.length;
          final current = session.floorIndex.clamp(0, n - 1);
          const max = DungeonParams.maxFloors;
          final next = d.floors
                  .expand((f) => f.rooms)
                  .fold<int>(0, (m, r) => math.max(m, r.number)) +
              1;
          final addNote = session.blankOrigin
              ? 'Floor ${n + 1} · blank'
              : 'Floor ${n + 1} · rooms $next–${next + d.params.rooms - 1}';
          final caption = [
            if (!d.custom) 'Each floor has ${d.params.rooms} rooms.',
            'Stairs line up between floors.',
            'Removing a floor can be undone.',
          ].join(' ');
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            header: true,
                            child: Text('Floors', style: DelveText.roomTitle()),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$n of $max · ${d.totalRooms} '
                            'room${d.totalRooms == 1 ? '' : 's'}',
                            style: DelveText.mono(12, color: DelveColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    DelveIconButton(
                      icon: const DelveIcon(DelveIcons.close),
                      tooltip: 'Close floors',
                      size: DelveIconButtonSize.phone,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label: 'Floors',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < n; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _FloorRow(
                          key: rowKey(i),
                          session: session,
                          index: i,
                          current: i == current,
                          line: '${_cap(floorRooms(d.floors[i]))} · '
                              '${floorNote(d, i)}',
                          onTap: () {
                            session.setFloor(i);
                            Navigator.of(context).pop();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _ActionRow(
                  key: addKey,
                  label: 'Add floor below',
                  note: addNote,
                  icon: DelveIcons.plus,
                  dashed: true,
                  onPressed:
                      n < max ? () => _applyFloors(context, n + 1) : null,
                ),
                if (n > 1) ...[
                  const SizedBox(height: 6),
                  _ActionRow(
                    key: removeKey,
                    label: 'Remove floor $n',
                    note: _cap(floorRooms(d.floors[n - 1])),
                    icon: DelveIcons.trash,
                    danger: true,
                    onPressed: () {
                      _applyFloors(context, n - 1);
                      Navigator.of(context).pop();
                      final node = mapNode;
                      if (n - 1 == 1 && node != null) {
                        EditorFocus.focusFirstSoon(node);
                      }
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  caption,
                  style: const TextStyle(
                      fontSize: 12.5, height: 1.45, color: DelveColors.muted),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One floor: 56 px tall, padding 0 14 0 2, r12, #161D2A with a #232C3D
/// border (the current floor: a brass 7 % tint, a brass 40 % border and a
/// check); a 50 px r9 thumbnail, "Floor 2" (15/600) over the mono line.
class _FloorRow extends StatelessWidget {
  const _FloorRow({
    super.key,
    required this.session,
    required this.index,
    required this.current,
    required this.line,
    required this.onTap,
  });

  final DungeonSession session;
  final int index;
  final bool current;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final layout = session.dungeon.floors[index];
    return DelveTapTarget(
      onTap: onTap,
      selected: current,
      semanticLabel: 'Floor ${index + 1}, ${line.replaceAll('–', ' to ')}'
          '${current ? ', on the map' : ''}',
      focusRadius: DelveRadii.controlLarge,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(2, 2, 14, 2),
        decoration: BoxDecoration(
          color: current ? DelveColors.primaryTint : DelveColors.itemRow,
          borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
          border: Border.all(
              color: current ? DelveColors.primaryBorder : DelveColors.outline),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 50,
                height: 50,
                color: DelveColors.mapWell,
                alignment: Alignment.topLeft,
                // As Phone-Floor-Sheet.dc.html: the map drawn at a 6 px cell,
                // then scaled down to the 50 px tile, so the room numbers
                // shrink with it instead of piling up at their minimum size.
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        alignment: Alignment.topLeft,
                        child: DungeonMap(
                          layout: layout,
                          cellSize: 6,
                          palette: session.palette,
                          view: MapView.players,
                          floorIndex: index,
                          floorCount: session.dungeon.floors.length,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Floor ${index + 1}',
                      style:
                          _inter(15, FontWeight.w600, DelveColors.onSurface)),
                  const SizedBox(height: 2),
                  Text(line,
                      style: DelveText.mono(12, color: DelveColors.muted)),
                ],
              ),
            ),
            if (current) ...[
              const SizedBox(width: 8),
              const CustomPaint(
                size: Size.square(20),
                painter: _CheckPainter(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A brass check (Phone-Floor-Sheet.dc.html: `M4.5 10.5l3.5 3.5 7.5-8`,
/// stroke 2, on a 20 px box).
class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 20;
    final path = Path()
      ..moveTo(4.5 * s, 10.5 * s)
      ..lineTo(8 * s, 14 * s)
      ..lineTo(15.5 * s, 6 * s);
    canvas.drawPath(
        path,
        Paint()
          ..color = DelveColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) => false;
}

/// "Add floor below" (a dashed #2E3950 border, a brass plus on a #182030
/// tile) or "Remove floor 3" (danger text, a #232C3D border, a bin on a
/// danger 10 % tile): 48 px, padding 0 14 0 10, r12, 14.5/600, a mono note
/// at the end.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.label,
    required this.note,
    required this.icon,
    required this.onPressed,
    this.dashed = false,
    this.danger = false,
  });

  final String label;
  final String note;
  final DelveIcons icon;
  final VoidCallback? onPressed;
  final bool dashed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? DelveColors.danger : DelveColors.onSurface;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
      decoration: dashed
          ? null
          : BoxDecoration(
              borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
              border: Border.all(color: DelveColors.outline),
            ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: danger
                  ? DelveColors.dangerTint
                  : DelveColors.surfaceContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: DelveIcon(icon,
                  size: 18,
                  color: danger ? DelveColors.danger : DelveColors.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: _inter(14.5, FontWeight.w600, fg)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              note,
              textAlign: TextAlign.end,
              style: DelveText.mono(12, color: DelveColors.muted),
            ),
          ),
        ],
      ),
    );
    return delveDisabledFade(
      enabled: onPressed != null,
      child: DelveTapTarget(
        onTap: onPressed,
        semanticLabel: label,
        focusRadius: DelveRadii.controlLarge,
        builder: (context, state) => dashed
            ? CustomPaint(painter: const _DashedBorder(), child: row)
            : row,
      ),
    );
  }
}

/// A 1 px dashed #2E3950 border with r12 corners.
class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5),
        const Radius.circular(DelveRadii.controlLarge));
    final paint = Paint()
      ..color = DelveColors.outlineStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in (Path()..addRRect(rrect)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => false;
}
