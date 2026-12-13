import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/exporter.dart';
import '../app/session.dart';
import '../app/share_actions.dart';
import '../desktop/editor_focus.dart';
import '../rules/house_rules_screen.dart';
import 'grid_sheet.dart';

/// Label of the More menu's map image row: "Share map image" where the
/// image goes to the share sheet (Android, iOS), else "Save map PNG".
/// Follows [defaultTargetPlatform], so tests can switch it.
String mapImageRowLabel() => PlatformMapExporter.sharesOn(defaultTargetPlatform)
    ? 'Share map image'
    : 'Save map PNG';

/// Opens the phone map's "More actions" menu (the header's ⋯ button in
/// Phone-Map.dc.html): a small sheet with Copy seed, Copy / Paste share
/// code, Share map image (Save map PNG off Android and iOS) of the floor on
/// screen, and "All floors" with several floors, Grid size… (a custom map:
/// the Grid size sheet in apply mode, [showGridApplySheet]), Renumber
/// rooms, Map style, Show coordinates and House rules (which opens the
/// House rules page, [openHouseRules]), then, with [onAllDungeons] (the
/// landing's dungeon route), "All dungeons" (Phone-Ways-Back.dc.html).
///
/// The share-code, image and All dungeons rows close the sheet first, then
/// run their action (app/share_actions.dart) against [context], which
/// stays mounted. Paste goes through [pasteShareCodeInDungeon]: with a
/// library, a pasted dungeon opens as a new saved entry on this map;
/// without one it replaces the dungeon.
Future<void> showMoreMenu(BuildContext context, {VoidCallback? onAllDungeons}) {
  final session = DungeonScope.read(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final exporter = MapExporterScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The surface draws its own handle; the theme's would add a second
    // one in a 48 px strip above the sheet.
    showDragHandle: false,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    barrierColor: DelveColors.scrim,
    barrierLabel: 'Close menu',
    builder: (_) => MoreMenu(
      session: session,
      messenger: messenger,
      onCopyShareCode: () => copyShareCode(context, session),
      onPasteShareCode: () => pasteShareCodeInDungeon(context, session),
      onSaveMapImage: () => saveMapPng(context, session, exporter),
      onSaveAllFloors: session.dungeon.floors.length > 1
          ? () => saveAllFloorsPng(context, session, exporter)
          : null,
      onGridSize:
          session.custom ? () => showGridApplySheet(context, session) : null,
      // Rooms without a drag (as desktop's Add room); DM view only.
      onAddRoom: session.view == MapView.dm
          ? () => addFreeRoom(context, session)
          : null,
      // A map edit, so DM view only, and only with rooms to number (as
      // on desktop).
      onRenumber: session.view == MapView.dm && session.dungeon.totalRooms > 0
          ? () => runEdit(context, session, const Renumber())
          : null,
      onHouseRules: () => openHouseRules(context),
      onAllDungeons: onAllDungeons,
    ),
  );
}

TextStyle _rowLabel() => GoogleFonts.getFont('Inter',
    fontSize: 15, fontWeight: FontWeight.w500, color: DelveColors.onSurface);

/// The More actions sheet body: rows at least 52 px tall, Inter 15/500
/// labels, a 20 px leading icon where the kit has one. Built from the
/// phone sheet surface (Phone-Loot.dc.html / Phone-Room.dc.html) and the
/// kit's pills and switch; the menu itself is drawn in
/// Phone-Ways-Back.dc.html, whose last row, "All dungeons" (a leading back
/// chevron, nothing trailing), shows only with [onAllDungeons].
class MoreMenu extends StatelessWidget {
  /// The menu for [session]. [messenger] shows "Seed copied" after the
  /// sheet closes. Rows whose callback is null are left out; each given
  /// callback runs after the sheet has closed.
  const MoreMenu({
    super.key,
    required this.session,
    this.messenger,
    this.onCopyShareCode,
    this.onPasteShareCode,
    this.onSaveMapImage,
    this.onSaveAllFloors,
    this.onGridSize,
    this.onAddRoom,
    this.onRenumber,
    this.onHouseRules,
    this.onAllDungeons,
  });

  /// The session the rows act on.
  final DungeonSession session;

  /// Shows the "Seed copied" SnackBar.
  final ScaffoldMessengerState? messenger;

  /// "Copy share code".
  final VoidCallback? onCopyShareCode;

  /// "Paste share code".
  final VoidCallback? onPasteShareCode;

  /// "Share map image" / "Save map PNG" ([mapImageRowLabel]).
  final VoidCallback? onSaveMapImage;

  /// "All floors": every floor in one image.
  final VoidCallback? onSaveAllFloors;

  /// "Grid size…" (a custom map).
  final VoidCallback? onGridSize;

  /// "Add room": a 3 × 3 room at the first free spot, without a drag.
  final VoidCallback? onAddRoom;

  /// "Renumber rooms".
  final VoidCallback? onRenumber;

  /// "House rules".
  final VoidCallback? onHouseRules;

  /// "All dungeons": back to the landing screen's list.
  final VoidCallback? onAllDungeons;

  /// Key of the "All dungeons" row.
  static const allDungeonsKey = ValueKey('more-all-dungeons');

  /// Key of the "All floors" image row.
  static const allFloorsKey = ValueKey('more-save-all-floors');

  /// Key of the "Grid size…" row.
  static const gridSizeKey = ValueKey('more-grid-size');

  /// Key of the "Add room" row.
  static const addRoomKey = ValueKey('more-add-room');

  /// Key of the "Renumber rooms" row.
  static const renumberKey = ValueKey('more-renumber');

  /// Closes the sheet, then runs [action].
  Future<void> _closeThen(BuildContext context, VoidCallback action) async {
    await Navigator.of(context).maybePop();
    action();
  }

