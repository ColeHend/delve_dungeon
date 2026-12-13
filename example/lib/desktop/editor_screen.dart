import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/session.dart';
import '../app/share_actions.dart';
import '../rules/house_rules_screen.dart';
import 'editor_focus.dart';
import 'generator_panel.dart';
import 'inspector.dart';
import 'map_pane.dart';
import 'top_bar.dart';

/// Undoes the last step, a settings change or a map edit
/// ([DungeonSession.undo]); bound to Ctrl+Z (and Cmd+Z on Apple platforms)
/// by [EditorScreen].
class UndoParamsIntent extends Intent {
  /// Creates the intent.
  const UndoParamsIntent();
}

/// Redoes the next step ([DungeonSession.redo]); bound to Ctrl+Shift+Z and
/// Ctrl+Y (and the Cmd variants on Apple platforms) by [EditorScreen].
class RedoParamsIntent extends Intent {
  /// Creates the intent.
  const RedoParamsIntent();
}

/// Picks [tool]: its letter (V R C D T S E, [DelveTool.hotkey]) while focus
/// is in the map.
class PickToolIntent extends Intent {
  /// Creates the intent.
  const PickToolIntent(this.tool);

  /// The tool to pick.
  final DelveTool tool;
}

/// Moves the selected room one square (arrows), or with [resize] grows or
/// shrinks its right or bottom edge (Shift+arrows).
class NudgeIntent extends Intent {
  /// Creates the intent.
  const NudgeIntent(this.dx, this.dy, {this.resize = false});

  final int dx;
  final int dy;
  final bool resize;
}

/// Deletes the selected room, or removes the selected door, trap or stairs
/// (Delete, Backspace).
class DeleteSelectionIntent extends Intent {
  /// Creates the intent.
  const DeleteSelectionIntent();
}

/// Escape on the map: back to Select, then clears the selection.
class EscapeEditIntent extends Intent {
  /// Creates the intent.
  const EscapeEditIntent();
}

/// The desktop editor (Main.dc.html, the 1440x940 artboard): the
/// [EditorTopBar] (lines 24-47) over the body (line 48), shown by
/// `DelveShell` when the window is not phone-sized.
///
/// The artboard's body is a wrapping flex row of the "Generator settings"
/// aside (`flex: 1 1 300px`, line 49), the map `<main>` (`flex: 999 1
/// 640px`, line 115) and the "Loot and rooms" aside (`flex: 1 1 340px`,
/// line 169). Here:
///
/// * from [threeColumnWidth] (1280) up: three columns, 300 / the rest /
///   340, each scrolling on its own; the asides are #131924 with a #232C3D
///   border towards the map;
/// * below that: the 300 px settings column and one scrolling column with
///   the map pane over the inspector, which then has a top border instead
///   of the left one.
///
/// Keyboard: Ctrl+Z undoes and Ctrl+Shift+Z / Ctrl+Y redo every step,
/// settings and map edits alike (Cmd on macOS too), except while a text
/// field has focus, where the keys keep their text-editing meaning. Focus
/// traverses the top bar, the settings, the map pane and then the
/// inspector.
///
/// Map shortcuts (Main-Edit-Details.dc.html), never while a text field has
/// focus; otherwise each reports itself disabled, so the key goes on to
/// focus traversal, menus or steppers:
///
/// * V R C D T S E pick a tool while focus is in the map (a click on the
///   map focuses it; [EditorFocus.mapNode]);
/// * arrows move the selected room a square, Shift+arrows resize it, and
///   Delete / Backspace delete it (or remove the selected door, trap or
///   stairs), while focus is in the map or the inspector's edit card
///   ([EditorFocus.cardNode]);
/// * Escape goes back to Select, or clears the selection, when there is
///   something to do (else it still closes menus).
///
/// The top bar's Export menu copies or pastes a share code and saves the
/// map as a PNG (app/share_actions.dart); its House rules tab opens the
/// House rules page ([openHouseRules]). Paste goes through
/// [pasteShareCodeInDungeon]: with a library, a pasted dungeon opens as a
/// new saved entry in this editor; without one it replaces the dungeon.
///
/// With [onDungeons] (the landing's dungeon route), the top bar's selected
/// Dungeons tab leads back to all dungeons.
///
/// Reads the session from [DungeonScope].
class EditorScreen extends StatefulWidget {
  /// Creates the editor. [onDungeons] leaves the landing's dungeon route;
  /// null when the editor is the whole app.
  const EditorScreen({super.key, this.onDungeons});

