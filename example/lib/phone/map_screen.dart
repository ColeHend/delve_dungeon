import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/edit_details.dart';
import '../app/session.dart';
import '../app/undo_snack_bar.dart';
import '../desktop/editor_focus.dart';
import 'floor_sheet.dart';
import 'loot_sheet.dart';
import 'more_menu.dart';
import 'room_sheet.dart';
import 'selection_bar.dart';

/// The phone map screen (Phone-Map.dc.html), with the room sheet
/// (Phone-Room.dc.html), the loot sheet (Phone-Loot.dc.html) and the More
/// menu; with floors, editing and selections from Phone-Map-Floors,
/// Phone-Edit, Phone-Edit-Landscape and Phone-Selection.dc.html.
///
/// Portrait: a 60 px header (back, the dungeon's name and summary,
/// Regenerate, More actions), the DM view | Players row with the grid size
/// (or, with several floors, the "Floor 2 of 3" chip that opens the Floors
/// sheet), the square map, a hint (or the crowded-grid warning), the tool
/// dock and the loot peek pinned to the bottom (an undo SnackBar floats
/// above it, [ReserveSnackBarSpace]). The name is
/// [DungeonSession.displayName]: a saved entry's title, else the generated
/// name. Selecting a room slides the room sheet up over the bottom of the
/// screen; the map above it stays tappable. Selecting a door, trap or
/// stairs shows the compact selection bar above the loot peek (over the
/// peek when there is no room between the dock and the peek).
///
/// With a drawing tool the hint becomes the edit bar: the tool's hint (or
/// Place stairs' Up | Down choice), Undo, Redo and Done. The map keeps its
/// size: it is sized for the taller of the hint and the edit bar, so
/// picking a tool never moves it or switches to the scrolling layout.
///
/// The map is a [DungeonMapEditor] in touch mode inside a
/// [PhoneMapViewport]; the screen owns their [TransformationController].
/// With Select one finger pans the zoomed map and two pinch; with a
/// drawing tool one finger draws and two pan and zoom. The zoom goes back
/// to 1x on a new map ([DungeonSession.newMapCount]) and on a floor
/// switch, never on an edit.
///
/// Landscape (wider than tall): the map on the left and a side column
/// with the view row, hint or edit bar, tool dock (two rows when the
/// column is narrower than the dock) and loot peek card or selection bar,
/// or the selected room's details instead of those.
///
/// System back clears a selection first (closing the room sheet or the
/// selection bar), then goes back to the Select tool, then pops the
/// screen.
class PhoneMapScreen extends StatefulWidget {
  /// The screen; [onBack] returns to the New dungeon form ("Back to
  /// settings"). [onAllDungeons], when given, adds the More menu's "All
  /// dungeons" row (Phone-Ways-Back.dc.html), which leaves the landing's
  /// dungeon route.
  const PhoneMapScreen({super.key, required this.onBack, this.onAllDungeons});

  /// Back to the New dungeon form.
  final VoidCallback onBack;

  /// Back to the landing screen's list, or null for no such row.
  final VoidCallback? onAllDungeons;

  /// Header height in Phone-Map.dc.html, plus its 1 px bottom border. A
  /// minimum: a long dungeon name or a large text size wraps the title and
  /// grows the header.
  static const double headerHeight = 61;

  /// Height of the view toggle row.
  static const double viewRowHeight = 52;

  /// Key of the map viewport (tests measure it).
  static const mapKey = ValueKey('phone-map');

  /// Key of the [DungeonMapEditor] in the viewport.
  static const editorKey = ValueKey('phone-map-editor');

  /// Key of the [DungeonMap] the editor draws.
  static const dungeonMapKey = ValueKey('phone-dungeon-map');

  /// Key of the scrolling layout used when the map would get too small.
  static const scrollKey = ValueKey('phone-map-scroll');

  /// Key of the "Floor 2 of 3" chip.
  static const floorChipKey = ValueKey('phone-floor-chip');

  /// Key of the edit bar.
  static const editBarKey = ValueKey('phone-edit-bar');

  /// Key of the Place stairs Up | Down choice in the edit bar.
  static const stairsDirectionKey = ValueKey('phone-stairs-direction');

  /// Key of the edit bar's Done button.
  static const doneKey = ValueKey('phone-edit-done');

  /// The hint under the map with Select.
  static const selectHint = 'Tap a room to open it. Pinch to zoom.';

  /// The hint under a map of several floors (Phone-Map-Floors.dc.html).
  static const floorsHint =
      'Tap a room to open it. Tap the stairs to change floor.';

