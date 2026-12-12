import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// The desktop editor's right panel (Main.dc.html lines 169-243, the
/// `<aside aria-label="Loot and rooms">`): a Loot | Rooms · N toggle over
/// the loot panel or the selected-room card and the room list.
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

  /// Shown above the room list when no room is selected (the artboard
  /// always has one selected; this is the empty state).
  static const noSelection = 'Select a room on the map';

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
              DelveSegment(
                  InspectorTab.rooms, 'Rooms · ${d.layout.placedRooms}',
                  semanticLabel: 'Rooms, ${d.layout.placedRooms}'),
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

/// The Rooms tab (Main.dc.html lines 222-243): the selected-room card,
/// then a row per room, gap 12 between them and 6 between rows.
class _RoomsTab extends StatelessWidget {
  const _RoomsTab({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final layout = d.layout;
    final n = session.selectedRoom;
    final selected = n == null ? null : layout.roomByNumberOrNull(n);
    final rooms = [...layout.rooms]
      ..sort((a, b) => a.number.compareTo(b.number));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (selected != null)
          // Lines 224-231: r14 #182030 card, brass 40 % border, padding 14.
          RoomDetail(
            key: ValueKey('room-detail-${selected.number}'),
            dungeon: d,
            room: selected,
            view: session.view,
            purpose: session.purposeOverrides[selected.number],
            // The desktop card has no purpose chips.
            onPurposeChanged: null,
            notes: session.notes[selected.number] ?? '',
            onNotesChanged: (t) => session.setNote(selected.number, t),
            onClose: () => session.selectRoom(null),
            dense: true,
          )
        else
          const Text(
            Inspector.noSelection,
            key: ValueKey('no-room-selected'),
            style: TextStyle(fontSize: 13, color: DelveColors.muted),
          ),
        const SizedBox(height: 12),
        // Lines 233-241: the room list; picking a row keeps this tab.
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
      ],
    );
  }
}
