import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';
import '../app/share_actions.dart' show floorHeading;
import 'editor_focus.dart';

/// The desktop editor's right panel (Main.dc.html lines 169-243, the
/// `<aside aria-label="Loot and rooms">`; Main-Floors.dc.html,
/// Main-Draw.dc.html and Main-Edit-Details.dc.html): a Loot | Rooms · N
/// toggle over the loot panel or the Rooms tab.
///
/// The Rooms tab shows the selection's card (a room with its "Edit room"
/// section, or a door, trap or stairs), or an empty card with "Add room";
/// then "All rooms" with "Renumber rooms", grouped by floor when there are
/// several.
///
/// Padding 16 18 22, gap 14 (line 169). The panel's #131924 fill and left
/// border belong to the editor layout around it. Reads everything from the
/// [DungeonScope] session.
///
/// With a bounded height the panel scrolls itself; with an unbounded one
/// (inside a scroll view) it is as tall as its content.
class Inspector extends StatelessWidget {
  /// Creates the panel; it reads the session from [DungeonScope].
  const Inspector({super.key});

  /// Key of the Loot | Rooms toggle.
  static const tabsKey = ValueKey('inspector-tabs');

  /// Key of the panel's own scroll view (bounded heights only).
  static const scrollKey = ValueKey('inspector-scroll');

  /// Key of the room card's "Edit room" section.
  static const editSectionKey = ValueKey('room-edit-section');

  /// Key of the door, trap or stairs card.
  static const selectionCardKey = ValueKey('selection-card');

  /// Key of the "Add room" button.
  static const addRoomKey = ValueKey('add-room');

  /// Key of the "Renumber rooms" button.
  static const renumberKey = ValueKey('renumber-rooms');

  /// Key of the "Delete room" button.
  static const deleteRoomKey = ValueKey('delete-room');

  /// The empty card's title, when nothing is selected (Main-Draw.dc.html).
  static const noSelection = 'Select a room on the map';

  /// The note beside "Delete room" (Main-Floors.dc.html).
  static const lootNote = 'Adding or deleting a room re-rolls where loot sits.';

  /// Why "Add room" did nothing.
  static const noSpaceRefusal = 'No free spot for a 3 × 3 room on this floor';

  /// Room kinds in the edit card's order (Main-Floors.dc.html).
  static const kindOrder = [
    RoomKind.entrance,
    RoomKind.combat,
    RoomKind.elite,
    RoomKind.trap,
    RoomKind.puzzle,
    RoomKind.treasure,
    RoomKind.empty,
    RoomKind.landing,
    RoomKind.descent,
    RoomKind.end,
  ];

  /// Adds a 3 × 3 room at the first free spot on the floor on screen
  /// ([firstFreeRect]), or says why not. Returns whether it was added.
  static bool addRoom(BuildContext context, DungeonSession session) {
    final layout = session.dungeon.floors[session.floorIndex];
    final rect = firstFreeRect(layout, 3, 3);
    if (rect == null) {
      showEditRefusal(context, noSpaceRefusal);
      return false;
    }
    return runEdit(context, session, AddRoom(rect));
  }

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final d = session.dungeon;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Lines 170-173: flex-1 34 px segments on a #0F141D track.
          DelveSegmented<InspectorTab>(
            key: tabsKey,
            expand: true,
            height: 34,
            trackColor: DelveColors.surfaceSunken,
            segments: [
              const DelveSegment(InspectorTab.loot, 'Loot'),
              DelveSegment(InspectorTab.rooms, 'Rooms · ${d.totalRooms}',
                  semanticLabel: 'Rooms, ${d.totalRooms}'),
            ],
            selected: session.inspectorTab,
            onChanged: session.setInspectorTab,
          ),
          const SizedBox(height: 14),
          if (session.inspectorTab == InspectorTab.loot)
            // Lines 174-221.
            LootPanel(
              dungeon: d,
              rules: session.rules,
              onReroll: session.rerollLoot,
              dense: true,
              showFloors: true,
            )
          else
            _RoomsTab(session: session),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: 'Loot and rooms',
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.hasBoundedHeight
            ? SingleChildScrollView(key: scrollKey, child: content)
            : content,
      ),
    );
  }
}