  /// The edit bar's sentence for a drawing [tool] (Phone-Edit.dc.html).
  /// With [zoomFirst] (the small map of the scrolling layout) it suggests
  /// zooming in before drawing.
  static String toolHint(DelveTool tool, {bool zoomFirst = false}) {
    if (zoomFirst) {
      final action = switch (tool) {
        DelveTool.select => 'tap a room to open it',
        DelveTool.drawRoom => 'drag to draw a room',
        DelveTool.drawCorridor => 'drag to draw a corridor',
        DelveTool.placeDoor => 'tap a wall to add a door',
        DelveTool.placeTrap => 'tap a square to add or remove a trap',
        DelveTool.placeStairs => 'tap a floor square to place stairs',
        DelveTool.erase => 'tap what you want to remove',
      };
      return 'Pinch to zoom in first, then $action';
    }
    return switch (tool) {
      DelveTool.select => selectHint,
      DelveTool.drawRoom => 'Drag to draw a room · two fingers to pan',
      DelveTool.drawCorridor => 'Drag to draw a corridor · two fingers to pan',
      DelveTool.placeDoor =>
        'Tap a wall to add a door; tap it again to change it',
      DelveTool.placeTrap => 'Tap a square to add or remove a trap',
      DelveTool.placeStairs => 'Tap a floor square to place stairs',
      DelveTool.erase => 'Tap to remove what is there · drag to erase corridor',
    };
  }

  @override
  State<PhoneMapScreen> createState() => _PhoneMapScreenState();
}

/// What the screen's parts share: the session, the viewer, the focus
/// nodes and the Place stairs choice.
class _Ctx {
  const _Ctx({
    required this.session,
    required this.viewer,
    required this.mapNode,
    required this.dockNode,
    required this.floorIndex,
    required this.stairs,
    required this.onStairs,
    required this.onSide,
  });

  final DungeonSession session;
  final TransformationController viewer;
  final FocusNode mapNode;
  final FocusNode dockNode;
  final int floorIndex;
  final StairsDirection stairs;
  final ValueChanged<StairsDirection> onStairs;
  final ValueChanged<double> onSide;

  bool get editing => session.tool != DelveTool.select;
}

class _PhoneMapScreenState extends State<PhoneMapScreen> {
  final _viewer = TransformationController();
  final _mapNode = FocusNode(debugLabel: 'Phone map', skipTraversal: true);
  final _barNode =
      FocusNode(debugLabel: 'Phone selection bar', skipTraversal: true);
  final _dockNode =
      FocusNode(debugLabel: 'Phone tool dock', skipTraversal: true);
  DungeonSession? _session;
  int _newMaps = 0;
  int _floor = 0;

  // The Up | Down pick for Place stairs: the user's, or the default for
  // the floor when the tool was picked. Reset when the tool or the floor
  // changes.
  StairsDirection? _stairsChoice;
  DelveTool? _lastTool;
  int? _lastFloor;

