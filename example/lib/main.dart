import 'dart:ui' show AppExitResponse;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/exporter.dart';
import 'app/library.dart';
import 'app/prefs.dart';
import 'app/session.dart';
import 'app/shell.dart';
import 'desktop/editor_screen.dart';
import 'landing/landing_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The fonts ship with the package (assets/google_fonts), so never go to the
  // network for them. A weight that is not bundled then logs an error naming
  // the missing file instead of quietly downloading it, and release Android
  // builds need no INTERNET permission.
  GoogleFonts.config.allowRuntimeFetching = false;
  // The saved map style and house rules. DelvePrefs.load never throws;
  // without a working store it hands back the defaults.
  final prefs = await DelvePrefs.load();
  // The saved dungeons, in the same store. DungeonLibrary.load never
  // throws either; without a working store the list starts empty.
  final library = await DungeonLibrary.load(store: prefs.store);
  runApp(DelveDemo(
    session: DungeonSession(rules: prefs.rules, palette: prefs.palette),
    prefs: prefs,
    library: library,
  ));
}

/// The demo app: one [DungeonSession] shared through [DungeonScope], themed
/// with phone or desktop density by window size.
///
/// With a [library] (the real app, see main()), it opens on the
/// [LandingScreen] (Landing.dc.html, Phone-Landing.dc.html): New dungeon,
/// Open share code and the saved dungeons. Opening one pushes the dungeon
/// route, a [DelveShell] over the landing, and the library autosaves it.
/// The library reaches the tree through a [DungeonLibraryScope]; pending
/// saves are flushed when the app is paused, hidden, about to close or
/// disposed.
///
/// Without one (most widget tests, the editor goldens and the integration test's full UI flow), there is no
/// landing: the app opens straight on the [DelveShell], and nothing but the
/// map style and house rules is saved.
///
/// Either way the shell shows, on phone-sized windows ([usesPhoneLayout]:
/// narrower than [kDesktopBreakpoint] or a phone in landscape), the phone
/// flow (Phone-*.dc.html), otherwise the desktop [EditorScreen]
/// (Main.dc.html).
///
/// With [prefs], every change of the session's map style is saved there
/// (the session itself knows nothing about preferences), except when the
/// whole dungeon is replaced ([DungeonSession.reset]: opening a saved entry
/// or starting a new one), so opening an entry never rewrites the default
/// style. The House rules page (rules/house_rules_screen.dart) saves the
/// rules there; the prefs reach it through a [DelvePrefsScope]. Map images
/// go through [exporter], provided to the tree by a [MapExporterScope].
class DelveDemo extends StatefulWidget {
  /// Creates the app. Pass [session] to drive it from outside (tests, or
  /// main() with the saved palette and rules); otherwise the app makes and
  /// owns one, starting with [prefs]' palette and rules when given. Pass
  /// [library] for the landing screen and autosave.
  const DelveDemo({
    super.key,
    this.session,
    this.prefs,
    this.library,
    this.exporter = const PlatformMapExporter(),
  });

  /// An externally owned session, or null to create one.
  final DungeonSession? session;

  /// Where the map style and house rules are saved, or null not to save
  /// them.
  final DelvePrefs? prefs;

  /// The saved dungeons, or null for no landing screen and no autosave.
  /// Owned by the caller; the app flushes it but never disposes it.
  final DungeonLibrary? library;

  /// Saves or shares map images (Export > Save map PNG).
  final MapExporter exporter;

  @override
  State<DelveDemo> createState() => _DelveDemoState();
}

class _DelveDemoState extends State<DelveDemo> {
  late final DungeonSession _session = widget.session ??
      DungeonSession(
          rules: widget.prefs?.rules,
          palette: widget.prefs?.palette ?? MapPalette.classicBlue);
  // The palette last saved (or loaded), so other session changes write
  // nothing.
  late MapPalette _savedPalette;
  // The session's resetCount when _savedPalette was last synced: a reset
  // (an entry opened or a new dungeon started) brings its own map style,
  // which is not a choice to save as the default.
  late int _resetCount;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _savedPalette = _session.palette;
    _resetCount = _session.resetCount;
    _session.addListener(_savePalette);
    if (widget.library != null) {
      // Leaving the app in any way saves the edit waiting for its
      // debounce: the OS may kill a paused app without warning.
      _lifecycle = AppLifecycleListener(
        onInactive: _flush,
        onHide: _flush,
        onPause: _flush,
        onDetach: _flush,
        onExitRequested: () async {
          await _flush();
          return AppExitResponse.exit;
        },
      );
    }
  }

  Future<void> _flush() => widget.library?.flush() ?? Future<void>.value();

  void _savePalette() {
    final palette = _session.palette;
    if (_session.resetCount != _resetCount) {
      _resetCount = _session.resetCount;
      _savedPalette = palette;
      return;
    }
    final prefs = widget.prefs;
    if (prefs == null || palette == _savedPalette) return;
    _savedPalette = palette;
    prefs.setPalette(palette);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _flush();
    _session.removeListener(_savePalette);
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final Widget app = MaterialApp(
      title: 'Delve',
      debugShowCheckedModeBanner: false,
      theme: delveTheme(),
      builder: (context, child) {
        final phone = usesPhoneLayout(MediaQuery.sizeOf(context));
        return Theme(
          data: delveTheme(
              density: phone ? DelveDensity.phone : DelveDensity.desktop),
          child: child!,
        );
      },
      home: library != null
          ? const LandingScreen()
          : DelveShell(desktop: (_) => const EditorScreen()),
    );
    return DungeonScope(
      session: _session,
      child: DelvePrefsScope(
        prefs: widget.prefs,
        child: MapExporterScope(
          exporter: widget.exporter,
          child: library == null
              ? app
              : DungeonLibraryScope(library: library, child: app),
        ),
      ),
    );
  }
}
