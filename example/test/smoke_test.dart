import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

// Runs the scripted UI flow on the host VM at four window sizes: a phone
// in portrait (360x800) and in landscape (844x390), both below the desktop
// breakpoint so they drive the phone flow, the Linux template's default
// window (1280x720) and a taller desktop window (1280x800), which drive the
// desktop screen. The 720 px height matters: a shorter viewport builds fewer
// of the ListView's items ahead of time, which once hid a bug in the test
// helper until it ran in the real Linux window.
//
// Logical size == physical size (pixel ratio 1), so the layout sees exactly
// these dp. Any RenderFlex overflow or other framework error fails the test
// via takeException.

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [
    Size(360, 800),
    Size(844, 390),
    Size(1280, 720),
    Size(1280, 800),
  ]) {
    testWidgets(
        'example app works at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const DelveDemo());
      await tester.pumpAndSettle();
      await exerciseApp(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
