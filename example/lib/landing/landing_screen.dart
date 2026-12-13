import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/library.dart';
import '../app/prefs.dart';
import '../app/saved_dungeon.dart';
import '../app/session.dart';
import '../app/share_actions.dart';
import '../app/shell.dart';
import '../app/undo_snack_bar.dart';
import '../desktop/editor_screen.dart';
import '../desktop/top_bar.dart';
import '../rules/house_rules_screen.dart';
import 'dungeon_actions.dart';
import 'dungeon_card.dart';

/// The screen the app opens on when it has a [DungeonLibrary]
/// (Landing.dc.html, Landing-Empty.dc.html, Phone-Landing.dc.html,
/// Phone-Landing-Empty.dc.html): New dungeon, Open share code, House rules
/// and the saved dungeons, newest first.
///
/// Layout, by window ([usesPhoneLayout]):
///
/// * phone: the 56 px header (logo, "Delve" and the brass "House rules"
///   link), which stays put upright (it scrolls with the list in
///   landscape, where height is short), over a [CustomScrollView]: the
///   full-width brass "New dungeon" (52 tall) and outlined "Open share
///   code" (48 tall), 10 apart, then "Your dungeons" with its count and the
///   rows in one #131924 r14 list ([DungeonCard]);
/// * desktop: the [LandingTopBar] over a scroll view at most 1320 wide,
///   centred, padding 28 32 40: the heading block ("Your dungeons" in
///   Fraunces 32 with the count in Mono 13, and a line of Inter 14/1.5),
///   22 px, then a grid of cards, as CSS `repeat(auto-fill,
///   minmax(300px, 1fr))` with 20 px gaps, whose card height scales with the
///   text size ([DungeonCard.cardExtent]);
/// * with nothing saved, the heading block (desktop) or the buttons
///   (phone) are followed by [emptyText] instead.
///
/// Nothing has a fixed height that text could overflow.
///
/// The dungeon route. New dungeon, a card, Open share code and House rules
/// > "Generate with these rules" each set up the shared [DungeonSession]
/// through the library, then push a root-navigator route named
/// [dungeonRouteName] holding a [DelveShell] whose ways back (the phone
/// form's Close, the More menu's "All dungeons", the desktop Dungeons tab)
/// pop every route above this screen. The route also shows "DM notes
/// cleared · Undo" when a new map in place drops notes
/// ([UndoNotesSnackBar]). While the route is up this screen
/// ignores its own taps, so a double tap cannot push it twice.
///
/// When the route is popped (the push completes as the pop starts), the
/// library is closed at once: the entry is saved and autosave stops. The
/// session is left as it was, so the page sliding away keeps showing its
/// own dungeon; it is reset lazily, by the next New, Open or House rules
/// action.
///
/// * New dungeon on a phone: the last settings (clamped to the saved house
///   rules), the saved rules and map style, not started. The phone flow
///   opens on its form, and nothing is saved until Generate (or a note).
/// * New dungeon on desktop: the same with a fresh random seed, started,
///   so the entry exists at once; the editor's settings panel is the form.
/// * A card: the entry exactly as saved ([DungeonLibrary.open]), on the
///   map (phone) or in the editor.
/// * Open share code: [openSharedFromClipboard], as a new entry.
/// * House rules: the rules page over this screen, from a session reset to
///   the saved rules. "Generate with these rules" saves the rules, makes
///   the new dungeon a new entry ([DungeonLibrary.openShared]) and closes
///   the page; this screen then pushes the route to show it.
///
/// Reads the library from [DungeonLibraryScope], the session from
/// [DungeonScope] and the saved rules and map style from [DelvePrefsScope]
/// (the defaults without prefs).
class LandingScreen extends StatefulWidget {
  /// The landing screen.
  const LandingScreen({super.key});

  /// Route name of the dungeon route.
  static const dungeonRouteName = '/dungeon';

  /// Key of the scroll view.
  static const scrollKey = ValueKey('landing-scroll');

