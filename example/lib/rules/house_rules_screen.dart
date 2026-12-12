import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/library.dart';
import '../app/prefs.dart';
import '../app/session.dart';
import '../app/shell.dart';
import '../desktop/top_bar.dart';
import 'check_dungeon.dart';
import 'flex_wrap.dart';
import 'rules_cards.dart';
import 'rules_widgets.dart';

/// SnackBar after the rules are saved.
const kRulesSaved = 'Rules saved';

/// The notice shown while the session runs on rules from a share code.
const kSharedRulesNotice =
    "These rules came from a share code and aren't saved.";

/// The notice shown, with a [DungeonLibrary], inside a saved dungeon built
/// with rules other than the saved ones (Landing-Details.dc.html).
const kKeptRulesNotice = 'This dungeon keeps the rules it was made with. '
    'Changes here apply to new dungeons.';

/// Title of the dialog shown when leaving with unsaved edits.
const kDiscardTitle = 'Discard your changes?';

/// Body of that dialog.
const kDiscardBody = "Your edits to the house rules haven't been saved.";

/// Opens the [HouseRulesScreen] on the root navigator, so it covers the
/// whole app (desktop editor or phone flow) and follows the window across
/// the phone / desktop breakpoint. [onGenerated] runs after "Generate with
/// these rules" has closed the page (with a [DungeonLibrary], the new
/// dungeon is then already the open entry).
Future<void> openHouseRules(BuildContext context,
        {VoidCallback? onGenerated}) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: HouseRulesScreen.routeName),
      builder: (_) => HouseRulesScreen(onGenerated: onGenerated),
    ));

/// The House rules page (Rules.dc.html, the 1440x1600 artboard).
///
/// Edits a draft copy of the rules; nothing changes until Save rules,
/// which validates the draft ([HouseRules.validate]) and saves it. Reset to
/// defaults only resets the draft. Save is disabled while the draft is
/// invalid (the problems show in a danger callout under the header) or
/// there is nothing to save. "Generate with these rules" (the Check a
/// dungeon panel) saves, then rolls a new dungeon from the checked setup.
/// What the rules apply to depends on whether the app saves dungeons:
///
/// * without a [DungeonLibrary] (one dungeon, no landing screen): the
///   draft starts from the session's rules. Save switches the session to
///   the draft ([DungeonSession.setRules]: the same seed, rebuilt) and
///   saves it to the [DelvePrefsScope]'s prefs. "Generate with these
///   rules" regenerates the session in place. When the session's rules
///   differ from the saved ones (a pasted share code brought them), a
///   notice offers "Save them" and "Use my saved rules";
/// * with a [DungeonLibrary] ([DungeonLibraryScope]): house rules apply to
///   new dungeons only. The draft starts from the saved rules
///   (`DelvePrefs.rules`) and Save writes the prefs only, never the
///   session, so the open entry keeps the rules snapshot it was made with.
///   The exception is a new dungeon still being set up (the phone New
///   dungeon form, not started and not yet an entry): Save switches it to
///   the draft too, as it will be the first dungeon made with them.
///   Inside an entry whose rules differ from the saved ones, an
///   informational notice says so ([kKeptRulesNotice]; none from the
///   landing, where no entry is open). "Generate with these rules" opens
///   the new dungeon as a new entry ([DungeonLibrary.openShared], in the
///   saved map style), leaving the one that was open untouched; inside the
///   dungeon route the route stays and shows it, and from the landing
///   [onGenerated] pushes the route.
///
/// Layout, from the artboard's inline styles:
///
/// * window not phone-sized ([usesPhoneLayout] false): the [RulesTopBar]
///   (lines 27-37); otherwise a 56 px phone header with Back and the title,
///   and Reset / Save in a sticky footer like the New dungeon form's;
/// * a scrolling body, at most 1320 wide and centred, padding 28 32 40
///   (16 on phones), gap 22 (line 38);
/// * the header block (lines 39-47): Fraunces 32/1.1 title and the 14/1.5
///   #A3ADBF description (max 680), Reset to defaults and Save rules at
///   the end, wrapping underneath when narrow;
/// * the cards area (`flex: 999 1 640px`) beside the "Check a dungeon"
///   aside (`flex: 1 1 320px`), wrapping as CSS does (line 49): the aside
///   sits to the right from 980 px of content width, below otherwise; the
///   cards pair up (`flex: 1 1 380px`) from 780 px and the Item pools card
///   spans the area.
///
/// Leaving with unsaved edits (Dungeons tab, Back, system back) asks first
/// ("Discard your changes?").
class HouseRulesScreen extends StatefulWidget {
  /// The page; [onGenerated] runs after "Generate with these rules".
  const HouseRulesScreen({super.key, this.onGenerated});

