import 'dart:convert';
import 'dart:ui' as ui;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'exporter.dart';
import 'library.dart';
import 'prefs.dart';
import 'session.dart';

// The Export / share-code actions shared by the desktop Export menu and the
// phone More menu. Each takes the context to show its SnackBar (and, for
// paste, the rules dialog) from; pass a context that stays mounted while
// the action runs (the screen, not a menu that is closing). Both menus
// paste through [pasteShareCodeInDungeon], which opens a pasted dungeon as
// a new saved entry when the app has a [DungeonLibrary] and loads it into
// the open dungeon otherwise.

/// SnackBar after [copyShareCode].
const kShareCodeCopied = 'Share code copied';

/// SnackBar after [copyShareCode] of a hand-edited or blank map, whose
/// code carries the map.
const kShareCodeCopiedWithMap = 'Share code copied · includes your map edits';

/// SnackBar after a successful [pasteShareCode].
const kDungeonLoaded = 'Dungeon loaded';

/// SnackBar when the clipboard holds neither a share code nor a seed.
const kNotAShareCode = "That isn't a Delve share code or seed.";

/// SnackBar after [saveMapPng] wrote a file.
const kMapSaved = 'Map saved';

/// SnackBar after [saveMapPng] handed the image to the share sheet.
const kMapShared = 'Map shared';

/// SnackBar when [saveMapPng] failed.
const kMapSaveFailed = "Couldn't save the map";

/// Title of the dialog [pasteShareCode] shows when the code's house rules
/// differ from the session's.
const kRulesDialogTitle = 'This code uses different house rules';

/// Body of that dialog.
const kRulesDialogBody = 'Use its rules to get the exact same dungeon, or '
    'keep yours and get one built from the same settings.';

/// Body of that dialog for a code that carries a map.
const kRulesDialogBodyMap = 'The map comes with its own house rules. Keep '
    'yours to see your loot on their map, or use theirs.';

/// What [pasteShareCode] did.
enum PasteOutcome {
  /// A share code or seed was applied.
  loaded,

  /// The rules dialog was dismissed; nothing changed.
  cancelled,

  /// The clipboard held no share code or seed; nothing changed.
  invalid,
}

void _snack(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Whether [a] and [b] are the same house rules (compared by their JSON,
/// which is what a share code carries).
bool sameHouseRules(HouseRules a, HouseRules b) =>
    identical(a, b) || jsonEncode(a.toJson()) == jsonEncode(b.toJson());

/// The session's share code: [ShareCode.encode] of its parameters, house
/// rules and, for a hand-edited or blank map, its floors (and whether it
/// started blank).
String sessionShareCode(DungeonSession session) =>
    ShareCode.encode(session.params, session.rules,
        floors: session.custom ? session.dungeon.floors : null,
        blank: session.custom && session.blankOrigin);

/// Copies the session's share code ([sessionShareCode]) and shows
/// [kShareCodeCopied] ([kShareCodeCopiedWithMap] when it carries the map).
Future<void> copyShareCode(BuildContext context, DungeonSession session) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final custom = session.custom;
  await Clipboard.setData(ClipboardData(text: sessionShareCode(session)));
  _snack(messenger, custom ? kShareCodeCopiedWithMap : kShareCodeCopied);
}

/// Reads the clipboard and loads what it holds:
///
/// * a share code with the session's rules: its parameters (and map, if
///   it carries one), as one undo step ([DungeonSession.loadShared]);
/// * a share code with other rules: asks first ([showRulesDialog]). "Use
///   its rules" switches to them and loads the parameters (the exact same
///   dungeon); "Keep mine" loads the parameters under the current rules
///   (a carried map is kept, with its loot rebuilt under those rules);
///   dismissing the dialog changes nothing;
/// * a bare seed: the current settings with that seed (loot nonce 0);
/// * anything else: [kNotAShareCode], nothing changes.
///
/// Shows [kDungeonLoaded] when something was loaded. This is the paste of
/// the app without a [DungeonLibrary]; with one, the menus use
/// [openSharedFromClipboard] instead ([pasteShareCodeInDungeon]).
Future<PasteOutcome> pasteShareCode(
    BuildContext context, DungeonSession session) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  ClipboardData? data;
  try {
    data = await Clipboard.getData(Clipboard.kTextPlain);
  } catch (e) {
    // No clipboard access (or a malformed reply): treat it as empty.
    debugPrint('Clipboard read failed: $e');
    data = null;
  }
  final parsed = ShareCode.parse(data?.text ?? '');
  switch (parsed) {
    case null:
      _snack(messenger, kNotAShareCode);
      return PasteOutcome.invalid;
    case BareSeed(:final seed):
      session.loadShared(session.params.copyWith(seed: seed, lootNonce: 0));
    case ShareCodeContent(
        :final params,
        :final rules,
        :final floors,
        :final blank
      ):
      if (sameHouseRules(rules, session.rules)) {
        session.loadShared(params, floors: floors, blankOrigin: blank);
      } else {
        if (!context.mounted) return PasteOutcome.cancelled;
        final useTheirs =
            await showRulesDialog(context, carriesMap: floors != null);
        if (useTheirs == null) return PasteOutcome.cancelled;
        session.loadShared(params,
            rules: useTheirs ? rules : null,
            floors: floors,
            blankOrigin: blank);
      }
  }
  _snack(messenger, kDungeonLoaded);
  return PasteOutcome.loaded;
}

