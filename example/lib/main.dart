import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/exporter.dart';
import 'app/prefs.dart';
import 'app/session.dart';
import 'app/shell.dart';
import 'desktop/editor_screen.dart';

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
  runApp(DelveDemo(
    session: DungeonSession(rules: prefs.rules, palette: prefs.palette),
    prefs: prefs,
  ));
}

/// The demo app: one [DungeonSession] shared through [DungeonScope], themed
/// with phone or desktop density by window size. On phone-sized windows
/// ([usesPhoneLayout]: narrower than [kDesktopBreakpoint] or a phone in
/// landscape) it shows the phone flow (Phone-*.dc.html), otherwise the
/// desktop [EditorScreen] (Main.dc.html).
///
/// With [prefs], every change of the session's map style is saved there
/// (the session itself knows nothing about preferences), and the House
/// rules page (rules/house_rules_screen.dart) saves the rules there; the
/// prefs reach it through a [DelvePrefsScope]. Map images go through
/// [exporter], provided to the tree by a [MapExporterScope].
class DelveDemo extends StatefulWidget {
  /// Creates the app. Pass [session] to drive it from outside (tests, or
  /// main() with the saved palette and rules); otherwise the app makes and
  /// owns one, starting with [prefs]' palette and rules when given.
  const DelveDemo({
    super.key,
    this.session,
    this.prefs,
    this.exporter = const PlatformMapExporter(),
  });

  /// An externally owned session, or null to create one.
  final DungeonSession? session;

  /// Where the map style and house rules are saved, or null not to save
  /// them.
  final DelvePrefs? prefs;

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

  @override
  void initState() {
    super.initState();
    _savedPalette = _session.palette;
    _session.addListener(_savePalette);
  }

  void _savePalette() {
    final prefs = widget.prefs;
    final palette = _session.palette;
    if (prefs == null || palette == _savedPalette) return;
    _savedPalette = palette;
    prefs.setPalette(palette);
  }

  @override
  void dispose() {
    _session.removeListener(_savePalette);
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DungeonScope(
        session: _session,
        child: DelvePrefsScope(
          prefs: widget.prefs,
          child: MapExporterScope(
            exporter: widget.exporter,
            child: MaterialApp(
              title: 'Delve',
              debugShowCheckedModeBanner: false,
              theme: delveTheme(),
              builder: (context, child) {
                final phone = usesPhoneLayout(MediaQuery.sizeOf(context));
                return Theme(
                  data: delveTheme(
                      density:
                          phone ? DelveDensity.phone : DelveDensity.desktop),
                  child: child!,
                );
              },
              home: DelveShell(desktop: (_) => const EditorScreen()),
            ),
          ),
        ),
      );
}