/// The Rooms tab (Main.dc.html lines 222-243, Main-Floors.dc.html): the
/// selection's card, then "All rooms" and a row per room, grouped by floor
/// when there are several; 14 between the blocks and 6 between rows.
class _RoomsTab extends StatelessWidget {
  const _RoomsTab({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final n = session.selectedRoom;
    final found = n == null ? null : d.roomByNumber(n);
    final selection = session.selection;
    final many = d.floors.length > 1;
    final dm = session.view == MapView.dm;

    Widget? card;
    if (selection is OpeningSelection ||
        selection is TrapSelection ||
        selection is StairsSelection) {
      card = _SelectionCard(session: session, selection: selection!);
    } else if (found != null) {
      final room = found.room;
      card = RoomDetail(
        key: ValueKey('room-detail-${room.number}'),
        dungeon: d,
        room: room,
        view: session.view,
        purpose: session.purposeOverrides[room.number],
        // The desktop card has no purpose chips.
        onPurposeChanged: null,
        notes: session.notes[room.number] ?? '',
        onNotesChanged: (t) => session.setNote(room.number, t),
        onClose: () {
          session.selectRoom(null);
          EditorFocus.focusCardSoon(context);
        },
        dense: true,
        floorNumber: many ? found.floor + 1 : null,
        onDoorTap: dm
            ? (o) {
                session.select(OpeningSelection(
                    found.floor, GridEdge(o.x, o.y, o.vertical)));
                // The door card replaces this one: go to its type chips.
                EditorFocus.focusCardSoon(context);
              }
            : null,
        editSection: dm
            ? _RoomEditSection(session: session, room: room, floor: found.floor)
            : null,
      );
    }
    // The empty card shares the node, so focus has somewhere to go when a
    // card button clears the selection ([EditorFocus.focusCardSoon]).
    Widget shown = card ?? _EmptyCard(session: session);
    final node = EditorFocus.maybeOf(context)?.cardNode;
    if (node != null) {
      shown = Focus(focusNode: node, includeSemantics: false, child: shown);
    }

    final groups = <Widget>[];
    for (var f = 0; f < d.floors.length; f++) {
      final rooms = d.floors[f].roomsByNumber;
      final rows = [
        for (var i = 0; i < rooms.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          RoomRow(
            key: ValueKey('room-row-${rooms[i].number}'),
            dungeon: d,
            room: rooms[i],
            selected: rooms[i].number == n,
            purpose: session.purposeOverrides[rooms[i].number],
            onTap: () => session.selectRoom(rooms[i].number),
          ),
        ],
      ];
      if (!many) {
        groups.addAll(rows);
        continue;
      }
      final title = floorHeading(d.floors[f], f);
      if (f > 0) groups.add(const SizedBox(height: 14));
      groups.add(_FloorHeading(
          title: title, current: f == session.floorIndex, floor: f));
      if (rows.isNotEmpty) groups.add(const SizedBox(height: 8));
      groups.addAll(rows);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        shown,
        const SizedBox(height: 14),
        // Main-Floors.dc.html: "All rooms", Renumber rooms, Add room. The
        // buttons drop under the heading when large text needs the room.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 6,
          children: [
            Semantics(
              header: true,
              child: Text('All rooms',
                  style: Theme.of(context).textTheme.labelMedium),
            ),
            // Map edits, so DM view only (as the edit card).
            if (dm)
              Wrap(
                spacing: 4,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _BrassTextButton(
                    key: Inspector.renumberKey,
                    label: 'Renumber rooms',
                    onPressed: d.totalRooms == 0
                        ? null
                        : () => runEdit(context, session, const Renumber()),
                  ),
                  if (card != null) ...[
                    const SizedBox(width: 4),
                    _AddRoomButton(session: session, compact: true),
                  ],
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        ...groups,
      ],
    );
  }
}

/// "Floor 2 · rooms 9–16" over its rows (Main-Floors.dc.html): an 11 px
/// overline with a brass "On the map" tag on the floor showing and a
/// hairline to the end.
class _FloorHeading extends StatelessWidget {
  const _FloorHeading(
      {required this.title, required this.current, required this.floor});

  final String title;
  final bool current;
  final int floor;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        label: current ? '$title, on the map' : title,
        excludeSemantics: true,
        child: Row(
          children: [
            Text(title.toUpperCase(), style: DelveText.overline()),
            if (current) ...[
              const SizedBox(width: 8),
              const Text('On the map',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: DelveColors.primary)),
            ],
            const SizedBox(width: 8),
            const Expanded(
                child: SizedBox(
                    height: 1, child: ColoredBox(color: DelveColors.outline))),
          ],
        ),
      );
}

