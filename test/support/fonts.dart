import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Family name the engine knows the variable Fraunces by. A TextStyle with
/// `package: 'delve_dungeon'` always prefixes its family this way, in the
/// package's own tests as well as in an app that depends on the package, so
/// one registration covers both and plain 'DelveFraunces' is never asked for.
const delveFrauncesFamily = 'packages/delve_dungeon/DelveFraunces';

/// Turns runtime font fetching off and loads every font the package uses:
/// the google_fonts styles from the bundled assets (assets/google_fonts) and
/// the variable Fraunces (assets/fonts/Fraunces-Variable.ttf).
///
/// Call it from `setUpAll` in any test file that builds the theme or paints
/// the map. Two reasons it is not done lazily inside the widget tests:
///
/// * A font that finishes loading while a test is running notifies the
///   framework, which schedules a frame after that test's widget tree is gone
///   ("an animation is still running even after the widget tree was disposed").
/// * A missing font inside `testWidgets` + `tester.runAsync` hangs the run;
///   here it throws at once, naming the file (for example
///   "font Inter-Medium was not found ... Ensure Inter-Medium.ttf exists").
///
/// Keep the list of styles in step with what `delve_theme.dart` and
/// `dungeon_map.dart` use. Works from the package root (asset keys
/// `assets/...`) and from example/ (`packages/delve_dungeon/assets/...`).
Future<void> loadBundledFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  // Inter: the text theme and component themes use 400, 600 and 700;
  // 500 is the design's list-row label weight. JetBrains Mono: 400 is the
  // default, 500 / 600 / 700 appear in the design's numbers and labels.
  delveTheme();
  delveTheme(density: DelveDensity.desktop);
  DelveText.overline();
  for (final weight in const [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
  ]) {
    GoogleFonts.getFont('Inter', fontWeight: weight);
    DelveText.mono(12, weight: weight);
  }
  await GoogleFonts.pendingFonts();

  await _loadVariableFraunces();
}

Future<void> _loadVariableFraunces() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final key = manifest.listAssets().firstWhere(
        (a) => a.endsWith('Fraunces-Variable.ttf'),
        orElse: () => throw StateError(
            'Fraunces-Variable.ttf is not in the asset manifest; check the '
            'fonts: section of delve_dungeon/pubspec.yaml'),
      );
  final loader = FontLoader(delveFrauncesFamily)..addFont(rootBundle.load(key));
  await loader.load();
}
