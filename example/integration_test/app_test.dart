import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

// The package's own suites, pulled in by relative path. Each one declares
// main(), hence the prefixes.
import '../../test/layout_test.dart' as layout;
import '../../test/loot_test.dart' as loot;
import '../../test/rng_test.dart' as rng;
import '../../test/rules_test.dart' as rules;
import '../../test/support/fonts.dart';
import '../../test/theme_test.dart' as theme;
import '../test/support/app_flow.dart';

/// Runs inside the real Android and Linux builds:
///
///     flutter test integration_test -d linux
///     flutter test integration_test -d <android device id>
///
/// 1. The seed-for-seed parity suites (RNG, layout, loot, rules): the numbers
///    pinned from the JavaScript prototype must come out the same on this
///    platform's Dart runtime (AOT/JIT, 64-bit ints), not just on the host VM.
/// 2. The bundled fonts are present in this build's asset bundle.
/// 3. The same scripted UI flow as example/test/smoke_test.dart, against the
///    real window and engine, ending with the map editing flow
///    (exerciseEditing: floors, a drawn room, undo and redo, a door, the
///    DELVE2 code; on the phone the dock, Delete room and Back order).
/// 4. The landing flow: New dungeon, a DM note, back to the landing, the
///    saved entry reopened with its note, then the editing flow (on desktop
///    ending with the entry reopened with its map edits;
///    exerciseLandingFlow).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBundledFonts);

  group('parity: rng', rng.main);
  group('parity: layout', layout.main);
  group('parity: loot', loot.main);
  group('parity: rules', rules.main);
  group('theme and bundled fonts', theme.main);

  testWidgets('example app: full UI flow', (tester) async {
    await tester.pumpWidget(const DelveDemo());
    await tester.pumpAndSettle();
    await exerciseApp(tester);
  });

  testWidgets('example app: landing, save, reopen', (tester) async {
    // The landing screen over an in-memory store: a dungeon made here is
    // saved as you work and comes back with its DM note.
    final store = MemoryPrefsStore();
    final library = await DungeonLibrary.load(store: store);
    addTearDown(library.dispose);
    await tester
        .pumpWidget(DelveDemo(library: library, prefs: DelvePrefs(store)));
    await tester.pumpAndSettle();
    await exerciseLandingFlow(tester, library);
  });
}
