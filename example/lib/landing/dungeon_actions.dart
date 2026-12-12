import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dungeon_card.dart';

/// What a saved dungeon's actions button offers (the plan's row actions;
/// Open is the card itself).
enum DungeonAction {
  /// Give it a name ([showRenameDialog]).
  rename('Rename', DelveIcons.pencil),

  /// Copy it as a new entry.
  duplicate('Duplicate', DelveIcons.copy),

  /// Delete it, after [showDeleteDialog].
  delete('Delete', DelveIcons.trash);

  const DungeonAction(this.label, this.icon);

  /// The row's text.
  final String label;

  /// The row's icon.
  final DelveIcons icon;

  /// Whether the row is drawn in the danger colour (#F06A55).
  bool get danger => this == delete;

  /// Key of the row in the menu or sheet.
  ValueKey<String> get key => ValueKey('dungeon-action-$name');
}

TextStyle _menuText(Color color) => GoogleFonts.getFont('Inter',
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: DelveText.interNormal,
    color: color);

/// The desktop card's actions button and its menu (Landing-Actions.dc.html),
/// styled like the editor's Export menu: a #182030 panel, r10, 1 px
/// #2E3950 border, 4 px padding, at least 180 wide, under a 0 8 24 shadow.
///
/// The menu opens 6 px below the 36 x 34 kebab with its right edge on the
/// kebab's right edge (MenuAnchor would start it at the kebab's left; the
/// offset is worked out from the widest row at the current text size).
/// While it is open the kebab is #1B2332 behind a #E8ECF3 icon.
///
/// Rows are 36 px with padding 0 12, a 16 px #C9D0DC icon, a 12 px gap and
/// Inter 13/600 #E8ECF3; hover and keyboard focus fill them #1B2332. Rename
/// (pencil) and Duplicate (copy), a 1 px #232C3D divider with 4 px above and
/// below, then Delete (bin), text and icon in #F06A55.
///
/// Opening the menu focuses its first row; arrow keys move between rows,
/// Enter or Space picks one and Escape closes the menu.
class DungeonActionsMenu extends StatefulWidget {
  /// The button labelled [label] ("Actions for <name>"); [onSelected] runs
  /// after the menu has closed.
  const DungeonActionsMenu(
      {super.key, required this.label, required this.onSelected});

  /// The button's accessible name, unique per card.
  final String label;

  /// The picked action.
  final ValueChanged<DungeonAction> onSelected;

  /// Smallest row width (the Export menu's).
  static const double minRowWidth = 180;

  /// The panel's padding on each side.
  static const double panelPadding = 4;

  /// Width of the kebab (the toolbar icon button).
  static const double buttonWidth = 36;

  /// The panel's width at [scaler]: the widest row (padding 12, 16 px
  /// icon, 12 px gap, label, padding 12), at least [minRowWidth], plus the
  /// panel's padding.
  static double menuWidth(TextScaler scaler) {
    var widest = 0.0;
    for (final action in DungeonAction.values) {
      final painter = TextPainter(
        text: TextSpan(
            text: action.label, style: _menuText(DelveColors.onSurface)),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    final row =
        math.max(minRowWidth, 12 + 16 + 12 + widest.ceilToDouble() + 12);
    return row + 2 * panelPadding;
  }

  @override
  State<DungeonActionsMenu> createState() => _DungeonActionsMenuState();
}

class _DungeonActionsMenuState extends State<DungeonActionsMenu> {
  final _controller = MenuController();
  final _firstItem = FocusNode(debugLabel: 'Dungeon actions first item');

  @override
  void dispose() {
    _firstItem.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_controller.isOpen) {
      _controller.close();
    } else {
      _controller.open();
    }
  }

  void _focusFirst() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.isOpen) _firstItem.requestFocus();
      });

  static ButtonStyle _itemStyle(Color color) => ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
            Size(DungeonActionsMenu.minRowWidth, 36)),
        padding:
            const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        textStyle: WidgetStatePropertyAll(_menuText(color)),
        foregroundColor: WidgetStatePropertyAll(color),
        iconColor: WidgetStatePropertyAll(
            color == DelveColors.danger ? color : DelveColors.onSurfaceSoft),
        iconSize: const WidgetStatePropertyAll(16),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)
                ? DelveColors.controlRaised
                : const Color(0x00000000)),
        overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DelveRadii.small)))),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );

  Widget _item(DungeonAction action, {FocusNode? focusNode}) {
    final color = action.danger ? DelveColors.danger : DelveColors.onSurface;
    return MenuItemButton(
      key: action.key,
      focusNode: focusNode,
      style: _itemStyle(color),
      leadingIcon: DelveIcon(action.icon, size: 16),
      // The menu has closed by the time this runs.
      onPressed: () => widget.onSelected(action),
      child: Text(action.label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width =
        DungeonActionsMenu.menuWidth(MediaQuery.textScalerOf(context));
    return MenuAnchor(
      controller: _controller,
      onOpen: () {
        setState(() {});
        _focusFirst();
      },
      onClose: () {
        if (mounted) setState(() {});
      },
      // Right edge on the kebab's right edge, 6 px below it.
      alignmentOffset: Offset(DungeonActionsMenu.buttonWidth - width, 6),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(DelveColors.surfaceContainer),
        surfaceTintColor: WidgetStatePropertyAll(Color(0x00000000)),
        shadowColor: WidgetStatePropertyAll(Color(0x66000000)),
        elevation: WidgetStatePropertyAll(8),
        padding: WidgetStatePropertyAll(
            EdgeInsets.all(DungeonActionsMenu.panelPadding)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(DelveRadii.control)),
          side: BorderSide(color: DelveColors.outlineStrong),
        )),
      ),
      menuChildren: [
        _item(DungeonAction.rename, focusNode: _firstItem),
        _item(DungeonAction.duplicate),
        Container(
          height: 1,
          margin: const EdgeInsets.symmetric(vertical: 4),
          color: DelveColors.outline,
        ),
        _item(DungeonAction.delete),
      ],
      builder: (context, controller, _) => DelveIconButton(
        icon: const DelveIcon(DelveIcons.more),
        tooltip: 'Actions',
        semanticLabel: widget.label,
        size: DelveIconButtonSize.toolbar,
        color: DelveColors.onSurfaceVariant,
        expanded: controller.isOpen,
        onPressed: _toggle,
      ),
    );
  }
}