  /// Called after "Generate with these rules" has saved, generated and
  /// closed the page (the phone flow shows the map).
  final VoidCallback? onGenerated;

  /// Route name used by [openHouseRules].
  static const routeName = '/house-rules';

  /// Key of the scrolling body.
  static const bodyKey = ValueKey('rules-body');

  /// Key of the validation callout.
  static const problemsKey = ValueKey('rules-problems');

  /// Key of the share-code notice.
  static const sharedNoticeKey = ValueKey('rules-shared-notice');

  /// Key of the notice that an entry keeps its own rules ([kKeptRulesNotice]).
  static const keptRulesNoticeKey = ValueKey('rules-kept-notice');

  /// Key of the phone footer.
  static const footerKey = ValueKey('rules-footer');

  @override
  State<HouseRulesScreen> createState() => _HouseRulesScreenState();
}

class _HouseRulesScreenState extends State<HouseRulesScreen> {
  late DungeonSession _session = DungeonScope.read(context);

  /// The app's saved dungeons, or null when it has none (see the class
  /// doc). It never comes or goes while the page is up.
  late final DungeonLibrary? _library = DungeonLibraryScope.read(context);

  late HouseRules _draft =
      _library != null ? (_prefs?.rules ?? _session.rules) : _session.rules;

  /// The rules in use when the draft was last in step with them: the
  /// session's (without a library) or the saved ones (with one).
  late HouseRules _base = _draft;

  /// The "Check a dungeon" setup.
  late DungeonParams _check = _session.params;

  DelvePrefs? get _prefs => DelvePrefsScope.maybeOf(context);

  /// What the draft edits: the session's rules without a library; with
  /// one, the saved rules (the last ones saved here when there are no
  /// prefs).
  HouseRules get _rulesInUse =>
      _library != null ? (_prefs?.rules ?? _base) : _session.rules;

  /// Unsaved edits: the draft differs from the rules in use.
  bool get _dirty => _draft != _rulesInUse;

  /// Without a library: whether the session's rules differ from the saved
  /// ones (the share-code notice).
  bool get _unsavedSessionRules {
    final prefs = _prefs;
    return _library == null && prefs != null && _session.rules != prefs.rules;
  }

  /// With a library: whether the session is a new dungeon still being set
  /// up (the phone New dungeon form before Generate): not started and not
  /// yet an entry. Saving rules applies to it, since it is the next new
  /// dungeon.
  bool get _settingUpNew {
    final library = _library;
    return library != null &&
        library.isEditing &&
        library.openId == null &&
        !_session.started;
  }

  /// With a library: whether an open entry runs on rules other than the
  /// saved ones (the kept-rules notice). Never from the landing, where no
  /// entry is open, nor for a new dungeon still being set up.
  bool get _entryKeepsOwnRules {
    final library = _library;
    final prefs = _prefs;
    return library != null &&
        library.isEditing &&
        !_settingUpNew &&
        prefs != null &&
        _session.rules != prefs.rules;
  }

