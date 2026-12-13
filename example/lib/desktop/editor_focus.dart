import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/edit_announcements.dart';
import '../app/session.dart';
import '../app/undo_snack_bar.dart';

/// The focus nodes the desktop editor's map shortcuts look for
/// ([EditorScreen]): the map editor's ([mapNode], which the map takes on a
/// pointer down) and the inspector's edit card ([cardNode]). Arrows,
/// Delete and tool letters act only while focus is inside one of them.
class EditorFocus extends InheritedWidget {
  /// Provides [mapNode] and [cardNode] to [child].
  const EditorFocus({
    super.key,
    required this.mapNode,
    required this.cardNode,
    required super.child,
  });

  /// Wraps the map editor (skipped by Tab: the rooms inside are the stops).
  final FocusNode mapNode;

  /// Wraps the inspector's selected room, door, trap or stairs card.
  final FocusNode cardNode;

  /// The nearest [EditorFocus], or null outside the editor screen (a pane
  /// pumped on its own in a test).
  static EditorFocus? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EditorFocus>();

  /// Whether [node] has the primary focus or is an ancestor of it.
  static bool holds(FocusNode? node) {
    final focus = FocusManager.instance.primaryFocus;
    if (node == null || focus == null) return false;
    return focus == node || focus.ancestors.contains(node);
  }

  /// After the next frame, focuses the top-left control of the card in
  /// [cardNode] (the card that replaced the one whose control was used, or
  /// the empty card's "Add room"). A card button that changes the
  /// selection takes itself away; without this, focus would fall back to
  /// whatever the editor had focused before. Does nothing outside the
  /// editor screen. With [within], the first control inside the widget
  /// with that key is preferred (a room card's "Edit room" section).
  static void focusCardSoon(BuildContext context, {Key? within}) {
    final node = maybeOf(context)?.cardNode;
    if (node != null) focusFirstSoon(node, within: within);
  }

  /// After the next frame, focuses the top-left control under [node] (see
  /// [focusCardSoon]).
  static void focusFirstSoon(FocusNode node, {Key? within}) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (node.context == null) return;
        final targets = node.traversalDescendants.toList()
          ..sort((a, b) {
            final dy = a.rect.top.compareTo(b.rect.top);
            return dy != 0 ? dy : a.rect.left.compareTo(b.rect.left);
          });
        if (targets.isEmpty) return;
        final preferred =
            within == null ? null : targets.where((t) => _inside(t, within));
        (preferred == null || preferred.isEmpty ? targets : preferred)
            .first
            .requestFocus();
      })
      ..ensureVisualUpdate();
  }

  static bool _inside(FocusNode node, Key key) {
    var found = false;
    node.context?.visitAncestorElements((e) {
      found = e.widget.key == key;
      return !found;
    });
    return found;
  }

  @override
  bool updateShouldNotify(EditorFocus oldWidget) =>
      mapNode != oldWidget.mapNode || cardNode != oldWidget.cardNode;
}

/// Shows why an edit was refused in the app's transient snack bar and
/// reads it out.
void showEditRefusal(BuildContext context, String reason) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(reason)));
  delveAnnounce(context, reason);
}

/// Applies [op] to the floor on screen ([DungeonSession.edit]); a refusal
/// is shown with [showEditRefusal]. Returns whether it went through.
///
/// An edit that went through is read out ([editAnnouncement]: "Room 9
/// added", "Door: locked"), unless it showed the cleared-work snack bar
/// ([UndoNotesSnackBar]), which carries the same news ("Room 4 and its
/// notes deleted"), or changed nothing ([DungeonSession.edit]).
bool runEdit(BuildContext context, DungeonSession session, EditOp op) {
  final before = session.dungeon;
  final floor = session.floorIndex;
  final cleared = session.clearedCount;
  final result = session.edit(op);
  switch (result) {
    case EditRefused(:final reason):
      showEditRefusal(context, reason);
      return false;
    case EditApplied():
      final barSaysIt =
          session.clearedCount != cleared && UndoNotesSnackBar.isAbove(context);
      // An edit that changed nothing has nothing to say.
      if (!barSaysIt && !identical(before, session.dungeon)) {
        final message =
            editAnnouncement(op, result, before, session.dungeon, floor: floor);
        if (message != null) delveAnnounce(context, message);
      }
      return true;
  }
}

/// Applies [op], an edit of room [number], on the floor that holds it
/// (showing that floor first), as [runEdit] does.
bool runRoomEdit(
    BuildContext context, DungeonSession session, int number, EditOp op) {
  final floor = session.dungeon.floorOf(number);
  if (floor != null) session.setFloor(floor);
  return runEdit(context, session, op);
}

/// Why [addFreeRoom] added nothing.
const noFreeSpotRefusal = 'No free spot for a 3 × 3 room on this floor';

/// Adds a 3 × 3 room at the first free spot on the floor on screen
/// ([firstFreeRect]) through [runEdit], or says why not
/// ([noFreeSpotRefusal]): the way to add a room without a drag, on both
/// hosts. Returns whether it was added.
bool addFreeRoom(BuildContext context, DungeonSession session) {
  final layout = session.dungeon.floors[session.floorIndex];
  final rect = firstFreeRect(layout, 3, 3);
  if (rect == null) {
    showEditRefusal(context, noFreeSpotRefusal);
    return false;
  }
  return runEdit(context, session, AddRoom(rect));
}
