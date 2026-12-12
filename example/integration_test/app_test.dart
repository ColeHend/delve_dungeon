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
///    real window and engine.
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
}