/// Reads the clipboard and opens what it holds as a new saved dungeon
/// ([DungeonLibrary.openShared]), never touching the dungeon that was
/// open: the landing's "Open share code", and "Paste share code" inside a
/// dungeon when the app has a library ([pasteShareCodeInDungeon]), where
/// the dungeon route stays up and shows the new entry.
///
/// [rules] are the saved house rules (`DelvePrefs.rules`), which a pasted
/// code is compared with; [settings] are the settings a bare seed is
/// paired with (default: the session's) and [palette] the new entry's map
/// style (default: the session's).
///
/// * a share code with [rules]: exactly that dungeon (its map too, if it
///   carries one);
/// * a share code with other rules: asks first ([showRulesDialog]). "Use
///   its rules" opens the exact same dungeon with its rules; "Keep mine"
///   builds its settings with [rules] (rooms clamped to their band), or,
///   for a code carrying a map, keeps that map and rebuilds its loot with
///   [rules]; dismissing the dialog opens nothing;
/// * a bare seed: [settings] with that seed (loot nonce 0) and [rules],
///   rooms clamped;
/// * anything else: [kNotAShareCode], nothing opens.
///
/// Shows [kDungeonLoaded] when a dungeon was opened. [pasteShareCode] is
/// the version without a library, which loads into the open dungeon.
Future<PasteOutcome> openSharedFromClipboard(
  BuildContext context, {
  required DungeonSession session,
  required DungeonLibrary library,
  required HouseRules rules,
  DungeonParams? settings,
  MapPalette? palette,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final parsed = ShareCode.parse(await _readClipboard());
  switch (parsed) {
    case null:
      _snack(messenger, kNotAShareCode);
      return PasteOutcome.invalid;
    case BareSeed(:final seed):
      final base =
          (settings ?? session.params).copyWith(seed: seed, lootNonce: 0);
      library.openShared(session,
          params: base.withSize(base.size, rules),
          rules: rules,
          palette: palette);
    case ShareCodeContent(
        params: final params,
        rules: final theirs,
        floors: final floors,
        blank: final blank
      ):
      var useTheirs = true;
      if (!sameHouseRules(theirs, rules)) {
        if (!context.mounted) return PasteOutcome.cancelled;
        final choice =
            await showRulesDialog(context, carriesMap: floors != null);
        if (choice == null) return PasteOutcome.cancelled;
        useTheirs = choice;
      }
      library.openShared(
        session,
        // A carried map is never clamped: its rooms are drawn.
        params: useTheirs || floors != null
            ? params
            : params.withSize(params.size, rules),
        rules: useTheirs ? theirs : rules,
        palette: palette,
        floors: floors,
        blankOrigin: blank,
      );
  }
  _snack(messenger, kDungeonLoaded);
  return PasteOutcome.loaded;
}

/// "Paste share code" from inside a dungeon (the desktop Export menu, the
/// phone More menu).
///
/// With a [DungeonLibrary] above [context] (the landing's dungeon route):
/// [openSharedFromClipboard], so the pasted dungeon becomes a new entry and
/// the open one is never overwritten. The code is compared with the saved
/// house rules (`DelvePrefs.rules`, the defaults without prefs), "Keep
/// mine" means those rules, a bare seed gets the session's settings with
/// the saved rules (rooms clamped), and the new entry is drawn in the saved
/// map style (the session's without prefs).
///
/// Without a library: [pasteShareCode], into the open dungeon.
Future<PasteOutcome> pasteShareCodeInDungeon(
    BuildContext context, DungeonSession session) {
  final library = DungeonLibraryScope.read(context);
  if (library == null) return pasteShareCode(context, session);
  final prefs = DelvePrefsScope.maybeOf(context);
  return openSharedFromClipboard(
    context,
    session: session,
    library: library,
    rules: prefs?.rules ?? HouseRules.defaults(),
    palette: prefs?.palette,
  );
}

/// The clipboard's text, or '' when it is empty or cannot be read.
Future<String> _readClipboard() async {
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text ?? '';
  } catch (e) {
    // No clipboard access (or a malformed reply): treat it as empty.
    debugPrint('Clipboard read failed: $e');
    return '';
  }
}