  /// Follows the session's rules when they change under the page ("Use my
  /// saved rules"), unless the draft has edits of its own. With a library
  /// the draft never follows the session: only this page changes the
  /// saved rules.
  void _sync(DungeonSession session) {
    _session = session;
    if (_library != null || session.rules == _base) return;
    if (_draft == _base) _draft = session.rules;
    _base = session.rules;
  }

  void _edit(HouseRules next) {
    if (next == _draft) return;
    setState(() => _draft = next);
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Save rules: validate, switch the session (without a library, or for
  /// a new dungeon still being set up), persist. Returns false (changing nothing) when the draft is invalid.
  /// [announce] shows "Rules saved" (not when leaving the page right
  /// after).
  Future<bool> _save({bool announce = true}) async {
    final draft = _draft;
    if (draft.validate().isNotEmpty) return false;
    if (_library != null) {
      // New dungeons only: the open entry keeps its own rules, but a new
      // dungeon still being set up (the phone form) takes them, so its
      // draft re-fits and Generate builds with them.
      _base = draft;
      if (_settingUpNew && draft != _session.rules) _session.setRules(draft);
    } else if (draft != _session.rules) {
      _base = draft;
      _session.setRules(draft);
    }
    await _prefs?.setRules(draft);
    if (!mounted) return true;
    setState(() {});
    if (announce) _snack(kRulesSaved);
    return true;
  }

  /// "Save them": keeps the share code's rules as the saved ones.
  Future<void> _saveSessionRules() async {
    await _prefs?.setRules(_session.rules);
    if (!mounted) return;
    setState(() {});
    _snack(kRulesSaved);
  }

  /// "Use my saved rules": back to the saved rules.
  void _useSavedRules() {
    final prefs = _prefs;
    if (prefs != null) _session.setRules(prefs.rules);
  }

  void _reset() => _edit(HouseRules.defaults());

  /// The setup "Check a dungeon" runs: its rooms pulled into the draft's
  /// band for its size, as the generator would get them.
  DungeonParams get _checkParams {
    final band = _draft.sizes[_check.size];
    if (band == null) return _check;
    return _check.copyWith(rooms: band.clampRooms(_check.rooms));
  }

  /// "Generate with these rules": saves, rolls a new dungeon with the
  /// checked setup, leaves the page and calls [HouseRulesScreen.onGenerated].
  ///
  /// Without a library the session regenerates in place. With one the new
  /// dungeon (a fresh seed, built with the rules just saved, in the saved
  /// map style) becomes a new entry with a one-step history, and the entry
  /// that was open is saved first and left as it was.
  Future<void> _generate() async {
    final draft = _draft;
    if (!await _save(announce: false) || !mounted) return;
    final library = _library;
    if (library != null) {
      library.openShared(
        _session,
        params: _checkParams.copyWith(
            seed: DungeonGenerator.randomSeed(), lootNonce: 0),
        rules: draft,
        palette: _prefs?.palette,
      );
    } else {
      _session.generate(_checkParams);
    }
    Navigator.of(context).pop();
    widget.onGenerated?.call();
  }

  /// Dungeons tab and Back: leave, asking first when there are edits.
  void _leave() => Navigator.of(context).maybePop();

  Future<void> _confirmLeave() async {
    final discard = await showDiscardChangesDialog(context);
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    _sync(DungeonScope.of(context));
    final problems = _draft.validate();
    final valid = problems.isEmpty;
    final prefs = _prefs;
    final canSave =
        valid && (_dirty || (prefs != null && _draft != prefs.rules));
    // The page fills the window, so this is the shell's own test.
    final phone = usesPhoneLayout(MediaQuery.sizeOf(context));
    final body = _body(
      phone: phone,
      problems: problems,
      canSave: canSave,
      canGenerate: valid,
    );

    return PopScope<Object?>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmLeave();
        } else {
          // The messenger is the app's: a "Rules saved" note would
          // otherwise sit over the next page's buttons.
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
        }
      },
      // Tab order: the top bar (phone header), then the page from the
      // top down, then the phone footer, wherever the body is scrolled.
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Scaffold(
          backgroundColor: DelveColors.background,
          // The footer as the bottom bar, so SnackBars float above it.
          bottomNavigationBar: phone
              ? _ordered(
                  3,
                  _PhoneFooter(
                    key: HouseRulesScreen.footerKey,
                    onReset: _reset,
                    onSave: canSave ? _save : null,
                  ))
              : null,
          body: phone
              ? SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ordered(1, _PhoneHeader(onBack: _leave)),
                      Expanded(child: _ordered(2, body)),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ordered(1, RulesTopBar(onDungeons: _leave)),
                    Expanded(child: _ordered(2, body)),
                  ],
                ),
        ),
      ),
    );
  }

  /// A focus traversal group visited [order]th.
  static Widget _ordered(double order, Widget child) => FocusTraversalOrder(
        order: NumericFocusOrder(order),
        child: FocusTraversalGroup(child: child),
      );

  Widget _body({
    required bool phone,
    required List<String> problems,
    required bool canSave,
    required bool canGenerate,
  }) {
    final children = <Widget>[
      _PageHeader(
        phone: phone,
        onReset: _reset,
        onSave: canSave ? _save : null,
      ),
      if (_entryKeepsOwnRules)
        const RulesNotice(
          key: HouseRulesScreen.keptRulesNoticeKey,
          message: kKeptRulesNotice,
        ),
      if (_unsavedSessionRules)
        RulesNotice(
          key: HouseRulesScreen.sharedNoticeKey,
          message: kSharedRulesNotice,
          actions: [
            ('Save them', _saveSessionRules),
            ('Use my saved rules', _useSavedRules),
          ],
        ),
      if (problems.isNotEmpty)
        Semantics(
          liveRegion: true,
          child: DangerCallout(
            key: HouseRulesScreen.problemsKey,
            message: problems.join('\n'),
          ),
        ),
      CssFlexWrap(
        stretch: false,
        children: [
          FlexWrapItem(
            basis: 640,
            grow: 999,
            child: FocusTraversalGroup(
                child: CssFlexWrap(
              children: rulesCards(
                rules: _draft,
                onChanged: _edit,
                example: _session.params,
              ),
            )),
          ),
          FlexWrapItem(
            basis: 320,
            child: FocusTraversalGroup(
              child: CheckDungeonPanel(
                rules: _draft,
                params: _checkParams,
                onChanged: (p) => setState(() => _check = p),
                onGenerate: canGenerate ? _generate : null,
              ),
            ),
          ),
        ],
      ),
    ];
    return SingleChildScrollView(
      key: HouseRulesScreen.bodyKey,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: Padding(
            padding: phone
                ? const EdgeInsets.all(16)
                : const EdgeInsets.fromLTRB(32, 28, 32, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Each block is its own focus group, so Tab finishes one
                // before the next.
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: 22),
                  FocusTraversalGroup(child: children[i]),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The header block (Rules.dc.html lines 39-47): a `flex-wrap` row with
/// `justify-content: space-between; align-items: flex-end; gap: 16`. The
/// title block (max 680, gap 6) holds the Fraunces 32/1.1 title and the
/// 14/1.5 #A3ADBF description; Reset to defaults and Save rules (gap 8)
/// sit at the end, or start a new line when they don't fit. On phones the
/// header bar has the title and the footer the buttons, so only the
/// description shows.
class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.phone,
    required this.onReset,
    required this.onSave,
  });

  final bool phone;
  final VoidCallback onReset;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final description = Text(
      'Every number the generator uses. Change a value and new dungeons '
      'follow it. Saved rules travel with your exports, so a shared seed '
      'rolls the same loot.',
      style: GoogleFonts.getFont('Inter',
          fontSize: 14, height: 1.5, color: DelveColors.onSurfaceVariant),
    );
    if (phone) return description;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 16,
      runSpacing: 16,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('House rules', style: DelveText.pageTitle()),
              ),
              const SizedBox(height: 6),
              description,
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DelveOutlinedButton(label: 'Reset to defaults', onPressed: onReset),
            const SizedBox(width: 8),
            DelvePrimaryButton(
                label: 'Save rules', compact: true, onPressed: onSave),
          ],
        ),
      ],
    );
  }
}

