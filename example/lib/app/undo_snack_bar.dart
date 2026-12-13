import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import 'library.dart';
import 'session.dart';

/// The undo SnackBar's text when only DM notes (or purposes) went.
const kNotesCleared = 'DM notes cleared';

/// The undo SnackBar's text when a new map replaced hand edits.
const kEditsCleared = 'Map edits cleared';

/// The undo SnackBar's text when a new map replaced hand edits and notes.
const kEditsAndNotesCleared = 'Map edits and DM notes cleared';

/// The undo SnackBar's text for [what], the session's
/// [DungeonSession.lastCleared]: "Room 4 and its notes deleted", "Floor 3
/// removed" or "Floors 3–5 removed", "Map edits and DM notes cleared",
/// "Map edits cleared" or [kNotesCleared].
String clearedWorkText(ClearedWork? what) {
  if (what == null) return kNotesCleared;
  if (what.room case final room?) return 'Room $room and its notes deleted';
  if (what.floor case final floor?) {
    final to = what.toFloor;
    return to != null && to > floor
        ? 'Floors $floor–$to removed'
        : 'Floor $floor removed';
  }
  if (what.edits) return what.notes ? kEditsAndNotesCleared : kEditsCleared;
  return kNotesCleared;
}

/// What screen readers call the undo SnackBar's action for [what]: "Undo"
/// plus what it brings back ([kUndoNotesSemanticLabel] for notes).
String clearedWorkUndoLabel(ClearedWork? what) {
  if (what == null) return kUndoNotesSemanticLabel;
  if (what.room case final room?) return 'Undo, restore room $room';
  if (what.floor case final floor?) {
    final to = what.toFloor;
    return to != null && to > floor
        ? 'Undo, restore floors $floor to $to'
        : 'Undo, restore floor $floor';
  }
  if (what.edits) {
    return what.notes
        ? 'Undo, restore the map edits and DM notes'
        : 'Undo, restore the map edits';
  }
  return kUndoNotesSemanticLabel;
}

/// The undo SnackBar's action label.
const kUndoLabel = 'Undo';

/// What screen readers call the undo SnackBar's action: the visible
/// "Undo" plus what it undoes, so it is not mistaken for the desktop top
/// bar's own Undo button.
const kUndoNotesSemanticLabel = 'Undo, restore the DM notes';

/// Shows "DM notes cleared · Undo" (Landing-Details.dc.html, "Undo after a
/// new map"; Phone-Ways-Back.dc.html) each time a change throws work away:
/// whenever the session's [DungeonSession.clearedCount] goes up (Generate,
/// the phone dice, a seed, rooms, size or grid change, a deleted room with
/// notes, removed floors, a new map over hand edits). The text says what
/// went ([clearedWorkText] of [DungeonSession.lastCleared]). Undo runs
/// [DungeonSession.undo], which brings the old map back with its notes;
/// the autosave then writes
/// them into the open entry (or, when the entry was not saved since, finds
/// nothing to write).
///
/// The landing screen wraps its dungeon route in this, so it exists only
/// with a [DungeonLibrary]: without one nothing listens and the app shows
/// no such SnackBar.
///
/// The SnackBar is the app's themed one (#1B2332, r10, 1 px #2E3950,
/// floating 15 from the sides and 10 above the bottom, Inter 14 #E8ECF3
/// text) at least 48 tall with padding 0 8 0 16, its action the design's
/// brass Inter 14/600 "Undo", 36 tall with padding 0 12, 12 after the text
/// ([UndoNotesSnackBar.undoKey]; drawn in the content, as a kit control,
/// because [SnackBarAction] has the stock button's 16 px padding). It
/// grows with large text instead of clipping. It closes by itself when the map changes
/// again (Ctrl+Z on desktop, a reroll, an edit, another dungeon opening) or
/// its notes or purposes change, since Undo would then undo something
/// else or hide the new notes; when another page (House rules)
/// covers the route, since the messenger would show it there too; and
/// when the route goes away. It
/// times out like any SnackBar, except for screen reader users
/// ([MediaQueryData.accessibleNavigation]), for whom it stays until
/// dismissed. On phones it floats above the peeking loot sheet, whose
/// height the map reports through [SnackBarClearance].
///
/// Reads the session from [DungeonScope] and the library from
/// [DungeonLibraryScope].
class UndoNotesSnackBar extends StatefulWidget {
  /// Listens to the session above while [child] is shown.
  const UndoNotesSnackBar({super.key, required this.child});