/// Opens a saved dungeon's actions as a phone bottom sheet
/// (Phone-Landing-Actions.dc.html), styled like the map's More menu, and
/// completes with the picked action once the sheet has closed (null when
/// it was dismissed).
///
/// The [DelveSheetSurface] (padding 8 8 12) over the 62 % scrim starts with
/// a header (padding 0 12 12, gap 3, a 1 px #232C3D line and 4 px under
/// it): the name in Fraunces 18/700 and "Large · 8 rooms · CR 6 · Edited
/// 2 h ago" in Mono 11.5 #A3ADBF. Then the rows: at least 52 tall, padding
/// 0 12, r12, a 20 px icon in #C9D0DC, a 12 px gap and Inter 15/500,
/// filling #182030 on hover: Rename, Duplicate and Delete (all #F06A55).
Future<DungeonAction?> showDungeonActionsSheet(BuildContext context,
        {required DungeonSummary summary}) =>
    showModalBottomSheet<DungeonAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close menu',
      builder: (_) => DungeonActionsSheet(summary: summary),
    );

/// The body of [showDungeonActionsSheet]. Each row pops the sheet with its
/// action.
class DungeonActionsSheet extends StatelessWidget {
  /// The sheet for the dungeon [summary] describes.
  const DungeonActionsSheet({super.key, required this.summary});

  /// The dungeon's name and details for the header.
  final DungeonSummary summary;

  @override
  Widget build(BuildContext context) => DelveSheetSurface(
        routeName: summary.actionsLabel,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        // Scrolls when a landscape phone is too short for every row.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                margin: const EdgeInsets.only(bottom: 4),
                decoration: const BoxDecoration(
                  border:
                      Border(bottom: BorderSide(color: DelveColors.outline)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(summary.name, style: DelveText.headerTitle()),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${summary.meta} · ${summary.edited}',
                      semanticsLabel:
                          '${summary.metaSpoken}, ${summary.editedSpoken}',
                      style: DelveText.mono(11.5,
                          color: DelveColors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              for (final action in DungeonAction.values)
                _SheetRow(
                  action: action,
                  onTap: () => Navigator.of(context).pop(action),
                ),
            ],
          ),
        ),
      );
}