/// Asks whether to use a pasted code's house rules: true for "Use its
/// rules", false for "Keep mine", null when dismissed (barrier or Escape).
/// [carriesMap] picks the body for a code that carries a map.
Future<bool?> showRulesDialog(BuildContext context,
        {bool carriesMap = false}) =>
    showDialog<bool>(
      context: context,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close',
      builder: (context) => RulesDialog(carriesMap: carriesMap),
    );

/// The "different house rules" dialog: a #131924 r16 card with a #2E3950
/// border, Fraunces 20/700 title, 14 px #A3ADBF body and the kit's
/// outlined "Keep mine" and brass "Use its rules" buttons. Pops true for
/// "Use its rules" and false for "Keep mine". The body is
/// [kRulesDialogBodyMap] when [carriesMap], else [kRulesDialogBody].
class RulesDialog extends StatelessWidget {
  /// Creates the dialog.
  const RulesDialog({super.key, this.carriesMap = false});

  /// Whether the pasted code carries a map.
  final bool carriesMap;

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    // Scrolls when taller than the window (large text, phone landscape).
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            type: MaterialType.transparency,
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: kRulesDialogTitle,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: DelveColors.surface,
                  borderRadius: BorderRadius.circular(DelveRadii.cardLarge),
                  border: Border.all(color: DelveColors.outlineStrong),
                  boxShadow: DelveShadows.dialog,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child:
                          Text(kRulesDialogTitle, style: DelveText.display(20)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      carriesMap ? kRulesDialogBodyMap : kRulesDialogBody,
                      style: GoogleFonts.getFont('Inter',
                          fontSize: 14,
                          height: 1.45,
                          color: DelveColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        DelveOutlinedButton(
                          key: const ValueKey('rules-keep-mine'),
                          label: 'Keep mine',
                          onPressed: () => navigator.pop(false),
                        ),
                        DelvePrimaryButton(
                          key: const ValueKey('rules-use-theirs'),
                          autofocus: true,
                          label: 'Use its rules',
                          compact: true,
                          onPressed: () => navigator.pop(true),
                        ),
                      ],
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
}

/// [name] as a file name: only letters, digits, spaces and hyphens, runs
/// of spaces collapsed, trimmed, [suffix] (such as "-floor-2") and ".png"
/// added. Falls back to "Delve map".
String mapFileName(String name, {String suffix = ''}) {
  final clean = name
      .replaceAll(RegExp(r'[^A-Za-z0-9 \-]'), '')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  return '${clean.isEmpty ? 'Delve map' : clean}$suffix.png';
}

/// Cell size of a saved map, in logical pixels.
const double _pngCell = 24;

/// Pixel ratio of a saved map.
const double _pngRatio = 2;

/// Height of a floor heading in [saveAllFloorsPng], in logical pixels.
const double kFloorHeadingHeight = 40;

/// The heading over floor [index] (0 is the top) in [saveAllFloorsPng]:
/// "Floor 2 · rooms 9–16", "Floor 2 · room 9" or "Floor 2 · no rooms".
String floorHeading(DungeonLayout floor, int index) =>
    'Floor ${index + 1} · ${floorRooms(floor)}';

/// [floor]'s room numbers: "rooms 9–16", "room 9" or "no rooms".
String floorRooms(DungeonLayout floor) {
  final numbers = [for (final r in floor.rooms) r.number]..sort();
  return switch (numbers.length) {
    0 => 'no rooms',
    1 => 'room ${numbers.single}',
    _ => 'rooms ${numbers.first}–${numbers.last}',
  };
}

/// Renders floor [index] of the session's dungeon as the session shows it
/// (see [saveMapPng]); the boss skull only when the final room is there.
Future<Uint8List> _renderFloor(DungeonSession session, int index) {
  final d = session.dungeon;
  final finalRoom = d.finalRoom;
  final bossHere = finalRoom != null && d.floorOf(finalRoom.number) == index;
  return renderDungeonMapPng(
    layout: d.floors[index],
    palette: session.palette,
    view: session.view,
    loot: session.view == MapView.dm ? d.loot : null,
    showBossMarker: d.params.showsBossMarker && bossHere,
    bossRoomNumber: bossHere ? finalRoom.number : null,
    roomLabel: d.roomLabel,
    cellSize: _pngCell,
    pixelRatio: _pngRatio,
  );
}

/// Hands [render]'s bytes to [exporter] as [name] and shows the outcome's
/// SnackBar.
Future<ExportOutcome> _export(
    ScaffoldMessengerState? messenger,
    MapExporter exporter,
    Future<Uint8List> Function() render,
    String name) async {
  ExportOutcome outcome;
  try {
    final bytes = await render();
    outcome = await exporter.savePng(bytes, name);
  } catch (e, stack) {
    debugPrint('Map export failed: $e\n$stack');
    outcome = ExportOutcome.failed;
  }
  switch (outcome) {
    case ExportOutcome.saved:
      _snack(messenger, kMapSaved);
    case ExportOutcome.shared:
      _snack(messenger, kMapShared);
    case ExportOutcome.failed:
      _snack(messenger, kMapSaveFailed);
    case ExportOutcome.cancelled:
      break;
  }
  return outcome;
}

/// Renders the floor on screen ([DungeonSession.floorIndex]) as the
/// session shows it (palette, view, loot markers in the DM view, room
/// labels, the boss marker when the final room is on that floor; no
/// coordinates or selection) at 24 px cells and pixel ratio 2, hands it to
/// [exporter] (default: the [MapExporterScope]'s) as "<dungeon name>.png"
/// ([mapFileName] of [DungeonSession.displayName]: a saved entry's title,
/// else the generated name; "<dungeon name>-floor-2.png" when the dungeon
/// has several floors) and shows [kMapSaved], [kMapShared] or
/// [kMapSaveFailed]; nothing on cancel.
Future<ExportOutcome> saveMapPng(BuildContext context, DungeonSession session,
    [MapExporter? exporter]) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final target = exporter ?? MapExporterScope.of(context);
  final count = session.dungeon.floors.length;
  final index = session.floorIndex.clamp(0, count - 1);
  return _export(
    messenger,
    target,
    () => _renderFloor(session, index),
    mapFileName(session.displayName,
        suffix: count > 1 ? '-floor-${index + 1}' : ''),
  );
}