/// The phone header (the New dungeon header's look, Phone-Generate.dc.html
/// lines 20-24): 56 px plus a 1 px #1D2534 rule, padding 0 6, gap 4, a
/// 44 px Back button and the 17/600 title.
class _PhoneHeader extends StatelessWidget {
  const _PhoneHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Container(
        height: 57,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DelveColors.hairline)),
        ),
        child: Row(
          children: [
            DelveIconButton(
              icon: const DelveIcon(DelveIcons.back),
              tooltip: 'Back',
              size: DelveIconButtonSize.phone,
              onPressed: onBack,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'House rules',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
          ],
        ),
      );
}

/// The phone footer (the New dungeon footer's look, Phone-Generate.dc.html
/// lines 76-85): #10151F, a 1 px #1D2534 top rule, padding 12 16 18 (plus
/// the home indicator); Reset to defaults beside a full-width Save rules,
/// both 52 px.
class _PhoneFooter extends StatelessWidget {
  const _PhoneFooter({super.key, required this.onReset, required this.onSave});

  final VoidCallback onReset;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 18 + bottom),
      decoration: const BoxDecoration(
        color: DelveColors.bar,
        border: Border(top: BorderSide(color: DelveColors.hairline)),
      ),
      // Side by side while both labels fit; at large text sizes Save rules
      // goes full width on top and Reset to defaults under it.
      child: LayoutBuilder(builder: (context, box) {
        final cta = DelveDensity.of(context).ctaHeight;
        final reset =
            DelveOutlinedButton(label: 'Reset to defaults', onPressed: onReset);
        final save = DelvePrimaryButton(label: 'Save rules', onPressed: onSave);
        final need = rulesTextWidth(context, 'Reset to defaults',
                rulesInter(13, weight: FontWeight.w600)) +
            26 +
            12 +
            rulesTextWidth(context, 'Save rules',
                rulesInter(16, weight: FontWeight.w700)) +
            42;
        if (need > box.maxWidth) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              save,
              const SizedBox(height: 8),
              ConstrainedBox(
                  constraints: BoxConstraints(minHeight: cta), child: reset),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(height: cta, child: reset),
            const SizedBox(width: 12),
            Expanded(child: save),
          ],
        );
      }),
    );
  }
}

