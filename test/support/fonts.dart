import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Turns runtime font fetching off and loads, from the bundled assets
/// (assets/google_fonts), every font style the package asks for.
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
/// `dungeon_map.dart` use.
Future<void> loadBundledFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  delveTheme(); // interTextTheme: every style resolves to Inter w400
  DelveText.display(20); // Fraunces w700
  DelveText.mono(12); // JetBrains Mono w500
  DelveText.mono(12, weight: FontWeight.w700);
  DelveText.overline(); // Inter w600
  await GoogleFonts.pendingFonts();
}