/// Saves every floor in one PNG, top floor first, each under a
/// [kFloorHeadingHeight] heading ([floorHeading]) on the palette's rock
/// colour, as "<dungeon name>-all-floors.png"; otherwise as [saveMapPng].
/// The image is as wide as the widest floor and as tall as every floor
/// plus its heading, at 24 px cells and pixel ratio 2.
Future<ExportOutcome> saveAllFloorsPng(
    BuildContext context, DungeonSession session,
    [MapExporter? exporter]) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final target = exporter ?? MapExporterScope.of(context);
  return _export(messenger, target, () => renderAllFloorsPng(session),
      mapFileName(session.displayName, suffix: '-all-floors'));
}

/// The PNG [saveAllFloorsPng] saves. Needs a running engine (see
/// [renderDungeonMapPng]).
Future<Uint8List> renderAllFloorsPng(DungeonSession session) async {
  final floors = session.dungeon.floors;
  final images = <ui.Image>[];
  try {
    for (var i = 0; i < floors.length; i++) {
      final codec =
          await ui.instantiateImageCodec(await _renderFloor(session, i));
      try {
        images.add((await codec.getNextFrame()).image);
      } finally {
        codec.dispose();
      }
    }
    const heading = kFloorHeadingHeight * _pngRatio;
    var width = 0;
    var height = 0.0;
    for (final image in images) {
      if (image.width > width) width = image.width;
      height += heading + image.height;
    }
    final recorder = ui.PictureRecorder();
    final bounds = Rect.fromLTWH(0, 0, width.toDouble(), height);
    final canvas = Canvas(recorder, bounds)
      ..drawRect(bounds, Paint()..color = session.palette.rock);
    var y = 0.0;
    for (var i = 0; i < images.length; i++) {
      final text = TextPainter(
        text: TextSpan(
          text: floorHeading(floors[i], i),
          style: GoogleFonts.getFont('Inter',
              fontSize: 16 * _pngRatio,
              fontWeight: FontWeight.w600,
              color: session.palette.paper),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: width - 24 * _pngRatio);
      text.paint(
          canvas, Offset(12 * _pngRatio, y + (heading - text.height) / 2));
      text.dispose();
      y += heading;
      canvas.drawImage(images[i], Offset(0, y), Paint());
      y += images[i].height;
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height.round());
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('The engine could not encode the map as PNG');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
      picture.dispose();
    }
  } finally {
    for (final image in images) {
      image.dispose();
    }
  }
}