  /// Key of the phone "New dungeon" button (desktop:
  /// [LandingTopBar.newDungeonKey]).
  static const newDungeonKey = ValueKey('landing-new-dungeon');

  /// Key of the phone "Open share code" button (desktop:
  /// [LandingTopBar.openShareCodeKey]).
  static const openShareCodeKey = ValueKey('landing-open-share-code');

  /// Key of the phone "House rules" link.
  static const houseRulesKey = ValueKey('landing-house-rules');

  /// Shown when nothing is saved (Landing-Empty, Phone-Landing-Empty).
  static const emptyText =
      'No saved dungeons yet. Each new dungeon is saved here as you work.';

  /// The desktop heading's line when something is saved.
  static const savedText =
      'Saved as you work. Open one to pick up where you left off.';

  /// "6 saved".
  static String countLabel(int n) => '$n saved';

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  /// True from the moment an action starts opening the dungeon route until
  /// the route has been popped; taps on this screen do nothing meanwhile.
  bool _dungeonOpen = false;

  DungeonLibrary get _library => DungeonLibraryScope.read(context)!;
  DungeonSession get _session => DungeonScope.read(context);
  DelvePrefs? get _prefs => DelvePrefsScope.maybeOf(context);

  /// The saved house rules: what new dungeons are built with.
  HouseRules get _rules => _prefs?.rules ?? HouseRules.defaults();

  /// The saved map style: what new dungeons are drawn in.
  MapPalette get _palette => _prefs?.palette ?? MapPalette.classicBlue;

  /// The session's settings (the last dungeon's) with the rooms clamped to
  /// the saved rules' band.
  DungeonParams get _lastSettings {
    final p = _session.params;
    return p.withSize(p.size, _rules);
  }

  bool get _phone => usesPhoneLayout(MediaQuery.sizeOf(context));

  // ---- Actions ----

  void _newDungeon() {
    if (_dungeonOpen) return;
    final params = _lastSettings;
    if (_phone) {
      // The form: nothing is saved until Generate or a note.
      _library.startNew(_session,
          params: params, rules: _rules, palette: _palette, started: false);
    } else {
      _library.startNew(_session,
          params: params.copyWith(
              seed: DungeonGenerator.randomSeed(), lootNonce: 0),
          rules: _rules,
          palette: _palette);
    }
    _pushDungeon();
  }

  /// Blank map (Floors-Details.dc.html): a new entry on an empty grid with
  /// the last settings' grid and floors, opened in the editor. A fresh
  /// seed gives it its own generated name.
  void _blankMap() {
    if (_dungeonOpen) return;
    _library.startBlank(_session,
        params: _lastSettings.copyWith(
            seed: DungeonGenerator.randomSeed(), lootNonce: 0),
        rules: _rules,
        palette: _palette);
    _pushDungeon();
  }

  void _open(SavedDungeon entry) {
    if (_dungeonOpen) return;
    _library.open(entry, _session);
    _pushDungeon();
  }

  Future<void> _openShareCode() async {
    if (_dungeonOpen) return;
    // Busy while the clipboard is read and the rules dialog is up.
    _dungeonOpen = true;
    final outcome = await openSharedFromClipboard(
      context,
      session: _session,
      library: _library,
      rules: _rules,
      settings: _lastSettings,
      palette: _palette,
    );
    if (!mounted) return;
    if (outcome == PasteOutcome.loaded) {
      _pushDungeon();
    } else {
      _dungeonOpen = false;
    }
  }

  void _houseRules() {
    if (_dungeonOpen) return;
    _library.prepareSession(_session,
        params: _lastSettings, rules: _rules, palette: _palette);
    // "Generate with these rules" has already made the new entry
    // (DungeonLibrary.openShared, one history step, autosaving): show it.
    openHouseRules(context, onGenerated: () {
      if (!mounted || _dungeonOpen) return;
      _pushDungeon();
    });
  }