  // The map's side at the last build, and the side the viewer's matrix
  // was made for when it changed (rotation, the scrolling layout).
  double? _side;
  double? _matrixSide;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = DungeonScope.read(context);
    if (!identical(s, _session)) {
      _session?.removeListener(_onSession);
      _session = s..addListener(_onSession);
      _newMaps = s.newMapCount;
      _floor = s.floorIndex;
    }
  }

  // A new map or another floor shows at 1x; an edit keeps the zoom.
  void _onSession() {
    final s = _session!;
    if (s.newMapCount == _newMaps && s.floorIndex == _floor) return;
    _newMaps = s.newMapCount;
    _floor = s.floorIndex;
    _viewer.value = Matrix4.identity();
  }

  // The viewer's translation is in pixels: when the map's side changes
  // (rotation, or a text size that switches to the scrolling layout) the
  // zoomed view is scaled to the new side, so it shows the same part of
  // the map and never points past its edge. Done after the frame, as the
  // viewer is listening to the controller.
  void _onSide(double side) {
    final old = _side;
    _side = side;
    if (old == null || old == side) return;
    if (_matrixSide != null) return;
    _matrixSide = old;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final from = _matrixSide;
      _matrixSide = null;
      final to = _side;
      if (!mounted || from == null || to == null || from == to) return;
      final m = _viewer.value;
      if (m.isIdentity()) return;
      final scale = m.getMaxScaleOnAxis();
      final t = m.getTranslation();
      final most = (scale - 1) * to;
      double fit(double v) => (v * to / from).clamp(-most, 0.0);
      _viewer.value = Matrix4.identity()
        ..translateByDouble(fit(t.x), fit(t.y), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    });
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    _viewer.dispose();
    _mapNode.dispose();
    _barNode.dispose();
    _dockNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final d = session.dungeon;
    final floorIndex = session.floorIndex.clamp(0, d.floors.length - 1);
    if (session.tool != _lastTool || floorIndex != _lastFloor) {
      // The default is fixed when Place stairs is picked (or the floor
      // changes), so placing stairs down does not flip the next tap to up.
      _stairsChoice = session.tool == DelveTool.placeStairs
          ? defaultStairsDirection(d, floorIndex)
          : null;
      _lastTool = session.tool;
      _lastFloor = floorIndex;
    }
    final ctx = _Ctx(
      session: session,
      viewer: _viewer,
      mapNode: _mapNode,
      dockNode: _dockNode,
      floorIndex: floorIndex,
      stairs: _stairsChoice ?? defaultStairsDirection(d, floorIndex),
      onStairs: (s) => setState(() => _stairsChoice = s),
      onSide: _onSide,
    );
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    return PopScope<Object?>(
      canPop: session.selection == null && session.tool == DelveTool.select,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (session.selection != null) {
          session.select(null);
        } else if (session.tool != DelveTool.select) {
          session.setTool(DelveTool.select);
        }
      },
      child: EditorFocus(
        mapNode: _mapNode,
        cardNode: _barNode,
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
                _Header(
                    session: session,
                    onBack: widget.onBack,
                    onAllDungeons: widget.onAllDungeons),
                Expanded(
                  child: landscape
                      ? _LandscapeBody(ctx: ctx, barNode: _barNode)
                      : _PortraitBody(ctx: ctx, barNode: _barNode),
                ),
              ],
            ),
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
  const _Header(
      {required this.session, required this.onBack, this.onAllDungeons});

  final DungeonSession session;
  final VoidCallback onBack;
  final VoidCallback? onAllDungeons;

  @override
  Widget build(BuildContext context) {
    final d = session.dungeon;
    final roomOpen = session.selectedRoom != null;
    return Container(
      constraints: const BoxConstraints(minHeight: PhoneMapScreen.headerHeight),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
                // Live: Regenerate replaces the name, and the new one is
                // read out while focus stays on the button.
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    session.displayName,
                    key: const ValueKey('phone-map-title'),
                    maxLines: 2,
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
                  maxLines: 2,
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
              onPressed: () =>
                  showMoreMenu(context, onAllDungeons: onAllDungeons),
            ),
          ] else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// The 52 px row: DM view | Players, and "W × H · 5 ft" or, with several
/// floors, the floor chip (Phone-Map-Floors.dc.html).
class _ViewRow extends StatelessWidget {
  const _ViewRow({required this.ctx, this.padding = 16});

  final _Ctx ctx;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final session = ctx.session;
    final d = session.dungeon;
    final layout = d.floors[ctx.floorIndex];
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
          // Phone-Room (lines 27-32) drops the grid label (and the floor
          // chip) while a room is open.
          if (session.selectedRoom == null)
            Expanded(
              child: d.floors.length > 1
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: _FloorChip(
                          floor: ctx.floorIndex, count: d.floors.length),
                    )
                  // It also gives way when it does not fit beside the
                  // toggle (large text on a narrow phone) rather than
                  // showing "25 × 2…".
                  : LayoutBuilder(builder: (context, box) {
                      final label = '${layout.width} × ${layout.height} · 5 ft';
                      final style =
                          DelveText.mono(12, color: DelveColors.muted);
                      final painter = TextPainter(
                        text: TextSpan(text: label, style: style),
                        textDirection: TextDirection.ltr,
                        textScaler: MediaQuery.textScalerOf(context),
                        maxLines: 1,
                      )..layout();
                      final fits = painter.width <= box.maxWidth;
                      painter.dispose();
                      if (!fits) return const SizedBox.shrink();
                      return Text(
                        label,
                        key: const ValueKey('phone-map-grid'),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      );
                    }),
            ),
        ],
      ),
    );
  }
}

/// "Floor 2 of 3" with a chevron (Phone-Map-Floors.dc.html): 36 px tall,
/// padding 0 10 0 12, r10, #131924 with a #2E3950 border, 13.5/600, in a
/// 44 px target. Opens the Floors sheet.
class _FloorChip extends StatelessWidget {
  const _FloorChip({required this.floor, required this.count});

  final int floor;
  final int count;