  /// Back to the landing screen's list, or null when there is none.
  final VoidCallback? onDungeons;

  /// Body width from which the inspector gets its own column
  /// (300 + 640 + 340, the artboard's flex bases).
  static const threeColumnWidth = 1280.0;

  /// Width of the settings column (Main.dc.html line 49).
  static const panelWidth = 300.0;

  /// Width of the inspector column (Main.dc.html line 169).
  static const inspectorWidth = 340.0;

  /// Key of the settings column's scroll view.
  static const panelScrollKey = ValueKey('editor-panel-scroll');

  /// Key of the map column's scroll view (in the narrower layout it holds
  /// the inspector too).
  static const mainScrollKey = ValueKey('editor-main-scroll');

  /// Key of the inspector column's scroll view (three-column layout only).
  static const inspectorScrollKey = ValueKey('editor-inspector-scroll');

  /// Key of the inspector's #131924 block, in either layout.
  static const inspectorBlockKey = ValueKey('editor-inspector');

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final _panelScroll = ScrollController();
  final _mainScroll = ScrollController();
  final _inspectorScroll = ScrollController();
  final _mapNode = FocusNode(debugLabel: 'Map editor', skipTraversal: true);
  final _cardNode = FocusNode(
      debugLabel: 'Edit card', skipTraversal: true, canRequestFocus: false);

  @override
  void dispose() {
    _panelScroll.dispose();
    _mainScroll.dispose();
    _inspectorScroll.dispose();
    _mapNode.dispose();
    _cardNode.dispose();
    super.dispose();
  }

  bool get _inMap => EditorFocus.holds(_mapNode);
  bool get _inMapOrCard => _inMap || EditorFocus.holds(_cardNode);

  void _nudge(DungeonSession session, NudgeIntent intent) {
    final n = session.selectedRoom;
    if (n == null) return;
    final found = session.dungeon.roomByNumber(n);
    if (found == null) return;
    final r = found.room;
    final EditOp op = intent.resize
        ? ResizeRoom(
            n, GridRect(r.x, r.y, r.width + intent.dx, r.height + intent.dy))
        : MoveRoom(n, intent.dx, intent.dy);
    runRoomEdit(context, session, n, op);
  }

  // From inside the inspector card, a key that clears the selection takes
  // the card away; focus goes on to the card that replaces it.
  void _refocusCard(bool fromCard) {
    if (fromCard) EditorFocus.focusFirstSoon(_cardNode);
  }

  void _deleteSelection(DungeonSession session) {
    final s = session.selection;
    final fromCard = EditorFocus.holds(_cardNode);
    final EditOp op;
    final int floor;
    switch (s) {
      case RoomSelection(:final number):
        if (runRoomEdit(context, session, number, DeleteRoom(number))) {
          _refocusCard(fromCard);
        }
        return;
      case OpeningSelection(floor: final f, :final edge):
        floor = f;
        op = SetOpening(edge, null);
      case TrapSelection(floor: final f, :final cell):
        floor = f;
        op = ToggleTrap(cell);
      case StairsSelection(floor: final f, :final dir):
        floor = f;
        op = RemoveStairs(dir);
      case null:
        return;
    }
    session.setFloor(floor);
    if (runEdit(context, session, op)) _refocusCard(fromCard);
  }

  void _escape(DungeonSession session) {
    if (session.tool != DelveTool.select) {
      session.setTool(DelveTool.select);
    } else {
      final fromCard = EditorFocus.holds(_cardNode);
      session.select(null);
      _refocusCard(fromCard);
    }
  }

