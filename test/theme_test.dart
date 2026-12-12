import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// The theme asks google_fonts for Fraunces, Inter and JetBrains Mono. They are
// bundled under assets/google_fonts, so with runtime fetching off every
// request must resolve from the package's own assets.
//
// The font checks are plain test()s on purpose. A missing font inside
// testWidgets + tester.runAsync(GoogleFonts.pendingFonts) hangs the test run
// instead of failing it; in a plain test it fails at once and names the file.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the five font files the app needs are bundled', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    for (final file in const [
      'Fraunces-Bold',
      'JetBrainsMono-Medium',
      'JetBrainsMono-Bold',
      'Inter-Regular',
      'Inter-SemiBold',
    ]) {
      expect(assets.any((a) => a.endsWith('/$file.ttf')), isTrue,
          reason: '$file.ttf is missing from assets/google_fonts');
    }
  });

  test('every style the app uses loads from the bundled assets', () async {
    // Throws, naming the missing file, if any variant is not bundled.
    await loadBundledFonts();
  });

  test('delveTheme builds a dark Material 3 theme', () {
    final theme = delveTheme();
    expect(theme.useMaterial3, isTrue);
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, DelveColors.primary);
    expect(theme.scaffoldBackgroundColor, DelveColors.background);
    expect(theme.textTheme.bodyMedium?.fontFamily, startsWith('Inter'));
    expect(theme.textTheme.bodyMedium?.color, DelveColors.onSurface);
  });

  test('the three type styles pick the right families and weights', () {
    final display = DelveText.display(20);
    final mono = DelveText.mono(12);
    final bold = DelveText.mono(12, weight: FontWeight.w700);
    final overline = DelveText.overline();

    expect(display.fontFamily, startsWith('Fraunces'));
    expect(display.fontWeight, FontWeight.w700);
    expect(mono.fontFamily, startsWith('JetBrainsMono'));
    expect(mono.fontWeight, FontWeight.w500);
    expect(bold.fontWeight, FontWeight.w700);
    expect(overline.fontFamily, startsWith('Inter'));
    expect(overline.fontWeight, FontWeight.w600);
  });

  test('rarity colors follow the rarity order', () {
    expect(Rarity.values.map((r) => r.color).toSet(), hasLength(5));
    expect(Rarity.common.color, const Color(0xFFB4BCCB));
    expect(Rarity.legendary.color, const Color(0xFFFFA24C));
  });
}