  @override
  Widget build(BuildContext context) {
    final label = 'Floor ${floor + 1} of $count';
    final style = GoogleFonts.getFont('Inter',
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: DelveColors.onSurface);
    return LayoutBuilder(builder: (context, box) {
      // Beside a toggle grown by large text the chip shortens to "2/3",
      // then to the chevron alone, rather than overflow.
      double width(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final w = painter.width;
        painter.dispose();
        return 12 + w + 6 + 16 + 10 + 2;
      }

      final short = '${floor + 1}/$count';
      final String? shown = width(label) <= box.maxWidth
          ? label
          : width(short) <= box.maxWidth
              ? short
              : null;
      return DelveTapTarget(
        key: PhoneMapScreen.floorChipKey,
        onTap: () => showFloorSheet(context),
        semanticLabel: '$label, change floor',
        focusRadius: 10,
        builder: (context, state) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: shown == null
                  ? const EdgeInsets.symmetric(horizontal: 9, vertical: 2)
                  : const EdgeInsets.fromLTRB(12, 2, 10, 2),
              decoration: BoxDecoration(
                color: DelveColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: DelveColors.outlineStrong),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (shown != null) ...[
                    Flexible(
                      child: Text(
                        shown,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  const DelveIcon(DelveIcons.chevronDown,
                      size: 16, color: DelveColors.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// The square map editor of side [side] in its pinch-zoomable viewport.
class _MapBox extends StatelessWidget {
  const _MapBox({required this.ctx, required this.side});

  final _Ctx ctx;
  final double side;

  @override
  Widget build(BuildContext context) {
    final session = ctx.session;
    final d = session.dungeon;
    final floorIndex = ctx.floorIndex;
    final count = d.floors.length;
    final layout = d.floors[floorIndex];
    final n = math.max(layout.width, layout.height);
    final coords = session.phoneCoordinates;
    // With the A–Y / 1–25 gutter on, cells shrink so labels and rim fit.
    final cell = coords
        ? (side - DungeonMap.gutterLeft - 2 * DungeonMap.rimWidth) / n
        : side / n;
    final square = layout.width == layout.height;
    final finalRoom = d.finalRoom;
    final select = !ctx.editing;
    ctx.onSide(side);
    return PhoneMapViewport(
      key: PhoneMapScreen.mapKey,
      side: side,
      controller: ctx.viewer,
      // With a drawing tool the editor takes one finger for the stroke and
      // two for pan and zoom.
      panEnabled: select,
      scaleEnabled: select,
      // The artboard's `box-shadow: 0 0 0 2px wall` rim, drawn outside the
      // box when the map fills it exactly.
      rimColor: !coords && square ? session.palette.wall : null,
      child: Focus(
        focusNode: ctx.mapNode,
        includeSemantics: false,
        child: DungeonMapEditor(
          key: PhoneMapScreen.editorKey,
          mapKey: PhoneMapScreen.dungeonMapKey,
          layout: layout,
          tool: session.tool,
          selection: session.selection,
          floorIndex: floorIndex,
          floorCount: count,
          view: session.view,
          cellSize: math.max(1.0, cell),
          showCoordinates: coords,
          palette: session.palette,
          touch: true,
          stairsDirection: ctx.stairs,
          // Only on the final room's floor: a floor without an end room or
          // stairs down would otherwise get a skull on its last room.
          showBossMarker: d.params.showsBossMarker &&
              finalRoom != null &&
              d.floorOf(finalRoom.number) == floorIndex,
          bossRoomNumber:
              finalRoom != null && d.floorOf(finalRoom.number) == floorIndex
                  ? finalRoom.number
                  : null,
          loot: [
            for (final item in d.loot.items)
              if (d.floorOf(item.roomNumber) == floorIndex) item,
          ],
          roomLabel: d.roomLabel,
          viewerController: ctx.viewer,
          onEdit: (op) => runEdit(context, session, op),
          onSelect: session.select,
          onRefused: (reason) => showEditRefusal(context, reason),
        ),
      ),
    );
  }
}

/// The smallest map the portrait layout squeezes to before it scrolls.
const double _minMapSide = 160;

/// The tool dock: 44 px buttons, padding 4, a 1 px border.
const double _toolDockHeight = 54;

/// The dock on one row: 7 x 44 + 6 x 2 + 2 x 4 + 2.
const double _toolDockWidth = 330;

TextStyle _hintStyle() =>
    const TextStyle(fontSize: 13, color: DelveColors.muted);

TextStyle _barHintStyle({bool stacked = false}) => TextStyle(
    fontSize: stacked ? 12.5 : 13,
    height: 1.35,
    color: DelveColors.onSurfaceVariant);

TextStyle _doneStyle() => GoogleFonts.getFont('Inter',
    fontSize: 14, fontWeight: FontWeight.w600, color: DelveColors.primary);

/// The block between the map and the dock: with Select the hint (12 px
/// above it, 16 below) or the crowded-grid warning; with a drawing tool
/// the edit bar (10 above, 12 below; Phone-Edit.dc.html).
class _HintSlot extends StatelessWidget {
  const _HintSlot({required this.ctx, this.zoomFirst = false});

  final _Ctx ctx;
  final bool zoomFirst;

  /// The warning, counted across every floor (for one floor, that floor's
  /// placed and asked-for rooms).
  static String _crowded(DungeonSession session) {
    final dungeon = session.dungeon;
    final layout = dungeon.layout;
    final n = suggestedGridSize(layout.requestedRooms);
    return 'Only ${dungeon.totalRooms} of '
        '${layout.requestedRooms * dungeon.floors.length} '
        'rooms fit. Try a $n×$n grid.';
  }

  static String _hint(DungeonSession session) =>
      session.dungeon.floors.length > 1
          ? PhoneMapScreen.floorsHint
          : PhoneMapScreen.selectHint;

  static double _textHeight(
      BuildContext context, String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0.0, width));
    final h = painter.height;
    painter.dispose();
    return h;
  }

  static Size _textSize(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final s = painter.size;
    painter.dispose();
    return s;
  }

  /// How tall the slot is across [width] (the body's width) at the
  /// current text size: with a drawing [tool] the edit bar's block, else
  /// the hint's (or the warning's).
  static double height(
      BuildContext context, DungeonSession session, double width,
      {DelveTool tool = DelveTool.select, bool zoomFirst = false}) {
    if (tool == DelveTool.select) {
      if (session.dungeon.crowded) {
        return 12 +
            _textHeight(context, _crowded(session),
                const TextStyle(fontSize: 12.5, height: 1.4), width - 40 - 26) +
            22 +
            16;
      }
      return 12 +
          _textHeight(context, _hint(session), _hintStyle(), width - 40) +
          16;
    }
    // The bar: 16 px margins, a 1 px border, padding 4 4 4 14; the text
    // (or the stairs choice) beside two 44 px buttons and Done, 4 apart.
    final done = _textSize(context, 'Done', _doneStyle());
    if (zoomFirst) {
      // The scrolling layout stacks the bar (as the landscape column
      // does): the hint on its own line, padding 4 10 0 8, over a row of
      // Undo, Redo and Done; padding 4, a 1 px border.
      final double top;
      if (tool == DelveTool.placeStairs) {
        final line = _textSize(
                context,
                'Down',
                GoogleFonts.getFont('Inter',
                    fontSize: 13.5, fontWeight: FontWeight.w600))
            .height;
        top = math.max(36.0, line + 4);
      } else {
        top = _textHeight(
            context,
            PhoneMapScreen.toolHint(tool, zoomFirst: true),
            _barHintStyle(stacked: true),
            width - 32 - 2 - 8 - 18);
      }
      final bar = math.max(52.0, 4 + top + math.max(44.0, done.height) + 8 + 2);
      return 10 + bar + 12;
    }
    final doneW = done.width + 24;
    final inner = width - 32 - 2 - 18;
    final textW = inner - 4 - 44 - 4 - 44 - 4 - doneW;
    final double content;
    if (tool == DelveTool.placeStairs) {
      final line = _textSize(
              context,
              'Down',
              GoogleFonts.getFont('Inter',
                  fontSize: 13.5, fontWeight: FontWeight.w600))
          .height;
      content = math.max(36.0, line + 4) + 8;
    } else {
      content = _textHeight(
          context,
          PhoneMapScreen.toolHint(tool, zoomFirst: zoomFirst),
          _barHintStyle(),
          textW);
    }
    final bar =
        math.max(52.0, math.max(44.0, math.max(done.height, content)) + 10);
    return 10 + bar + 12;
  }

  /// The tallest the slot gets at [width], whichever tool is picked: what
  /// the portrait layout keeps free under the map.
  static double maxHeight(
      BuildContext context, DungeonSession session, double width,
      {bool zoomFirst = false}) {
    var h = height(context, session, width);
    for (final t in DelveTool.values) {
      if (t == DelveTool.select) continue;
      h = math.max(
          h, height(context, session, width, tool: t, zoomFirst: zoomFirst));
    }
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final session = ctx.session;
    if (ctx.editing) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        // Stacked in the scrolling layout, so Done sits by the dock.
        child: _EditBar(ctx: ctx, zoomFirst: zoomFirst, stacked: zoomFirst),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: landscapeHint(session),
    );
  }

  /// The hint, or the crowded-grid warning, without the slot's spacing.
  static Widget landscapeHint(DungeonSession session) => session.dungeon.crowded
      ? DangerCallout(
          key: const ValueKey('phone-map-crowded'),
          message: _crowded(session),
        )
      : Text(
          _hint(session),
          key: const ValueKey('phone-map-hint'),
          textAlign: TextAlign.center,
          style: _hintStyle(),
        );
}

/// The edit bar that replaces the hint while a drawing tool is active
/// (Phone-Edit.dc.html): at least 52 tall, padding 4 4 4 14, r14, #131924,
/// a #232C3D border; the tool's hint (13/1.35 #A3ADBF), or Place stairs'
/// Up | Down choice, then Undo and Redo (44 px) and a brass Done. With
/// [stacked] (the landscape side column, Phone-Edit-Landscape.dc.html) the
/// hint takes its own line above the buttons.
///
/// A button that takes itself away moves keyboard focus on rather than
/// dropping it: Done to the dock's Select, and Undo (or Redo) to the other
/// one when it has nothing left to undo (or redo).
class _EditBar extends StatefulWidget {
  const _EditBar(
      {required this.ctx, this.stacked = false, this.zoomFirst = false});

  final _Ctx ctx;
  final bool stacked;
  final bool zoomFirst;

  @override
  State<_EditBar> createState() => _EditBarState();
}

class _EditBarState extends State<_EditBar> {
  final _undoNode = FocusNode(debugLabel: 'Edit bar undo', skipTraversal: true);
  final _redoNode = FocusNode(debugLabel: 'Edit bar redo', skipTraversal: true);
  final _doneNode = FocusNode(debugLabel: 'Edit bar done');

  @override
  void dispose() {
    _undoNode.dispose();
    _redoNode.dispose();
    _doneNode.dispose();
    super.dispose();
  }

  // Focuses the button in [node] once it is enabled, else Done.
  void _focusOther(FocusNode node) {
    final session = widget.ctx.session;
    final enabled = node == _redoNode ? session.canRedo : session.canUndo;
    if (enabled) {
      EditorFocus.focusFirstSoon(node);
    } else {
      _doneNode.requestFocus();
    }
  }

  Widget _wrap(FocusNode node, Widget child) =>
      Focus(focusNode: node, includeSemantics: false, child: child);

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final stacked = widget.stacked;
    final zoomFirst = widget.zoomFirst;
    final session = ctx.session;
    final tool = session.tool;
    final Widget text = tool == DelveTool.placeStairs
        ? Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: DelveSegmented<StairsDirection>(
                key: PhoneMapScreen.stairsDirectionKey,
                height: 36,
                segments: const [
                  DelveSegment(StairsDirection.up, 'Up',
                      semanticLabel: 'Stairs up'),
                  DelveSegment(StairsDirection.down, 'Down',
                      semanticLabel: 'Stairs down'),
                ],
                selected: ctx.stairs,
                onChanged: ctx.onStairs,
              ),
            ),
          )
        : Semantics(
            liveRegion: true,
            child: Text(
              PhoneMapScreen.toolHint(tool, zoomFirst: zoomFirst),
              key: const ValueKey('phone-edit-hint'),
              style: _barHintStyle(stacked: stacked),
            ),
          );
    final undo = _wrap(
      _undoNode,
      DelveIconButton(
        icon: const DelveIcon(DelveIcons.undo),
        tooltip: 'Undo',
        size: DelveIconButtonSize.phone,
        onPressed: session.canUndo
            ? () {
                final had = EditorFocus.holds(_undoNode);
                session.undo();
                if (had && !session.canUndo) _focusOther(_redoNode);
              }
            : null,
      ),
    );
    final redo = _wrap(
      _redoNode,
      DelveIconButton(
        icon: const DelveIcon(DelveIcons.redo),
        tooltip: 'Redo',
        size: DelveIconButtonSize.phone,
        onPressed: session.canRedo
            ? () {
                final had = EditorFocus.holds(_redoNode);
                session.redo();
                if (had && !session.canRedo) _focusOther(_undoNode);
              }
            : null,
      ),
    );
    final done = DelveTapTarget(
      key: PhoneMapScreen.doneKey,
      focusNode: _doneNode,
      onTap: () {
        final had = EditorFocus.holds(_doneNode);
        session.setTool(DelveTool.select);
        if (had) EditorFocus.focusFirstSoon(ctx.dockNode);
      },
      semanticLabel: 'Done editing',
      focusRadius: DelveRadii.controlLarge,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text('Done', style: _doneStyle()),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Editing',
      child: Container(
        key: PhoneMapScreen.editBarKey,
        constraints: const BoxConstraints(minHeight: 52),
        padding: stacked
            ? const EdgeInsets.all(4)
            : const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(
          color: DelveColors.surface,
          borderRadius: BorderRadius.circular(DelveRadii.cardLarge - 2),
          border: Border.all(color: DelveColors.outline),
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 8, 0),
                    child: text,
                  ),
                  Row(
                    children: [
                      undo,
                      const SizedBox(width: 4),
                      redo,
                      const Spacer(),
                      done,
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 4),
                  undo,
                  const SizedBox(width: 4),
                  redo,
                  const SizedBox(width: 4),
                  done,
                ],
              ),
      ),
    );
  }
}

Widget _tools(_Ctx ctx, {int? perRow}) => Focus(
      // Done moves focus here (to Select) when it took itself away.
      focusNode: ctx.dockNode,
      includeSemantics: false,
      child: ToolPalette(
        dock: true,
        selected: ctx.session.tool,
        onSelected: ctx.session.setTool,
        perRow: perRow,
      ),
    );

Widget _peek(BuildContext context, DungeonSession session) => LootPeek(
      key: const ValueKey('phone-loot-peek'),
      dungeon: session.dungeon,
      onOpen: () => showLootSheet(context),
    );

/// The selection bar for a selected door, trap or stairs, or null.
Widget? _selectionBar(_Ctx ctx, FocusNode barNode) {
  final info = SelectionCardInfo.of(ctx.session.dungeon, ctx.session.selection);
  if (info == null) return null;
  return Focus(
    focusNode: barNode,
    includeSemantics: false,
    child: PhoneSelectionBar(session: ctx.session, info: info),
  );
}

/// Portrait: Phone-Map.dc.html with the room sheet laid over the bottom and
/// the selection bar above the peek.
class _PortraitBody extends StatelessWidget {
  const _PortraitBody({required this.ctx, required this.barNode});