  static const _toolKeys = {
    DelveTool.select: LogicalKeyboardKey.keyV,
    DelveTool.drawRoom: LogicalKeyboardKey.keyR,
    DelveTool.drawCorridor: LogicalKeyboardKey.keyC,
    DelveTool.placeDoor: LogicalKeyboardKey.keyD,
    DelveTool.placeTrap: LogicalKeyboardKey.keyT,
    DelveTool.placeStairs: LogicalKeyboardKey.keyS,
    DelveTool.erase: LogicalKeyboardKey.keyE,
  };

  static Map<ShortcutActivator, Intent> _shortcuts() {
    final apple = defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final arrows = {
      LogicalKeyboardKey.arrowLeft: (-1, 0),
      LogicalKeyboardKey.arrowRight: (1, 0),
      LogicalKeyboardKey.arrowUp: (0, -1),
      LogicalKeyboardKey.arrowDown: (0, 1),
    };
    return {
      for (final meta in [false, if (apple) true]) ...{
        SingleActivator(LogicalKeyboardKey.keyZ, control: !meta, meta: meta):
            const UndoParamsIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ,
            control: !meta, meta: meta, shift: true): const RedoParamsIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, control: !meta, meta: meta):
            const RedoParamsIntent(),
      },
      for (final e in _toolKeys.entries)
        SingleActivator(e.value): PickToolIntent(e.key),
      for (final e in arrows.entries) ...{
        SingleActivator(e.key): NudgeIntent(e.value.$1, e.value.$2),
        SingleActivator(e.key, shift: true):
            NudgeIntent(e.value.$1, e.value.$2, resize: true),
      },
      const SingleActivator(LogicalKeyboardKey.delete):
          const DeleteSelectionIntent(),
      const SingleActivator(LogicalKeyboardKey.backspace):
          const DeleteSelectionIntent(),
      const SingleActivator(LogicalKeyboardKey.escape):
          const EscapeEditIntent(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.read(context);
    return Actions(
      actions: {
        UndoParamsIntent: _ParamsAction<UndoParamsIntent>(
            () => session.canUndo, session.undo),
        RedoParamsIntent: _ParamsAction<RedoParamsIntent>(
            () => session.canRedo, session.redo),
        PickToolIntent: _KeyAction<PickToolIntent>(
          (_) => _inMap,
          (i) => session.setTool(i.tool),
        ),
        // Map edits happen in the DM view only, as the cards show them.
        NudgeIntent: _KeyAction<NudgeIntent>(
          (_) =>
              _inMapOrCard &&
              session.view == MapView.dm &&
              session.selectedRoom != null,
          (i) => _nudge(session, i),
        ),
        DeleteSelectionIntent: _KeyAction<DeleteSelectionIntent>(
          (_) =>
              _inMapOrCard &&
              session.view == MapView.dm &&
              session.selection != null,
          (_) => _deleteSelection(session),
        ),
        EscapeEditIntent: _KeyAction<EscapeEditIntent>(
          (_) => session.tool != DelveTool.select || session.selection != null,
          (_) => _escape(session),
        ),
      },
      child: Shortcuts(
        shortcuts: _shortcuts(),
        // A scope of its own, so that focus left behind when a text field
        // unfocuses stays inside the Shortcuts and the keys keep working.
        child: FocusScope(
          autofocus: true,
          child: EditorFocus(
            mapNode: _mapNode,
            cardNode: _cardNode,
            child: Scaffold(
              backgroundColor: DelveColors.background,
              body: FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ordered(
                      1,
                      EditorTopBar(
                        onDungeons: widget.onDungeons,
                        onHouseRules: () => openHouseRules(context),
                        onExport: ExportMenuActions(
                          onCopyShareCode: () =>
                              copyShareCode(context, session),
                          onSaveMapPng: () => saveMapPng(context, session),
                          onSaveAllFloorsPng: () =>
                              saveAllFloorsPng(context, session),
                          onPasteShareCode: () =>
                              pasteShareCodeInDungeon(context, session),
                        ),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            constraints.maxWidth >=
                                    EditorScreen.threeColumnWidth
                                ? _threeColumns()
                                : _twoColumns(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A focus traversal group visited [order]th.
  Widget _ordered(double order, Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder(order),
        child: FocusTraversalGroup(child: child),
      );

  /// A vertical scroll view with its own [controller] and scrollbar. The
  /// scroll behaviour's automatic desktop scrollbar is turned off for this
  /// view only (it would draw a second one); views inside keep theirs.
  Widget _scroll(ScrollController controller, Key key, Widget child) {
    final behavior = ScrollConfiguration.of(context);
    return Scrollbar(
      controller: controller,
      child: ScrollConfiguration(
        behavior: behavior.copyWith(scrollbars: false),
        child: SingleChildScrollView(
          key: key,
          controller: controller,
          child: ScrollConfiguration(behavior: behavior, child: child),
        ),
      ),
    );
  }

  /// The settings aside (line 49): 300 wide, #131924, right border.
  Widget _panelColumn() => _ordered(
        2,
        Container(
          width: EditorScreen.panelWidth,
          decoration: const BoxDecoration(
            color: DelveColors.surface,
            border: Border(right: BorderSide(color: DelveColors.outline)),
          ),
          child: _scroll(_panelScroll, EditorScreen.panelScrollKey,
              const GeneratorPanel()),
        ),
      );

  /// The inspector aside (line 169) on its #131924 fill, with a #232C3D
  /// border on the left in three columns and on top below the map.
  Widget _inspectorBlock({required bool top, required Widget child}) {
    const side = BorderSide(color: DelveColors.outline);
    return Container(
      key: EditorScreen.inspectorBlockKey,
      decoration: BoxDecoration(
        color: DelveColors.surface,
        border: top ? const Border(top: side) : const Border(left: side),
      ),
      child: child,
    );
  }

  Widget _threeColumns() => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panelColumn(),
          Expanded(
            child: _ordered(
                3,
                _scroll(
                    _mainScroll, EditorScreen.mainScrollKey, const MapPane())),
          ),
          SizedBox(
            width: EditorScreen.inspectorWidth,
            child: _ordered(
              4,
              _inspectorBlock(
                top: false,
                child: _scroll(_inspectorScroll,
                    EditorScreen.inspectorScrollKey, const Inspector()),
              ),
            ),
          ),
        ],
      );

  Widget _twoColumns() => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panelColumn(),
          Expanded(
            child: _scroll(
              _mainScroll,
              EditorScreen.mainScrollKey,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ordered(3, const MapPane()),
                  _ordered(
                      4, _inspectorBlock(top: true, child: const Inspector())),
                ],
              ),
            ),
          ),
        ],
      );
}

/// Runs [onInvoke] for a map shortcut when [isAvailable] holds and no text
/// field has focus; otherwise reports itself disabled so the key goes on.
class _KeyAction<T extends Intent> extends Action<T> {
  _KeyAction(this.isAvailable, this.onInvoke);

  final bool Function(T intent) isAvailable;
  final void Function(T intent) onInvoke;

  @override
  bool isEnabled(T intent) =>
      !_ParamsAction._editingText && isAvailable(intent);

  @override
  void invoke(T intent) => onInvoke(intent);
}

/// Runs [onInvoke] for an undo/redo shortcut when [isAvailable] holds and
/// no text field has focus. While one has, the action reports itself
/// disabled, so the key event goes on to the text field's own undo/redo
/// shortcuts.
class _ParamsAction<T extends Intent> extends Action<T> {
  _ParamsAction(this.isAvailable, this.onInvoke);

  final bool Function() isAvailable;
  final VoidCallback onInvoke;

  static bool get _editingText {
    final context = primaryFocus?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorStateOfType<EditableTextState>() != null;
  }

  @override
  bool isEnabled(T intent) => isAvailable() && !_editingText;

  @override
  void invoke(T intent) => onInvoke();
}