/// The card when nothing is selected (Main-Draw.dc.html): a dashed tile,
/// "Select a room on the map", a line on what the card is for, and "Add
/// room" with its note.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(DelveRadii.card),
          border: Border.all(color: DelveColors.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: DelveColors.emptyTileBorder),
                  ),
                  child: const Center(
                    child: DelveIcon(DelveIcons.select,
                        size: 16, color: DelveColors.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: const Text(
                      Inspector.noSelection,
                      key: ValueKey('no-room-selected'),
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Or pick one from the list below to edit its kind, size and '
              'notes.',
              style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: DelveColors.onSurfaceVariant),
            ),
            if (session.view == MapView.dm) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _AddRoomButton(session: session),
                  const ExcludeSemantics(
                    child: Text('A 3 × 3 room in the first free spot',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: DelveColors.muted)),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
}

/// "Add room": the kit's raised button in the empty card; with [compact]
/// the "All rooms" row's small one (Main-Floors.dc.html: 30 tall, padding
/// 0 10, r8, #2E3950 border on #1B2332, a 14 px plus, 12.5/600).
class _AddRoomButton extends StatelessWidget {
  const _AddRoomButton({required this.session, this.compact = false});

  final DungeonSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    void add() {
      // From the empty card, the new room's card takes its place.
      if (Inspector.addRoom(context, session) && !compact) {
        EditorFocus.focusCardSoon(context, within: Inspector.editSectionKey);
      }
    }

    if (!compact) {
      return DelveRaisedButton(
        key: Inspector.addRoomKey,
        label: 'Add room',
        icon: const DelveIcon(DelveIcons.plus),
        onPressed: add,
      );
    }
    return DelveTapTarget(
      key: Inspector.addRoomKey,
      onTap: add,
      semanticLabel: 'Add room',
      focusRadius: DelveRadii.small,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: DelveColors.controlRaised,
          borderRadius: BorderRadius.circular(DelveRadii.small),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DelveIcon(DelveIcons.plus, size: 14, color: DelveColors.onSurface),
            SizedBox(width: 6),
            Text('Add room',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: DelveColors.onSurface)),
          ],
        ),
      ),
    );
  }
}

/// The room card's "Edit room" section (Main-Floors.dc.html): kind pills
/// (the kinds this floor allows, [kindRefusal]), Width / Height and
/// Column / Row steppers, "Delete room" and its note. Shown in the DM view.
class _RoomEditSection extends StatelessWidget {
  const _RoomEditSection(
      {required this.session, required this.room, required this.floor});

  final DungeonSession session;
  final Room room;
  final int floor;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final layout = d.floors[floor];
    final count = d.floors.length;
    final n = room.number;

    void edit(EditOp op) => runRoomEdit(context, session, n, op);

    VoidCallback? resize(int dw, int dh) {
      final r = GridRect(room.x, room.y, room.width + dw, room.height + dh);
      if (r.width < minRoomSide || r.height < minRoomSide) return null;
      if (roomRectRefusal(layout, r, ignoreNumber: n) != null) return null;
      return () => edit(ResizeRoom(n, r));
    }

    VoidCallback? move(int dx, int dy) {
      final r = GridRect(room.x + dx, room.y + dy, room.width, room.height);
      if (roomRectRefusal(layout, r, ignoreNumber: n, checkSize: false) !=
          null) {
        return null;
      }
      return () => edit(MoveRoom(n, dx, dy));
    }

    final kinds = [
      for (final k in Inspector.kindOrder)
        if (kindRefusal(k, floor, count) == null || k == room.kind) k,
    ];

