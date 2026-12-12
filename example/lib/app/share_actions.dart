import 'dart:convert';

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

/// Copies the session's share code ([ShareCode.encode] of its parameters
/// and house rules) and shows [kShareCodeCopied].
Future<void> copyShareCode(BuildContext context, DungeonSession session) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(
      ClipboardData(text: ShareCode.encode(session.params, session.rules)));
  _snack(messenger, kShareCodeCopied);
}

/// Reads the clipboard and loads what it holds:
///
/// * a share code with the session's rules: its parameters, as one undo
///   step ([DungeonSession.loadShared]);
/// * a share code with other rules: asks first ([showRulesDialog]). "Use
///   its rules" switches to them and loads the parameters (the exact same
///   dungeon); "Keep mine" loads the parameters under the current rules;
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
    case ShareCodeContent(:final params, :final rules):
      if (sameHouseRules(rules, session.rules)) {
        session.loadShared(params);
      } else {
        if (!context.mounted) return PasteOutcome.cancelled;
        final useTheirs = await showRulesDialog(context);
        if (useTheirs == null) return PasteOutcome.cancelled;
        session.loadShared(params, rules: useTheirs ? rules : null);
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
/// * a share code with [rules]: exactly that dungeon;
/// * a share code with other rules: asks first ([showRulesDialog]). "Use
///   its rules" opens the exact same dungeon with its rules; "Keep mine"
///   builds its settings with [rules] (rooms clamped to their band);
///   dismissing the dialog opens nothing;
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
    case ShareCodeContent(params: final params, rules: final theirs):
      var useTheirs = true;
      if (!sameHouseRules(theirs, rules)) {
        if (!context.mounted) return PasteOutcome.cancelled;
        final choice = await showRulesDialog(context);
        if (choice == null) return PasteOutcome.cancelled;
        useTheirs = choice;
      }
      library.openShared(
        session,
        params: useTheirs ? params : params.withSize(params.size, rules),
        rules: useTheirs ? theirs : rules,
        palette: palette,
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
Future<bool?> showRulesDialog(BuildContext context) => showDialog<bool>(
      context: context,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close',
      builder: (context) => const RulesDialog(),
    );

/// The "different house rules" dialog: a #131924 r16 card with a #2E3950
/// border, Fraunces 20/700 title, 14 px #A3ADBF body and the kit's
/// outlined "Keep mine" and brass "Use its rules" buttons. Pops true for
/// "Use its rules" and false for "Keep mine".
class RulesDialog extends StatelessWidget {
  /// Creates the dialog.
  const RulesDialog({super.key});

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
                      kRulesDialogBody,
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
/// of spaces collapsed, trimmed, ".png" added. Falls back to "Delve map".
String mapFileName(String name) {
  final clean = name
      .replaceAll(RegExp(r'[^A-Za-z0-9 \-]'), '')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  return '${clean.isEmpty ? 'Delve map' : clean}.png';
}

/// Renders the map as the session shows it (palette, view, loot markers in
/// the DM view, boss marker, room labels; no coordinates or selection) at
/// 24 px cells and pixel ratio 2, hands it to [exporter] (default: the
/// [MapExporterScope]'s) as "<dungeon name>.png" ([mapFileName] of
/// [DungeonSession.displayName]: a saved entry's title, else the generated
/// name) and shows
/// [kMapSaved], [kMapShared] or [kMapSaveFailed]; nothing on cancel.
Future<ExportOutcome> saveMapPng(BuildContext context, DungeonSession session,
    [MapExporter? exporter]) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final target = exporter ?? MapExporterScope.of(context);
  final d = session.dungeon;
  ExportOutcome outcome;
  try {
    final bytes = await renderDungeonMapPng(
      layout: d.layout,
      palette: session.palette,
      view: session.view,
      loot: session.view == MapView.dm ? d.loot : null,
      showBossMarker: d.params.showsBossMarker,
      bossRoomNumber: d.finalRoom?.number,
      roomLabel: d.roomLabel,
    );
    outcome = await target.savePng(bytes, mapFileName(session.displayName));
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
