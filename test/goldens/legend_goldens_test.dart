@Tags(['golden'])
library;

import 'dart:io';

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fonts.dart';

// Golden images of the map legend, one per map style. Linux only: glyph
// rasterising differs between platforms. Refresh with
// `flutter test --tags golden --update-goldens` and check every PNG by eye:
// the swatches must use that palette's paper and wall colours.

/// The legend surface: 760x80 logical pixels at device pixel ratio 1.
const _surface = Size(760, 80);

/// "Classic blue" -> "legend_classic_blue.png".
String goldenName(MapPalette palette) =>
    'legend_${palette.name.toLowerCase().replaceAll(' ', '_')}.png';

void main() {
  setUpAll(loadBundledFonts);

  for (final palette in MapPalette.all) {
    testWidgets('legend in ${palette.name}', (tester) async {
      tester.view.physicalSize = _surface;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: delveTheme(density: DelveDensity.desktop),
        home: Center(
          child: RepaintBoundary(
            key: const ValueKey('legend'),
            child: SizedBox.fromSize(
              size: _surface,
              child: ColoredBox(
                color: DelveColors.background,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: MapLegend(palette: palette),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pump();

      await expectLater(
        find.byKey(const ValueKey('legend')),
        matchesGoldenFile(goldenName(palette)),
      );
    }, skip: !Platform.isLinux);
  }
}