    return Container(
      key: Inspector.editSectionKey,
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: DelveColors.outline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text('EDIT ROOM', style: DelveText.overline()),
          ),
          const SizedBox(height: 10),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Kind',
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in kinds)
                  DelvePill(
                    key: ValueKey('kind-${k.name}'),
                    label: k.label,
                    selected: k == room.kind,
                    height: 28,
                    fontSize: 12,
                    horizontalPadding: 10,
                    // The session drops the purpose override in the same
                    // undo step ([DungeonSession.edit]). The current kind
                    // keeps a callback so it is drawn enabled.
                    onTap: () {
                      if (k != room.kind) edit(SetRoomKind(n, k));
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DelveCompactStepper(
                  key: const ValueKey('room-width'),
                  label: 'Width (squares)',
                  semanticLabel: 'Room width (squares)',
                  valueText: '${room.width}',
                  increasedValue: '${room.width + 1}',
                  decreasedValue: '${room.width - 1}',
                  decrementLabel: 'Narrower',
                  incrementLabel: 'Wider',
                  onDecrement: resize(-1, 0),
                  onIncrement: resize(1, 0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DelveCompactStepper(
                  key: const ValueKey('room-height'),
                  label: 'Height (squares)',
                  semanticLabel: 'Room height (squares)',
                  valueText: '${room.height}',
                  increasedValue: '${room.height + 1}',
                  decreasedValue: '${room.height - 1}',
                  decrementLabel: 'Shorter',
                  incrementLabel: 'Taller',
                  onDecrement: resize(0, -1),
                  onIncrement: resize(0, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DelveCompactStepper(
                  key: const ValueKey('room-column'),
                  label: 'Column',
                  valueText: columnLabel(room.x),
                  increasedValue: columnLabel(room.x + 1),
                  decreasedValue: room.x > 0 ? columnLabel(room.x - 1) : null,
                  decrementLabel: 'Move left',
                  incrementLabel: 'Move right',
                  decrementIcon: DelveIcons.chevronLeft,
                  incrementIcon: DelveIcons.chevronRight,
                  onDecrement: move(-1, 0),
                  onIncrement: move(1, 0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DelveCompactStepper(
                  key: const ValueKey('room-row'),
                  label: 'Row',
                  valueText: '${room.y + 1}',
                  increasedValue: '${room.y + 2}',
                  decreasedValue: '${room.y}',
                  decrementLabel: 'Move up',
                  incrementLabel: 'Move down',
                  decrementIcon: DelveIcons.chevronUp,
                  incrementIcon: DelveIcons.chevronDown,
                  onDecrement: move(0, -1),
                  onIncrement: move(0, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _RedButton(
                key: Inspector.deleteRoomKey,
                label: 'Delete room',
                compact: true,
                onPressed: () {
                  if (runRoomEdit(context, session, n, DeleteRoom(n))) {
                    EditorFocus.focusCardSoon(context);
                  }
                },
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(Inspector.lootNote,
                    style: TextStyle(
                        fontSize: 12, height: 1.35, color: DelveColors.muted)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The card of a selected door, trap or stairs (Main-Edit-Details.dc.html):
/// a brass tile with the tool's icon, a title and a mono line, then the
/// door's type chips, "Go to floor N" for stairs, and a red Remove button.
/// Edits apply to the selection's own floor. No close button, as on the
/// artboard: Escape or a click on the empty map clears the selection.
class _SelectionCard extends StatelessWidget {
  const _SelectionCard({required this.session, required this.selection});

  final DungeonSession session;
  final MapSelection selection;

  static String _cell(GridPoint p) => '${columnLabel(p.x)} ${p.y + 1}';
  static String _cellTight(GridPoint p) => '${columnLabel(p.x)}${p.y + 1}';

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final count = d.floors.length;
    void edit(int floor, EditOp op) {
      session.setFloor(floor);
      runEdit(context, session, op);
    }

    // Remove takes the card (and the focused button) away.
    void remove(int floor, EditOp op) {
      session.setFloor(floor);
      if (runEdit(context, session, op)) EditorFocus.focusCardSoon(context);
    }

    late final DelveIcons icon;
    late final String title;
    late final String line;
    late final String label;
    final body = <Widget>[];
    switch (selection) {
      case OpeningSelection(:final floor, :final edge):
        final layout = d.floors[floor];
        final opening = layout.openings[edge.key];
        final type = opening?.type ?? DoorType.door;
        final room = layout.roomAt(edge.after.x, edge.after.y) ??
            layout.roomAt(edge.before.x, edge.before.y);
        icon = DelveIcons.placeDoor;
        label = 'Selected door';
        title = room == null || opening == null
            ? 'Door'
            : 'Door · room ${room.number}, ${opening.sideOf(room).label} wall';
        line = 'Between ${_cell(edge.before)} and ${_cell(edge.after)}';
        body.add(Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Door type',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const ExcludeSemantics(
                child: Text('Type',
                    style: TextStyle(fontSize: 12, color: DelveColors.muted)),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final t in DoorType.values) ...[
                    if (t != DoorType.values.first) const SizedBox(width: 6),
                    Expanded(
                      child: DelvePill(
                        key: ValueKey('door-type-${t.name}'),
                        label: DoorChip.typeLabel(t),
                        selected: t == type,
                        horizontalPadding: 0,
                        // The current type keeps a callback so it is drawn
                        // (and read) as an enabled, pressed choice.
                        onTap: () {
                          if (t != type) edit(floor, SetOpening(edge, t));
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              const Text('Click a door again to cycle its type',
                  style: TextStyle(
                      fontSize: 12, height: 1.4, color: DelveColors.muted)),
            ],
          ),
        ));
        body.add(_RedButton(
          key: const ValueKey('remove-door'),
          label: 'Remove door',
          onPressed: () => remove(floor, SetOpening(edge, null)),
        ));
      case TrapSelection(:final floor, :final cell):
        final room = d.floors[floor].roomAt(cell.x, cell.y);
        icon = DelveIcons.placeTrap;
        label = 'Selected trap';
        title = 'Trap at ${_cellTight(cell)} · '
            '${room == null ? 'corridor' : 'room ${room.number}'}';
        line = 'DM view only';
        body.add(_RedButton(
          key: const ValueKey('remove-trap'),
          label: 'Remove trap',
          onPressed: () => remove(floor, ToggleTrap(cell)),
        ));
      case StairsSelection(:final floor, :final dir):
        final layout = d.floors[floor];
        final down = dir == StairsDirection.down;
        final cell = down ? layout.stairsDown : layout.stairs;
        final room = cell == null ? null : layout.roomAt(cell.x, cell.y);
        final inRoom = room == null ? '' : 'room ${room.number} ';
        icon = DelveIcons.placeStairs;
        label = 'Selected stairs';
        if (down) {
          title = 'Stairs down · $inRoom→ floor ${floor + 2}';
        } else if (floor == 0) {
          title = 'Stairs in${room == null ? '' : ' · room ${room.number}'}';
        } else {
          title = 'Stairs up · from floor $floor';
        }
        final below = down && floor + 1 < count ? d.floors[floor + 1] : null;
        line = [
          if (cell != null) _cell(cell),
          if (below != null && cell != null && below.stairs == cell)
            'lines up with floor ${floor + 2}',
        ].join(' · ');
        final target = down ? floor + 1 : floor - 1;
        if ((down || floor > 0) && target >= 0 && target < count) {
          body.add(DelveRaisedButton(
            key: const ValueKey('stairs-go-to-floor'),
            label: 'Go to floor ${target + 1}',
            onPressed: () => session.setFloor(target),
          ));
        }
        body.add(_RedButton(
          key: const ValueKey('remove-stairs'),
          label: 'Remove stairs',
          onPressed: () => remove(floor, RemoveStairs(dir)),
        ));
      case RoomSelection():
        return const SizedBox.shrink();
    }

    return Semantics(
      key: Inspector.selectionCardKey,
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DelveColors.surfaceContainer,
          borderRadius: BorderRadius.circular(DelveRadii.card),
          border: Border.all(color: DelveColors.primaryBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: DelveColors.primary,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Center(
                    child:
                        DelveIcon(icon, size: 18, color: DelveColors.onPrimary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(title,
                            style: const TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w600)),
                      ),
                      if (line.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(line,
                            style:
                                DelveText.mono(12, color: DelveColors.muted)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            for (final w in body) ...[const SizedBox(height: 12), w],
          ],
        ),
      ),
    );
  }
}

/// A red outlined button with a bin (Main-Floors.dc.html "Delete room":
/// 32 px, padding 0 11, r8; Main-Edit-Details.dc.html "Remove door": full
/// width, 36 px, r10), danger text 12.5–13/600 on a danger 45 % border.
class _RedButton extends StatelessWidget {
  const _RedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final r = compact ? DelveRadii.small : DelveRadii.control;
    return DelveTapTarget(
      onTap: onPressed,
      focusRadius: r,
      builder: (context, state) => Container(
        constraints: BoxConstraints(minHeight: compact ? 32 : 36),
        padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          border: Border.all(
              color: compact
                  ? DelveColors.danger.withValues(alpha: 0.45)
                  : DelveColors.outlineStrong),
        ),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const DelveIcon(DelveIcons.trash,
                size: 15, color: DelveColors.danger),
            SizedBox(width: compact ? 6 : 8),
            Flexible(
              child: Text(label,
                  style: TextStyle(
                      fontSize: compact ? 12.5 : 13,
                      fontWeight: FontWeight.w600,
                      color: DelveColors.danger)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A brass text button ("Renumber rooms", Main-Floors.dc.html): 30 tall,
/// padding 0 6, r8, brass 12.5/600; disabled at opacity .45.
class _BrassTextButton extends StatelessWidget {
  const _BrassTextButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onPressed != null,
        child: DelveTapTarget(
          onTap: onPressed,
          focusRadius: DelveRadii.small,
          builder: (context, state) => Container(
            constraints: const BoxConstraints(minHeight: 30),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            // Centred without taking the row's whole width.
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: DelveColors.primary)),
            ),
          ),
        ),
      );
}