  final _Ctx ctx;
  final FocusNode barNode;

  @override
  Widget build(BuildContext context) {
    final session = ctx.session;
    final roomOpen = session.selectedRoom != null;
    final bar = _selectionBar(ctx, barNode);
    return LayoutBuilder(builder: (context, box) {
      // What stays free under the map whatever the tool, so picking one
      // never changes the map's size.
      final slot = _HintSlot.maxHeight(context, session, box.maxWidth);
      final rest = slot + _toolDockHeight + 12;
      // The slot as shown: the edit bar while a drawing tool is on (a
      // door, trap or stairs selection survives a tool change).
      final hintNow =
          _HintSlot.height(context, session, box.maxWidth, tool: session.tool);
      // Where the dock ends (body coordinates) for a main column
      // [mainHeight] tall; infinite in the scrolling layout.
      double dockBottom(double mainHeight) {
        final h = mainHeight - PhoneMapScreen.viewRowHeight;
        if (h - 4 - rest < _minMapSide) return double.infinity;
        final side = math.min(box.maxWidth - 40, h - 4 - rest).floorToDouble();
        return PhoneMapScreen.viewRowHeight +
            4 +
            side +
            hintNow +
            _toolDockHeight;
      }

      final main = Column(
        children: [
          _ViewRow(ctx: ctx),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              // Hidden under the room sheet: keep screen readers out of
              // what the sheet covers.
              Widget hidden(Widget child) =>
                  ExcludeSemantics(excluding: roomOpen, child: child);
              if (c.maxHeight - 4 - rest < _minMapSide) {
                // Large text on a short phone: the hint and tools no
                // longer fit under a usable map, so the map keeps a usable
                // size and the column scrolls. Never under a drawing
                // stroke: with a drawing tool the map editor claims every
                // finger that lands on it. Scrolling by hand stays on (a
                // fixed page could open with the edit bar's Done and the
                // dock below the screen, out of reach).
                return SingleChildScrollView(
                  key: PhoneMapScreen.scrollKey,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: _MapBox(
                          ctx: ctx,
                          side: math
                              .min(c.maxWidth - 40, _minMapSide)
                              .floorToDouble(),
                        ),
                      ),
                      // The slot keeps its tallest height whatever the
                      // tool, so the dock under it stays put when one is
                      // picked.
                      hidden(ConstrainedBox(
                        constraints: BoxConstraints(
                            minHeight: _HintSlot.maxHeight(
                                context, session, c.maxWidth,
                                zoomFirst: true)),
                        child:
                            Center(child: _HintSlot(ctx: ctx, zoomFirst: true)),
                      )),
                      hidden(_tools(ctx)),
                      const SizedBox(height: 12),
                    ],
                  ),
                );
              }
              final most = math
                  .min(c.maxWidth - 40, c.maxHeight - 4 - rest)
                  .floorToDouble();
              return Align(
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Laid out last: the map takes what the hint and tools
                    // leave, up to the width less its 20 px margins and
                    // never more than the room the edit bar leaves.
                    Flexible(
                      child: LayoutBuilder(builder: (context, c) {
                        final side =
                            math.min(most, c.maxHeight - 4).floorToDouble();
                        if (side < 40) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: _MapBox(ctx: ctx, side: side),
                        );
                      }),
                    ),
                    hidden(_HintSlot(ctx: ctx)),
                    hidden(_tools(ctx)),
                    const SizedBox(height: 12),
                  ],
                ),
              );
            }),
          ),
        ],
      );
      // Phone-Room shows no peek; keep its space so the map does not jump
      // when the sheet opens. The undo SnackBar (dungeon route only) floats
      // above it.
      final peek = ReserveSnackBarSpace(
        child: Visibility(
          visible: !roomOpen,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: _peek(context, session),
        ),
      );
      return Stack(
        children: [
          Positioned.fill(
            child: CustomMultiChildLayout(
              delegate: _PortraitLayout(
                dockBottom: dockBottom,
                bottomInset: MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                LayoutId(id: _Part.main, child: main),
                LayoutId(id: _Part.peek, child: peek),
                if (bar != null) LayoutId(id: _Part.bar, child: bar),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RoomSheet(maxHeight: box.maxHeight),
          ),
        ],
      );
    });
  }
}