  Future<void> _runAction(SavedDungeon entry, DungeonAction action) async {
    if (_dungeonOpen) return;
    final library = _library;
    switch (action) {
      case DungeonAction.rename:
        final title = await showRenameDialog(context, name: entry.displayName);
        if (title != null) library.rename(entry.id, title);
      case DungeonAction.duplicate:
        final copy = library.duplicate(entry.id);
        if (copy != null && mounted) {
          delveAnnounce(context, 'Duplicated as ${copy.displayName}');
        }
      case DungeonAction.delete:
        final sure = await showDeleteDialog(context, name: entry.displayName);
        if (sure == true && library.delete(entry.id) && mounted) {
          delveAnnounce(context, 'Deleted ${entry.displayName}');
        }
    }
  }

  /// Pushes the dungeon route; when it is popped, closes the library.
  ///
  /// The landing stays busy until the route has finished animating out:
  /// a leaving route ignores pointers, so taps fall through to the landing
  /// while the old dungeon is still on screen, and opening another one
  /// then would repaint the outgoing page with it.
  Future<void> _pushDungeon() async {
    final library = _library;
    _dungeonOpen = true;
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: LandingScreen.dungeonRouteName),
      builder: (context) {
        // Every way back pops to this screen, past the House rules page
        // or anything else above the route. Never maybePop: the phone
        // flow's NavigatorPopHandler would take it to the form.
        void exit() => Navigator.of(context, rootNavigator: true)
            .popUntil((route) => route.isFirst);
        return UndoNotesSnackBar(
          child: DelveShell(
            desktop: (_) => EditorScreen(onDungeons: exit),
            onExit: exit,
          ),
        );
      },
    );
    await Navigator.of(context, rootNavigator: true).push(route);
    // As the pop starts: save and stop autosaving before anything else
    // can run. The session is reset lazily (see the class doc).
    library.close();
    await route.completed;
    if (mounted) _dungeonOpen = false;
  }

  // ---- Layout ----

  @override
  Widget build(BuildContext context) {
    final library = DungeonLibraryScope.maybeOf(context)!;
    final entries = library.entries;
    final phone = _phone;
    return Scaffold(
      backgroundColor: DelveColors.background,
      body: phone
          ? SafeArea(child: _phoneBody(library, entries))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LandingTopBar(
                  onHouseRules: _houseRules,
                  onOpenShareCode: _openShareCode,
                  onNewDungeon: _newDungeon,
                  onBlankMap: _blankMap,
                ),
                Expanded(child: _desktopBody(library, entries)),
              ],
            ),
    );
  }

  DungeonCard _card(DungeonLibrary library, SavedDungeon entry,
          {required bool desktop,
          bool divider = false,
          BorderRadius corners = BorderRadius.zero}) =>
      DungeonCard(
        key: ValueKey('dungeon-${entry.id}'),
        entry: entry,
        dungeon: library.preview(entry),
        now: library.now,
        desktop: desktop,
        divider: divider,
        corners: corners,
        onOpen: () => _open(entry),
        onAction: (action) => _runAction(entry, action),
      );

  static TextStyle _blurb(double height) => GoogleFonts.getFont('Inter',
      fontSize: 14, height: height, color: DelveColors.onSurfaceVariant);

  // Phone-Landing.dc.html.
  Widget _phoneBody(DungeonLibrary library, List<SavedDungeon> entries) {
    const gap = SliverToBoxAdapter(child: SizedBox(height: 10));
    // Upright, the header stays put (flex: none) and only the body under it
    // scrolls. In landscape it scrolls away with the list, so the short
    // window keeps its height for the rows.
    final pinHeader = MediaQuery.orientationOf(context) == Orientation.portrait;
    final header = _PhoneHeader(onHouseRules: _houseRules);
    final scroll = CustomScrollView(
      key: LandingScreen.scrollKey,
      slivers: [
        if (!pinHeader) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: DelvePrimaryButton(
                  key: LandingScreen.newDungeonKey,
                  label: 'New dungeon',
                  icon: const DelveIcon(DelveIcons.plus),
                  onPressed: _newDungeon,
                ),
              ),
              gap,
              SliverToBoxAdapter(
                child: DelveOutlinedButton(
                  key: LandingScreen.openShareCodeKey,
                  label: 'Open share code',
                  large: true,
                  onPressed: _openShareCode,
                ),
              ),
              if (entries.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(LandingScreen.emptyText, style: _blurb(1.45)),
                  ),
                )
              else ...[
                // margin-top 14 on top of the 10 px gap.
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 24, bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text('Your dungeons',
                                style: Theme.of(context).textTheme.titleSmall),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(LandingScreen.countLabel(entries.length),
                            style:
                                DelveText.mono(12.5, color: DelveColors.muted)),
                      ],
                    ),
                  ),
                ),
                DecoratedSliver(
                  decoration: BoxDecoration(
                    color: DelveColors.surface,
                    borderRadius: BorderRadius.circular(DelveRadii.card),
                    border: Border.all(color: DelveColors.outline),
                  ),
                  sliver: SliverPadding(
                    // Inside the 1 px border.
                    padding: const EdgeInsets.all(1),
                    sliver: SliverList.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, i) => _card(library, entries[i],
                          desktop: false,
                          divider: i > 0,
                          corners: DungeonCard.phoneCorners(i, entries.length)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    if (!pinHeader) return scroll;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, Expanded(child: scroll)],
    );
  }

  // Landing.dc.html.
  Widget _desktopBody(DungeonLibrary library, List<SavedDungeon> entries) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, box) {
      // `max-width: 1320px; margin: 0 auto; padding: 28px 32px 40px`.
      final side = (box.maxWidth - math.min(box.maxWidth, 1320)) / 2 + 32;
      return CustomScrollView(
        key: LandingScreen.scrollKey,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 28, side, 40),
            sliver: SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: _desktopHeading(entries.length),
                    ),
                  ),
                ),
                if (entries.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SizedBox(height: 22)),
                  SliverLayoutBuilder(builder: (context, constraints) {
                    const gap = 20.0;
                    final columns = math.max(
                        1,
                        ((constraints.crossAxisExtent + gap) / (300 + gap))
                            .floor());
                    return SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: gap,
                        crossAxisSpacing: gap,
                        mainAxisExtent: DungeonCard.cardExtent(scaler),
                      ),
                      itemCount: entries.length,
                      itemBuilder: (context, i) =>
                          _card(library, entries[i], desktop: true),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      );
    });
  }

  Widget _desktopHeading(int count) {
    final title = Semantics(
      header: true,
      child: Text('Your dungeons', style: DelveText.pageTitle()),
    );
    if (count == 0) {
      // Landing-Empty: no count, gap 8.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 8),
          Text(LandingScreen.emptyText, style: _blurb(1.5)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(child: title),
            const SizedBox(width: 12),
            Text(LandingScreen.countLabel(count),
                style: DelveText.mono(13, color: DelveColors.muted)),
          ],
        ),
        const SizedBox(height: 6),
        Text(LandingScreen.savedText, style: _blurb(1.5)),
      ],
    );
  }
}

/// Phone-Landing.dc.html header: 56 tall (a minimum) plus a 1 px #1D2534
/// line, padding 0 6 0 16: the 28 px mark, 10 px, "Delve" in Fraunces
/// 22/700; at the right the brass "House rules" link (44 tall, padding
/// 0 12, Inter 14/600, #F2C67D on hover).
class _PhoneHeader extends StatelessWidget {
  const _PhoneHeader({required this.onHouseRules});

  final VoidCallback onHouseRules;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 57),
        padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DelveColors.hairline)),
        ),
        child: Row(
          children: [
            const ExcludeSemantics(child: DelveIcon(DelveIcons.logo, size: 28)),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Delve',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DelveText.wordmark()),
              ),
            ),
            const SizedBox(width: 4),
            DelveTapTarget(
              key: LandingScreen.houseRulesKey,
              onTap: onHouseRules,
              link: true,
              hoverOverlay: false,
              focusRadius: DelveRadii.controlLarge,
              builder: (context, state) => Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    'House rules',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        color: state.hovered || state.pressed
                            ? DelveColors.primaryHover
                            : DelveColors.primary),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