/// One row of the actions sheet, built like the More menu's rows.
class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.action, required this.onTap});

  final DungeonAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = action.danger ? DelveColors.danger : DelveColors.onSurface;
    return DelveTapTarget(
      key: action.key,
      onTap: onTap,
      semanticLabel: action.label,
      focusRadius: DelveRadii.controlLarge,
      // The row fills on hover itself.
      hoverOverlay: false,
      builder: (context, state) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: state.pressed || state.hovered
              ? DelveColors.surfaceContainer
              : const Color(0x00000000),
          borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
        ),
        child: Row(
          children: [
            DelveIcon(action.icon,
                size: 20,
                color: action.danger
                    ? DelveColors.danger
                    : DelveColors.onSurfaceSoft),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                action.label,
                style: GoogleFonts.getFont('Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: DelveText.interNormal,
                    color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Longest name [showRenameDialog] accepts.
const int kMaxDungeonName = 60;

/// Asks for a new name for the dungeon now called [name]
/// (Landing-Rename.dc.html, Phone-Landing-Rename.dc.html). Completes with
/// the text to give `DungeonLibrary.rename` (empty means "use the generated
/// name"), or null when cancelled.
Future<String?> showRenameDialog(BuildContext context,
        {required String name}) =>
    showDelveDialog<String>(
      context: context,
      builder: (_) => RenameDialog(name: name),
    );

/// The rename dialog: a [DelveDialog] titled "Rename dungeon" holding the
/// "Name" label (Inter 12 #8792A8), the field (44 tall, r10, padding 0 12,
/// #0F141D, Inter 14 #E8ECF3, prefilled and selected, at most
/// [kMaxDungeonName] characters; focused it has a 1 px brass border and a
/// 3 px brass ring at 18 %), and a helper row: "Leave it empty to use the
/// generated name." (12.5 #8792A8) with the "30/60" count (Mono 12) at the
/// right. Then the outlined Cancel and the compact brass Save. Enter saves.
/// A name longer than [kMaxDungeonName] is shown cut short; saving it
/// unedited completes with null and keeps the full name.
class RenameDialog extends StatefulWidget {
  /// The dialog, prefilled with [name].
  const RenameDialog({super.key, required this.name});

  /// The current display name.
  final String name;

  /// Key of the text field.
  static const fieldKey = ValueKey('rename-field');

  /// Key of the Save button.
  static const saveKey = ValueKey('rename-save');

  /// Key of the Cancel button.
  static const cancelKey = ValueKey('rename-cancel');

  /// The helper line under the field.
  static const helper = 'Leave it empty to use the generated name.';

  @override
  State<RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<RenameDialog> {
  // Names made by Duplicate (" (copy)") or kept unique (" 2") can be longer
  // than the field allows, so the prefill may be cut short.
  late final String _prefill =
      widget.name.characters.take(kMaxDungeonName).toString();
  late final TextEditingController _controller = TextEditingController(
      text: _prefill)
    ..selection = TextSelection(baseOffset: 0, extentOffset: _prefill.length);
  final _focus = FocusNode(debugLabel: 'Rename field');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Saving a cut-short prefill untouched would rename the dungeon to the
  /// cut name, so it changes nothing, like Cancel.
  void _save() => Navigator.of(context).pop(
      _prefill != widget.name && _controller.text == _prefill
          ? null
          : _controller.text);

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final muted = GoogleFonts.getFont('Inter',
        fontSize: 12.5,
        height: DelveText.interNormal,
        color: DelveColors.muted);
    return DelveDialog(
      title: 'Rename dungeon',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text('Name',
                style: GoogleFonts.getFont('Inter',
                    fontSize: 12,
                    height: DelveText.interNormal,
                    color: DelveColors.muted)),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            // A minimum: large text makes the line taller.
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: DelveColors.surfaceSunken,
              borderRadius: BorderRadius.circular(DelveRadii.control),
              border: Border.all(
                  color: focused
                      ? DelveColors.primary
                      : DelveColors.outlineStrong),
              boxShadow: focused
                  ? const [
                      BoxShadow(color: Color(0x2EE2A84B), spreadRadius: 3),
                    ]
                  : const [],
            ),
            child: MergeSemantics(
              child: Semantics(
                label: 'Name',
                hint: RenameDialog.helper,
                child: TextField(
                  key: RenameDialog.fieldKey,
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: true,
                  decoration: null,
                  maxLines: 1,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(kMaxDungeonName),
                  ],
                  cursorColor: DelveColors.primary,
                  style: GoogleFonts.getFont('Inter',
                      fontSize: 14,
                      height: DelveText.interNormal,
                      color: DelveColors.onSurface),
                  onSubmitted: (_) => _save(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: ExcludeSemantics(
                      child: Text(RenameDialog.helper, style: muted))),
              const SizedBox(width: 12),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) {
                  final n = value.text.characters.length;
                  return Text(
                    '$n/$kMaxDungeonName',
                    semanticsLabel: '$n of $kMaxDungeonName characters',
                    style: DelveText.mono(12, color: DelveColors.muted),
                  );
                },
              ),
            ],
          ),
        ],
      ),
      actions: [
        DelveOutlinedButton(
          key: RenameDialog.cancelKey,
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        DelvePrimaryButton(
          key: RenameDialog.saveKey,
          label: 'Save',
          compact: true,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// Asks before deleting the dungeon called [name]
/// (Landing-Delete.dc.html, Phone-Landing-Delete.dc.html): "Delete
/// <name>?", "Its map, loot and DM notes will be gone. This can't be
/// undone.", an outlined Cancel that takes the focus and the solid red
/// Delete. Completes with true for Delete, otherwise false or null.
Future<bool?> showDeleteDialog(BuildContext context, {required String name}) =>
    showDelveDialog<bool>(
      context: context,
      builder: (context) => DelveDialog(
        title: 'Delete $name?',
        body: kDeleteDialogBody,
        actions: [
          DelveOutlinedButton(
            key: const ValueKey('delete-cancel'),
            label: 'Cancel',
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          DelveDangerButton(
            key: const ValueKey('delete-confirm'),
            label: 'Delete',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );

/// The delete dialog's body.
const kDeleteDialogBody =
    "Its map, loot and DM notes will be gone. This can't be undone.";