enum _Part { main, peek, bar }

/// Lays out the portrait body: the loot peek at the bottom at its own
/// height, the main column (view row, map, hint, dock) above it, and the
/// selection bar 12 px in from the sides, 8 px above the peek
/// (Phone-Selection.dc.html), or over the peek when it would cover the
/// dock there.
class _PortraitLayout extends MultiChildLayoutDelegate {
  _PortraitLayout({required this.dockBottom, required this.bottomInset});

  final double Function(double mainHeight) dockBottom;
  final double bottomInset;

  @override
  void performLayout(Size size) {
    final peek = layoutChild(
        _Part.peek,
        BoxConstraints(
            minWidth: size.width,
            maxWidth: size.width,
            maxHeight: size.height));
    final mainHeight = math.max(0.0, size.height - peek.height);
    layoutChild(_Part.main, BoxConstraints.tight(Size(size.width, mainHeight)));
    positionChild(_Part.main, Offset.zero);
    positionChild(_Part.peek, Offset(0, mainHeight));
    if (!hasChild(_Part.bar)) return;
    final width = math.max(0.0, size.width - 24);
    final bar = layoutChild(
        _Part.bar,
        BoxConstraints(
            minWidth: width, maxWidth: width, maxHeight: size.height));
    final above = mainHeight - 8 - bar.height;
    final y = above >= dockBottom(mainHeight) + 8
        ? above
        : size.height - bottomInset - 12 - bar.height;
    positionChild(_Part.bar, Offset(12, math.max(0.0, y)));
  }