  Future<void> _copySeed(BuildContext context) async {
    final navigator = Navigator.of(context);
    await Clipboard.setData(
        ClipboardData(text: formatSeed(session.params.seed)));
    navigator.maybePop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Seed copied')));
  }

  @override
  Widget build(BuildContext context) {
    return DelveSheetSurface(
      routeName: 'More actions',
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final seed = formatSeed(session.params.seed);
          final floors = session.dungeon.floors.length;
          final floor = session.floorIndex.clamp(0, floors - 1) + 1;
          // Scrolls when a landscape phone is too short for every row.
          return SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MenuRow(
                key: const ValueKey('more-copy-seed'),
                leading: const DelveIcon(DelveIcons.copy, size: 20),
                label: 'Copy seed',
                semanticLabel: SeedChip.semanticLabelFor(session.params.seed),
                trailing: Text(seed,
                    style: DelveText.mono(13, color: DelveColors.muted)),
                onTap: () => _copySeed(context),
              ),
              if (onCopyShareCode != null)
                _MenuRow(
                  key: const ValueKey('more-copy-share-code'),
                  leading: const DelveIcon(DelveIcons.copy, size: 20),
                  label: 'Copy share code',
                  onTap: () => _closeThen(context, onCopyShareCode!),
                ),
              if (onPasteShareCode != null)
                _MenuRow(
                  key: const ValueKey('more-paste-share-code'),
                  label: 'Paste share code',
                  onTap: () => _closeThen(context, onPasteShareCode!),
                ),
              if (onSaveMapImage != null)
                _MenuRow(
                  key: const ValueKey('more-save-map'),
                  leading: const DelveIcon(DelveIcons.export, size: 20),
                  label: mapImageRowLabel(),
                  semanticLabel:
                      floors > 1 ? '${mapImageRowLabel()}, floor $floor' : null,
                  trailing: floors > 1
                      ? Text('Floor $floor',
                          style: DelveText.mono(13, color: DelveColors.muted))
                      : null,
                  onTap: () => _closeThen(context, onSaveMapImage!),
                ),
              if (onSaveAllFloors != null)
                _MenuRow(
                  key: allFloorsKey,
                  label: 'All floors',
                  semanticLabel: '${mapImageRowLabel()}, all floors',
                  trailing: Text('$floors floors',
                      style: DelveText.mono(13, color: DelveColors.muted)),
                  onTap: () => _closeThen(context, onSaveAllFloors!),
                ),
              if (onGridSize != null)
                _MenuRow(
                  key: gridSizeKey,
                  label: 'Grid size…',
                  semanticLabel: 'Grid size',
                  trailing: Text(
                      '${session.params.gridWidth} × '
                      '${session.params.gridHeight}',
                      style: DelveText.mono(13, color: DelveColors.muted)),
                  onTap: () => _closeThen(context, onGridSize!),
                ),
              if (onAddRoom != null)
                _MenuRow(
                  key: addRoomKey,
                  leading: const DelveIcon(DelveIcons.plus, size: 20),
                  label: 'Add room',
                  semanticLabel: floors > 1 ? 'Add room, floor $floor' : null,
                  onTap: () => _closeThen(context, onAddRoom!),
                ),
              if (onRenumber != null)
                _MenuRow(
                  key: renumberKey,
                  label: 'Renumber rooms',
                  onTap: () => _closeThen(context, onRenumber!),
                ),
              Semantics(
                container: true,
                explicitChildNodes: true,
                label: 'Map style',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: ExcludeSemantics(
                            child: Text('Map style', style: _rowLabel())),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final p in MapPalette.all)
                              DelvePill(
                                key: ValueKey('more-palette-${p.name}'),
                                label: p.name,
                                selected: session.palette == p,
                                onTap: () => session.setPalette(p),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _MenuRow(
                key: const ValueKey('more-coordinates'),
                label: 'Show coordinates',
                toggled: session.phoneCoordinates,
                trailing: DelveSwitchTrack(value: session.phoneCoordinates),
                onTap: () =>
                    session.setPhoneCoordinates(!session.phoneCoordinates),
              ),
              if (onHouseRules != null)
                _MenuRow(
                  key: const ValueKey('more-house-rules'),
                  label: 'House rules',
                  trailing: const DelveIcon(DelveIcons.chevronRight,
                      size: 18, color: DelveColors.muted),
                  onTap: () => _closeThen(context, onHouseRules!),
                ),
              if (onAllDungeons != null)
                _MenuRow(
                  key: allDungeonsKey,
                  leading: const DelveIcon(DelveIcons.back, size: 20),
                  label: 'All dungeons',
                  onTap: () => _closeThen(context, onAllDungeons!),
                ),
            ],
          ));
        },
      ),
    );
  }
}

/// One tappable menu row: optional 20 px [leading] icon, [label], optional
/// [trailing]. With [toggled] it reads as a switch.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.label,
    required this.onTap,
    this.leading,
    this.trailing,
    this.semanticLabel,
    this.toggled,
  });

  final String label;
  final VoidCallback onTap;
  final Widget? leading;
  final Widget? trailing;
  final String? semanticLabel;
  final bool? toggled;

  @override
  Widget build(BuildContext context) => DelveTapTarget(
        onTap: onTap,
        button: toggled == null,
        toggled: toggled,
        semanticLabel: semanticLabel ?? label,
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
              IconTheme(
                data: const IconThemeData(
                    color: DelveColors.onSurfaceSoft, size: 20),
                child: SizedBox(width: 20, child: leading),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: _rowLabel())),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                trailing!,
              ],
            ],
          ),
        ),
      );
}
