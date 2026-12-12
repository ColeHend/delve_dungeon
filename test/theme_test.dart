import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// The theme asks google_fonts for Inter and JetBrains Mono. They are bundled
// under assets/google_fonts, so with runtime fetching off every request must
// resolve from the package's own assets. Fraunces is the variable font in
// assets/fonts, declared as the package font family DelveFraunces.
//
// The font checks are plain test()s on purpose. A missing font inside
// testWidgets + tester.runAsync(GoogleFonts.pendingFonts) hangs the test run
// instead of failing it; in a plain test it fails at once and names the file.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the static font files google_fonts needs are bundled', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    for (final file in const [
      'Inter-Regular',
      'Inter-Medium',
      'Inter-SemiBold',
      'Inter-Bold',
      'JetBrainsMono-Regular',
      'JetBrainsMono-Medium',
      'JetBrainsMono-SemiBold',
      'JetBrainsMono-Bold',
    ]) {
      expect(assets.any((a) => a.endsWith('/google_fonts/$file.ttf')), isTrue,
          reason: '$file.ttf is missing from assets/google_fonts');
    }
    expect(assets.any((a) => a.endsWith('/Fraunces-Bold.ttf')), isFalse,
        reason: 'static Fraunces was replaced by the variable font');
  });

  test('the variable Fraunces font is bundled', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final key = manifest
        .listAssets()
        .singleWhere((a) => a.endsWith('fonts/Fraunces-Variable.ttf'));
    final data = await rootBundle.load(key);
    // 'fvar' table present: it is the variable font, not a static instance.
    final bytes =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    expect(String.fromCharCodes(bytes.sublist(0, 400)), contains('fvar'));
  });

  test('every style the app uses loads from the bundled assets', () async {
    // Throws, naming the missing file, if any variant is not bundled.
    await loadBundledFonts();
  });

  test('display text renders with the variable Fraunces and its axes',
      () async {
    await loadBundledFonts();
    double width(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Weeping Bell', style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final bold = width(DelveText.display(28));
    // Unloaded family falls back to the test font: a different width.
    expect(
        bold, isNot(width(DelveText.display(28).copyWith(fontFamily: 'Nope'))));
    // The wght axis responds, so variations reach the font.
    expect(
        width(DelveText.display(28, weight: FontWeight.w500)), lessThan(bold));
  });

  test('delveTheme builds a dark Material 3 theme', () {
    final theme = delveTheme();
    expect(theme.useMaterial3, isTrue);
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, DelveColors.primary);
    expect(theme.colorScheme.surfaceContainer, DelveColors.surfaceContainer);
    expect(theme.colorScheme.surfaceContainerHigh, DelveColors.controlRaised);
    expect(theme.colorScheme.secondaryContainer, DelveColors.segmentSelected);
    expect(theme.colorScheme.scrim, DelveColors.scrim);
    expect(theme.colorScheme.surfaceTint, Colors.transparent);
    expect(theme.scaffoldBackgroundColor, DelveColors.background);
    expect(theme.textTheme.bodyMedium?.fontFamily, startsWith('Inter'));
    expect(theme.textTheme.bodyMedium?.color, DelveColors.onSurface);
  });

  test('the text theme uses the design sizes and bundled weights', () {
    final t = delveTheme().textTheme;
    expect(t.titleLarge?.fontSize, 17);
    expect(t.titleLarge?.fontWeight, FontWeight.w600);
    expect(t.bodyMedium?.fontSize, 14);
    expect(t.bodyMedium?.height, DelveText.interNormal); // CSS `normal`
    expect(t.bodySmall?.fontSize, 12.5);
    expect(t.bodySmall?.color, DelveColors.onSurfaceVariant);
    expect(t.labelSmall?.fontSize, 11);
    expect(t.labelSmall?.letterSpacing, 1.4);
    expect(t.labelSmall?.color, DelveColors.muted);
    const bundled = [
      FontWeight.w400,
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700,
    ];
    for (final style in [
      t.displayLarge,
      t.displayMedium,
      t.displaySmall,
      t.headlineLarge,
      t.headlineMedium,
      t.headlineSmall,
      t.titleLarge,
      t.titleMedium,
      t.titleSmall,
      t.bodyLarge,
      t.bodyMedium,
      t.bodySmall,
      t.labelLarge,
      t.labelMedium,
      t.labelSmall,
    ]) {
      expect(style?.fontFamily, startsWith('Inter'));
      expect(bundled, contains(style?.fontWeight));
    }
  });

  test('the type styles pick the right families and weights', () {
    final display = DelveText.display(20);
    final mono = DelveText.mono(12);
    final bold = DelveText.mono(12, weight: FontWeight.w700);
    final overline = DelveText.overline();

    expect(display.fontFamily, endsWith('DelveFraunces'));
    expect(display.fontFamily, delveFrauncesFamily);
    expect(display.fontWeight, FontWeight.w700);
    expect(display.fontVariations, contains(const FontVariation('SOFT', 100)));
    expect(display.fontVariations, contains(const FontVariation('wght', 700)));
    expect(display.fontVariations, contains(const FontVariation('opsz', 20)));
    expect(DelveText.display(200).fontVariations,
        contains(const FontVariation('opsz', 144)));
    expect(DelveText.display(28, weight: FontWeight.w500).fontVariations,
        contains(const FontVariation('wght', 500)));
    expect(mono.fontFamily, startsWith('JetBrainsMono'));
    expect(mono.fontWeight, FontWeight.w400);
    expect(bold.fontWeight, FontWeight.w700);
    expect(overline.fontFamily, startsWith('Inter'));
    expect(overline.fontWeight, FontWeight.w600);
    expect(overline.letterSpacing, 1.4);
    expect(DelveText.overline(letterSpacing: 1.2).letterSpacing, 1.2);
  });

  test('the display presets use the design sizes', () {
    expect(DelveText.pageTitle().fontSize, 32);
    expect(DelveText.dungeonTitle().fontSize, 28);
    expect(DelveText.sheetTitle().fontSize, 24);
    expect(DelveText.wordmark().fontSize, 22);
    expect(DelveText.roomTitle().fontSize, 21);
    expect(DelveText.headerTitle().fontSize, 18);
    expect(DelveText.headerTitleSmall().fontSize, 16);
    expect(DelveText.roomTitle().fontVariations,
        contains(const FontVariation('SOFT', 100)));
  });

  test('DelveDensity is registered and switches with the layout', () {
    expect(delveTheme().extension<DelveDensity>(), DelveDensity.phone);
    final desktop = delveTheme(density: DelveDensity.desktop);
    expect(desktop.extension<DelveDensity>(), DelveDensity.desktop);
    expect(DelveDensity.phone.ctaHeight, 52);
    expect(DelveDensity.desktop.ctaHeight, 48);

    final half = DelveDensity.phone.lerp(DelveDensity.desktop, 0.5);
    expect(half.segmentHeight, 46);
    expect(half.stepperButton, const Size(39, 44));
    final copy = DelveDensity.phone.copyWith(iconButton: 40);
    expect(copy.iconButton, 40);
    expect(copy.cardRadius, DelveDensity.phone.cardRadius);

    final phoneCard = delveTheme().cardTheme.shape! as RoundedRectangleBorder;
    final desktopCard = desktop.cardTheme.shape! as RoundedRectangleBorder;
    expect(phoneCard.borderRadius, BorderRadius.circular(16));
    expect(desktopCard.borderRadius, BorderRadius.circular(14));
  });

  test('component themes follow the design', () {
    final theme = delveTheme();
    expect(theme.cardTheme.elevation, 0);
    expect(theme.cardTheme.margin, EdgeInsets.zero);
    expect(theme.cardTheme.color, DelveColors.surfaceContainer);
    expect(theme.appBarTheme.elevation, 0);
    expect(theme.appBarTheme.scrolledUnderElevation, 0);
    expect(theme.appBarTheme.toolbarHeight, 56);
    expect(theme.chipTheme.showCheckmark, isFalse);
    expect(theme.chipTheme.shape, isA<StadiumBorder>());
    expect(theme.bottomSheetTheme.showDragHandle, isTrue);
    expect(theme.bottomSheetTheme.dragHandleSize, const Size(40, 5));
    expect(theme.bottomSheetTheme.modalBarrierColor, DelveColors.scrim);
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.shrinkWrap);
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(theme.dividerTheme.color, DelveColors.outline);
    expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);

    final filled = theme.filledButtonTheme.style!;
    expect(filled.backgroundColor?.resolve({}), DelveColors.primary);
    expect(filled.minimumSize?.resolve({})?.height, 48);

    final segmented = theme.segmentedButtonTheme.style!;
    expect(segmented.backgroundColor?.resolve({WidgetState.selected}),
        DelveColors.segmentSelected);

    final sw = theme.switchTheme;
    expect(sw.trackColor?.resolve({WidgetState.selected}), DelveColors.primary);
    expect(sw.trackColor?.resolve({}), DelveColors.outlineStrong);
    expect(
        sw.thumbColor?.resolve({WidgetState.selected}), DelveColors.onPrimary);
    expect(sw.thumbColor?.resolve({}), DelveColors.onSurfaceVariant);
  });

  test('hover and focus are brass, and icon buttons follow the density', () {
    final phone = delveTheme();
    final desktop = delveTheme(density: DelveDensity.desktop);

    final link = phone.textButtonTheme.style!;
    expect(link.foregroundColor?.resolve({}), DelveColors.primary);
    expect(link.foregroundColor?.resolve({WidgetState.hovered}),
        DelveColors.primaryHover);

    final filled = phone.filledButtonTheme.style!;
    expect(filled.backgroundColor?.resolve({WidgetState.hovered}),
        DelveColors.primaryHover);

    for (final style in [
      phone.outlinedButtonTheme.style!,
      phone.iconButtonTheme.style!,
      phone.segmentedButtonTheme.style!,
    ]) {
      final hover = style.overlayColor?.resolve({WidgetState.hovered});
      expect(hover?.withValues(alpha: 1), DelveColors.primary);
    }

    RoundedRectangleBorder iconShape(ThemeData t) =>
        t.iconButtonTheme.style!.shape!.resolve({})! as RoundedRectangleBorder;
    expect(iconShape(phone).borderRadius, BorderRadius.circular(12));
    expect(iconShape(desktop).borderRadius, BorderRadius.circular(8));
  });

  test('rarity colors follow the rarity order', () {
    expect(Rarity.values.map((r) => r.color).toSet(), hasLength(5));
    expect(Rarity.common.color, const Color(0xFFB4BCCB));
    expect(Rarity.legendary.color, const Color(0xFFFFA24C));
  });
}
