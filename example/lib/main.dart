import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/session.dart';
import 'app/shell.dart';
import 'desktop/editor_screen.dart';

void main() {
  // The fonts ship with the package (assets/google_fonts), so never go to the
  // network for them. A weight that is not bundled then logs an error naming
  // the missing file instead of quietly downloading it, and release Android
  // builds need no INTERNET permission.
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const DelveDemo());
}

/// The demo app: one [DungeonSession] shared through [DungeonScope], themed
/// with phone or desktop density by window size. On phone-sized windows
/// ([usesPhoneLayout]: narrower than [kDesktopBreakpoint] or a phone in
/// landscape) it shows the phone flow (Phone-*.dc.html), otherwise the
/// desktop [EditorScreen] (Main.dc.html).
class DelveDemo extends StatefulWidget {
  /// Creates the app. Pass [session] to drive it from outside (tests);
  /// otherwise the app makes and owns one.
  const DelveDemo({super.key, this.session});

  /// An externally owned session, or null to create one.
  final DungeonSession? session;

  @override
  State<DelveDemo> createState() => _DelveDemoState();
}

class _DelveDemoState extends State<DelveDemo> {
  late final DungeonSession _session = widget.session ?? DungeonSession();

  @override
  void dispose() {
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DungeonScope(
        session: _session,
        child: MaterialApp(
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
          home: DelveShell(desktop: (_) => const EditorScreen()),
        ),
      );
}