/// Asks whether to drop unsaved edits: true for "Discard", false for "Keep
/// editing", null when dismissed (barrier or Escape; also keeps editing).
Future<bool?> showDiscardChangesDialog(BuildContext context) =>
    showDialog<bool>(
      context: context,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close',
      builder: (context) => const DiscardChangesDialog(),
    );

/// The "Discard your changes?" dialog, in the look of the share-code
/// rules dialog (app/share_actions.dart): a #131924 r16 card with a #2E3950
/// border, Fraunces 20/700 title, 14 px #A3ADBF body, the outlined
/// "Discard" and the brass (focused) "Keep editing".
class DiscardChangesDialog extends StatelessWidget {
  /// Creates the dialog.
  const DiscardChangesDialog({super.key});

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
              label: kDiscardTitle,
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
                      child: Text(kDiscardTitle, style: DelveText.display(20)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      kDiscardBody,
                      style: rulesInter(14,
                          height: 1.45, color: DelveColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        DelveOutlinedButton(
                          key: const ValueKey('rules-discard'),
                          label: 'Discard',
                          onPressed: () => navigator.pop(true),
                        ),
                        DelvePrimaryButton(
                          key: const ValueKey('rules-keep-editing'),
                          autofocus: true,
                          label: 'Keep editing',
                          compact: true,
                          onPressed: () => navigator.pop(false),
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