  /// The dungeon route's content.
  final Widget child;

  /// Key of the SnackBar's Undo action.
  static const undoKey = ValueKey('undo-notes-cleared');

  /// Whether the cleared-work SnackBar shows for changes made under
  /// [context] (an [UndoNotesSnackBar] is above it: the landing's dungeon
  /// route). Announcements its text already carries are skipped then.
  static bool isAbove(BuildContext context) =>
      context.findAncestorWidgetOfExactType<UndoNotesSnackBar>() != null;

  @override
  State<UndoNotesSnackBar> createState() => _UndoNotesSnackBarState();
}

class _UndoNotesSnackBarState extends State<UndoNotesSnackBar> {
  final _clearance = SnackBarClearance();
  DungeonSession? _session;
  ScaffoldMessengerState? _messenger;
  int _seen = 0;

  /// The SnackBar showing (or queued), with the map and reset it belongs
  /// to.
  _Shown? _shown;

  /// The route's secondary animation, which runs while another page
  /// slides over the route (not for sheets or dialogs).
  Animation<double>? _covered;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    final covered = ModalRoute.of(context)?.secondaryAnimation;
    if (covered != _covered) {
      _covered?.removeStatusListener(_onCovered);
      _covered = covered?..addStatusListener(_onCovered);
    }
    final session = DungeonScope.read(context);
    if (session == _session) return;
    _session?.removeListener(_onSession);
    _session = session..addListener(_onSession);
    _seen = session.clearedCount;
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    _covered?.removeStatusListener(_onCovered);
    _close();
    super.dispose();
  }

  /// The messenger shows its SnackBar on every root Scaffold, so a page
  /// pushed over the route (House rules) would show it too, at the phone
  /// map's clearance and acting on a dungeon out of sight: close it.
  void _onCovered(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) _close();
  }

  void _onSession() {
    final session = _session!;
    if (session.clearedCount > _seen) {
      _seen = session.clearedCount;
      _show(session);
    } else if (_shown?.matches(session) == false) {
      _close();
    }
  }

  void _show(DungeonSession session) {
    final messenger = _messenger;
    if (messenger == null || !mounted) return;
    if (_covered != null && !_covered!.isDismissed) return;
    final media = MediaQuery.of(context);
    final shown = _Shown.of(session);
    final what = session.lastCleared;
    final bar = SnackBar(
      // The theme's floating margin (15, 5, 15, 10), lifted over the phone
      // map's loot peek.
      margin: EdgeInsets.fromLTRB(15, 5, 15, 10 + _clearance.bottom),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 0),
      persist: media.accessibleNavigation,
      onVisible: shown.becameVisible,
      content: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(clearedWorkText(what)),
              ),
            ),
            const SizedBox(width: 12),
            _UndoButton(
                onTap: () => _undo(shown),
                semanticLabel: clearedWorkUndoLabel(what)),
          ],
        ),
      ),
    );
    _close();
    messenger.hideCurrentSnackBar();
    shown.controller = messenger.showSnackBar(bar);
    _shown = shown;
    shown.controller!.closed.then((_) {
      if (_shown == shown) _shown = null;
    });
  }

  /// Undo, unless the dungeon it belongs to has gone (the route is
  /// leaving, so the library has stopped saving, or the map has changed).
  void _undo(_Shown shown) {
    final session = _session;
    _close();
    if (!mounted || session == null || !shown.matches(session)) return;
    if (DungeonLibraryScope.read(context)?.isEditing == false) return;
    session.undo();
  }

  void _close() {
    final shown = _shown;
    _shown = null;
    shown?.close();
  }

  @override
  Widget build(BuildContext context) =>
      SnackBarClearanceScope(clearance: _clearance, child: widget.child);
}

/// The SnackBar's "Undo" (Landing-Details.dc.html): 36 tall at least,
/// padding 0 12, r12 focus ring, brass Inter 14/600 text that lightens on
/// hover, read as [semanticLabel] ([kUndoNotesSemanticLabel] for notes).
class _UndoButton extends StatelessWidget {
  const _UndoButton({required this.onTap, required this.semanticLabel});

  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => DelveTapTarget(
        key: UndoNotesSnackBar.undoKey,
        onTap: onTap,
        semanticLabel: semanticLabel,
        hoverOverlay: false,
        focusRadius: DelveRadii.controlLarge,
        builder: (context, state) => Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              kUndoLabel,
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  color: state.hovered || state.pressed || state.focused
                      ? DelveColors.primaryHover
                      : DelveColors.primary),
            ),
          ),
        ),
      );
}