  @override
  bool shouldRelayout(_PortraitLayout oldDelegate) => true;
}

/// Landscape: the map on the left, a scrolling side column on the right.
class _LandscapeBody extends StatelessWidget {
  const _LandscapeBody({required this.ctx, required this.barNode});

  final _Ctx ctx;
  final FocusNode barNode;

  /// Narrowest the side column gets.
  static const double minColumn = 280;

  @override
  Widget build(BuildContext context) {
    final session = ctx.session;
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
      final columnWidth = box.maxWidth - 20 - side - 20 - 16;
      final Widget column;
      if (n != null && session.dungeon.roomByNumber(n) != null) {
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
            child: phoneRoomDetail(context, session, session.dungeon, n),
          ),
        );
      } else {
        final bar = _selectionBar(ctx, barNode);
        column = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(0, 0, 0, 16 + bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ctx.editing)
                _EditBar(ctx: ctx, stacked: true)
              else
                _HintSlot.landscapeHint(session),
              const SizedBox(height: 16),
              // Phone-Edit-Landscape.dc.html: a 4 + 3 dock when the column
              // is narrower than one row of tools.
              Center(
                child: _tools(ctx,
                    perRow: columnWidth < _toolDockWidth ? 4 : null),
              ),
              const SizedBox(height: 16),
              if (bar != null)
                bar
              else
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
                : _MapBox(ctx: ctx, side: side),
          ),
          Expanded(
            child: Column(
              children: [
                _ViewRow(ctx: ctx, padding: 0),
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
