import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

// Runs the scripted UI flow on the host VM at six window sizes:
//
// * phone flow: a phone in portrait (360x800) and in landscape (844x390,
//   wide enough for the desktop but too short, see usesPhoneLayout);
// * desktop editor with the inspector under the map: 1024x768;
// * desktop editor in three columns: the Linux template's default window
//   (1280x720), a taller one (1280x800) and the artboard (1440x940).
//
// Logical size == physical size (pixel ratio 1), so the layout sees exactly
// these dp. Each flow runs the House rules round trip (open, Gold per CR
// per room 40, Save, back, Reset to defaults, Save), then ends with the
// editing flow (exerciseEditing): on desktop Floors 2 and the floor tabs,
// a drawn room, Ctrl+Z / Ctrl+Shift+Z, a door, the DELVE2 share code;
// on the phone Floors 2 and the floor sheet, a room drawn from the dock,
// the Room sheet's Delete room, and Back closing things in order. Any
// RenderFlex overflow or other framework error fails the test via
// takeException.

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [
    Size(360, 800),
    Size(844, 390),
    Size(1024, 768),
    Size(1280, 720),
    Size(1280, 800),
    Size(1440, 940),
  ]) {
    testWidgets(
        'example app works at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // A fake exporter, so the flows' Save map PNG step runs (the real
      // one would open a save dialog or share sheet).
      await tester.pumpWidget(DelveDemo(exporter: FakeMapExporter()));
      await tester.pumpAndSettle();

      // The layout the window size calls for.
      final phone = usesPhoneLayout(size);
      expect(find.byType(PhoneFlow), phone ? findsOneWidget : findsNothing);
      expect(find.byType(EditorScreen), phone ? findsNothing : findsOneWidget);
      if (!phone) {
        final threeColumns = size.width >= EditorScreen.threeColumnWidth;
        expect(find.byKey(EditorScreen.inspectorScrollKey),
            threeColumns ? findsOneWidget : findsNothing);
        final inspector =
            tester.getRect(find.byKey(EditorScreen.inspectorBlockKey));
        final map = tester.getRect(find.byKey(EditorScreen.mainScrollKey));
        if (threeColumns) {
          expect(inspector.left, map.right);
          expect(inspector.width, EditorScreen.inspectorWidth);
        } else {
          expect(inspector.left, map.left);
        }
      }

      await exerciseApp(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
