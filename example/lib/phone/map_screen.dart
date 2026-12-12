import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';
import 'loot_sheet.dart';
import 'more_menu.dart';
import 'room_sheet.dart';

/// The phone map screen (Phone-Map.dc.html), with the room sheet
/// (Phone-Room.dc.html), the loot sheet (Phone-Loot.dc.html) and the More
/// menu.
///
/// Portrait: a 60 px header (back, dungeon name and summary, Regenerate,
/// More actions), the DM view | Players row with the grid size, the square
/// map, a hint (or the crowded-grid warning), the tool dock and the loot
/// peek pinned to the bottom. Selecting a room slides the room sheet up
/// over the bottom of the screen; the map above it stays tappable.
///
/// Landscape (wider than tall): the map on the left and a side column
/// with the view row, hint, tool dock and loot peek card, or the selected
/// room's details instead of those.
///
/// System back closes the room sheet first, then pops the screen.
class PhoneMapScreen extends StatelessWidget {
  /// The screen; [onBack] returns to the New dungeon form ("Back to
  /// settings").
  const PhoneMapScreen({super.key, required this.onBack});

  /// Back to the New dungeon form.
  final VoidCallback onBack;

  /// Header height in Phone-Map.dc.html, plus its 1 px bottom border.
  static const double headerHeight = 61;

  /// Height of the view toggle row.
  static const double viewRowHeight = 52;