/// One undo SnackBar: the map it belongs to, and closing it safely.
///
/// A SnackBar queued behind one that is still hiding is not yet the
/// messenger's current one, and closing it then would hide the other, so
/// a close before it is visible waits until it is.
class _Shown {
  _Shown.of(DungeonSession session)
      : params = session.params,
        floors = session.dungeon.floors,
        step = session.historyStep,
        resetCount = session.resetCount,
        notes = session.notes,
        purposes = session.purposeOverrides;

  /// The map right after the work was cleared.
  final DungeonParams params;

  /// The floors then (compared by identity: any edit makes new ones).
  final List<DungeonLayout> floors;

  /// The session's history step then ([DungeonSession.historyStep]).
  final Object step;

  /// The session's [DungeonSession.resetCount] then.
  final int resetCount;

  /// The notes and purposes left then.
  final Map<int, String> notes;
  final Map<int, String> purposes;

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? controller;
  bool _visible = false;
  bool _closeWhenVisible = false;

  /// Whether [session] still shows the map Undo would take back, with
  /// nothing new on it yet: after a later edit Undo would pop that edit
  /// instead, and once the notes or purposes change Undo would hide the
  /// change in a redo step (and the phone has no Redo).
  bool matches(DungeonSession session) =>
      session.params == params &&
      identical(session.historyStep, step) &&
      identical(session.dungeon.floors, floors) &&
      session.resetCount == resetCount &&
      mapEquals(session.notes, notes) &&
      mapEquals(session.purposeOverrides, purposes);

  void becameVisible() {
    _visible = true;
    if (_closeWhenVisible) controller?.close();
  }

  void close() {
    if (_visible) {
      controller?.close();
    } else {
      _closeWhenVisible = true;
    }
  }
}

/// How far above the bottom of the window a floating SnackBar has to sit
/// to clear what is anchored there (the phone map's loot peek); written by
/// [ReserveSnackBarSpace], read by [UndoNotesSnackBar] when it shows.
class SnackBarClearance {
  /// Logical pixels above the bottom safe area; 0 when nothing is there.
  double bottom = 0;

  /// Which [ReserveSnackBarSpace] last wrote [bottom].
  Object? _owner;
}

/// Provides a [SnackBarClearance] to [ReserveSnackBarSpace] below.
class SnackBarClearanceScope extends InheritedWidget {
  /// Makes [clearance] available below.
  const SnackBarClearanceScope(
      {super.key, required this.clearance, required super.child});

  /// Where the clearance is kept.
  final SnackBarClearance clearance;

  /// The nearest clearance, or null (no undo SnackBar above).
  static SnackBarClearance? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<SnackBarClearanceScope>()
      ?.clearance;

  @override
  bool updateShouldNotify(SnackBarClearanceScope oldWidget) =>
      clearance != oldWidget.clearance;
}

/// Marks [child], anchored to the bottom of the window, as something a
/// floating SnackBar should clear: after each layout it writes the
/// distance from its top to the bottom safe area into the nearest
/// [SnackBarClearance] (and 0 when it goes away). Paints nothing and
/// does nothing without a [SnackBarClearanceScope] above.
class ReserveSnackBarSpace extends StatefulWidget {
  /// Reserves the space [child] takes at the bottom of the window.
  const ReserveSnackBarSpace({super.key, required this.child});

  /// The bottom-anchored content.
  final Widget child;

  @override
  State<ReserveSnackBarSpace> createState() => _ReserveSnackBarSpaceState();
}

class _ReserveSnackBarSpaceState extends State<ReserveSnackBarSpace> {
  SnackBarClearance? _clearance;

  void _measure(Duration _) {
    final clearance = _clearance;
    if (!mounted || clearance == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final media = MediaQuery.of(context);
    final top = box.localToGlobal(Offset.zero).dy;
    clearance
      ..bottom =
          math.max(0.0, media.size.height - media.viewPadding.bottom - top)
      .._owner = this;
  }

  @override
  void dispose() {
    final clearance = _clearance;
    if (clearance != null && clearance._owner == this) {
      clearance
        ..bottom = 0
        .._owner = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clearance = SnackBarClearanceScope.maybeOf(context);
    if (_clearance != null) {
      WidgetsBinding.instance.addPostFrameCallback(_measure);
    }
    return widget.child;
  }
}