  /// Key of the map viewport (tests measure it).
  static const mapKey = ValueKey('phone-map');

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    return PopScope<Object?>(
      canPop: session.selectedRoom == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) session.selectRoom(null);
      },
      child: Scaffold(
        backgroundColor: DelveColors.background,
        // The room sheet rises with the keyboard itself; resizing the body
        // would shrink the map instead.
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          // The peek and sheets add the bottom inset themselves.
          bottom: false,
          child: Column(
            children: [
              _Header(session: session, onBack: onBack),
              Expanded(
                child: landscape
                    ? _LandscapeBody(session: session)
                    : _PortraitBody(session: session),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phone-Map.dc.html header: back, title column, Regenerate, More actions.
///
/// While a room is open it becomes the Phone-Room.dc.html header (lines
/// 20-26): the back button reads "Back to map" and closes the room, the
/// title is 18 px, and Regenerate and More are gone, so one tap cannot
/// wipe the notes being typed.
class _Header extends StatelessWidget {
  const _Header({required this.session, required this.onBack});

  final DungeonSession session;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final roomOpen = session.selectedRoom != null;
    return Container(
      height: PhoneMapScreen.headerHeight,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: DelveColors.hairline)),
      ),
      child: Row(
        children: [
          DelveIconButton(
            icon: const DelveIcon(DelveIcons.back),
            tooltip: roomOpen ? 'Back to map' : 'Back to settings',
            size: DelveIconButtonSize.phone,
            onPressed: roomOpen ? () => session.selectRoom(null) : onBack,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    d.name,
                    key: const ValueKey('phone-map-title'),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: roomOpen
                        ? DelveText.headerTitle()
                        : DelveText.headerTitleSmall(),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  d.summary,
                  key: const ValueKey('phone-map-summary'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style:
                      DelveText.mono(11.5, color: DelveColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (!roomOpen) ...[
            const SizedBox(width: 2),
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.dice),
              tooltip: 'Regenerate',
              brass: true,
              size: DelveIconButtonSize.phone,
              onPressed: session.generate,
            ),
            const SizedBox(width: 2),
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.more),
              tooltip: 'More actions',
              size: DelveIconButtonSize.phone,
              onPressed: () => showMoreMenu(context),
            ),
          ] else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// The 52 px row: DM view | Players, and "W × H · 5 ft".
class _ViewRow extends StatelessWidget {
  const _ViewRow({required this.session, this.padding = 16});

  final DungeonSession session;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final layout = session.dungeon.layout;
    return Container(
      height: PhoneMapScreen.viewRowHeight,
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: Row(
        children: [
          DelveSegmented<MapView>(
            segments: const [
              DelveSegment(MapView.dm, 'DM view'),
              DelveSegment(MapView.players, 'Players'),
            ],
            selected: session.view,
            onChanged: session.setView,
          ),
          const SizedBox(width: 10),
          // Phone-Room (lines 27-32) drops the grid label while a room is
          // open.
          if (session.selectedRoom == null)
            Expanded(
              child: Text(
                '${layout.width} × ${layout.height} · 5 ft',
                key: const ValueKey('phone-map-grid'),
                textAlign: TextAlign.end,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: DelveText.mono(12, color: DelveColors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// The square, pinch-zoomable map of side [side].
class _MapBox extends StatelessWidget {
  const _MapBox({required this.session, required this.side});

  final DungeonSession session;
  final double side;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final layout = d.layout;
    final n = math.max(layout.width, layout.height);
    final coords = session.phoneCoordinates;
    // With the A–Y / 1–25 gutter on, cells shrink so labels and rim fit.
    final cell = coords
        ? (side - DungeonMap.gutterLeft - 2 * DungeonMap.rimWidth) / n
        : side / n;
    final square = layout.width == layout.height;
    return PhoneMapViewport(
      key: PhoneMapScreen.mapKey,
      side: side,
      // The artboard's `box-shadow: 0 0 0 2px wall` rim, drawn outside the
      // box when the map fills it exactly.
      rimColor: !coords && square ? session.palette.wall : null,
      child: DungeonMap(
        // A new dungeon gets a fresh viewer (zoom back to 1x).
        key: ObjectKey(layout),
        layout: layout,
        cellSize: math.max(1.0, cell),
        palette: session.palette,
        view: session.view,
        selectedRoom: session.selectedRoom,
        loot: d.loot.items,
        showBossMarker: d.params.showsBossMarker,
        showCoordinates: coords,
        roomLabel: d.roomLabel,
        onRoomTap: (r) => session.selectRoom(r.number),
      ),
    );
  }
}

/// The hint under the map, or the crowded-grid warning.
class _Hint extends StatelessWidget {
  const _Hint({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) {
    final layout = session.dungeon.layout;
    if (layout.crowded) {
      final n = suggestedGridSize(layout.requestedRooms);
      return DangerCallout(
        key: const ValueKey('phone-map-crowded'),
        message: 'Only ${layout.placedRooms} of ${layout.requestedRooms} '
            'rooms fit. Try a $n×$n grid.',
      );
    }
    return const Text(
      'Tap a room to open it. Pinch to zoom.',
      key: ValueKey('phone-map-hint'),
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, color: DelveColors.muted),
    );
  }
}

Widget _tools(DungeonSession session) => ToolPalette(
      dock: true,
      selected: session.tool,
      onSelected: session.setTool,
    );

Widget _peek(BuildContext context, DungeonSession session) => LootPeek(
      key: const ValueKey('phone-loot-peek'),
      dungeon: session.dungeon,
      onOpen: () => showLootSheet(context),
    );

/// Portrait: Phone-Map.dc.html with the room sheet laid over the bottom.
class _PortraitBody extends StatelessWidget {
  const _PortraitBody({required this.session});

  final DungeonSession session;

  @override
  Widget build(BuildContext context) {
    final roomOpen = session.selectedRoom != null;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Column(
            children: [
              _ViewRow(session: session),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Laid out last: the map takes what the hint and tools
                      // leave, up to the width less its 20 px margins.
                      Flexible(
                        child: LayoutBuilder(builder: (context, c) {
                          final side = math
                              .min(c.maxWidth - 40, c.maxHeight - 4)
                              .floorToDouble();
                          if (side < 40) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: _MapBox(session: session, side: side),
                          );
                        }),
                      ),
                      // Hidden under the room sheet: keep screen readers
                      // out of what the sheet covers.
                      ExcludeSemantics(
                        excluding: roomOpen,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                          child: _Hint(session: session),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ExcludeSemantics(
                          excluding: roomOpen, child: _tools(session)),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              // Phone-Room shows no peek; keep its space so the map does
              // not jump when the sheet opens.
              Visibility(
                visible: !roomOpen,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: _peek(context, session),
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RoomSheet(maxHeight: box.maxHeight),
          ),
        ],
      ),
    );
  }
}

/// Landscape: the map on the left, a scrolling side column on the right.
class _LandscapeBody extends StatelessWidget {
  const _LandscapeBody({required this.session});

  final DungeonSession session;

  /// Narrowest the side column gets.
  static const double minColumn = 280;

  @override
  Widget build(BuildContext context) {
    final n = session.selectedRoom;
    final mq = MediaQuery.of(context);
    final bottom = math.max(mq.viewPadding.bottom, mq.viewInsets.bottom);
    return LayoutBuilder(builder: (context, box) {
      final side = math
          .max(
              0.0,
              math.min(box.maxHeight - 4 - 16,
                  box.maxWidth - 20 - 20 - minColumn - 16))
          .floorToDouble();
      final Widget column;
      if (n != null) {
        column = SingleChildScrollView(
          key: const ValueKey('phone-room-column'),
          padding: EdgeInsets.fromLTRB(0, 0, 0, 16 + bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: DelveColors.surface,
              borderRadius: BorderRadius.circular(DelveRadii.cardLarge),
              border: Border.all(color: DelveColors.outline),
            ),
            child: phoneRoomDetail(session, session.dungeon, n),
          ),
        );
      } else {
        column = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(0, 0, 0, 16 + bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Hint(session: session),
              const SizedBox(height: 16),
              Center(child: _tools(session)),
              const SizedBox(height: 16),
              // The peek as a card: all corners rounded, no inset padding.
              MediaQuery.removeViewPadding(
                context: context,
                removeBottom: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(DelveRadii.sheet),
                  child: _peek(context, session),
                ),
              ),
            ],
          ),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: side < 40
                ? const SizedBox.shrink()
                : _MapBox(session: session, side: side),
          ),
          Expanded(
            child: Column(
              children: [
                _ViewRow(session: session, padding: 0),
                Expanded(child: column),
              ],
            ),
          ),
          const SizedBox(width: 16),
        ],
      );
    });
  }
}
