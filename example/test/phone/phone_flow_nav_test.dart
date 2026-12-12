import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/shell.dart';
import 'package:delve_dungeon_example/phone/map_screen.dart';
import 'package:delve_dungeon_example/phone/new_dungeon_screen.dart';
import 'package:delve_dungeon_example/phone/phone_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/support/fonts.dart';

Future<DungeonSession> _pump(
  WidgetTester tester, {
  bool started = false,
  Widget home = const PhoneFlow(),
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = DungeonSession(started: started);
  addTearDown(session.dispose);
  await tester.pumpWidget(DungeonScope(
    session: session,
    child: MaterialApp(theme: delveTheme(), home: home),
  ));
  await tester.pumpAndSettle();
  return session;
}

final _form = find.byType(NewDungeonScreen);
final _map = find.byType(PhoneMapScreen);

/// The form is on top (the map page is gone, not just covered).
void _expectForm() {
  expect(_map, findsNothing);
  expect(find.text('New dungeon'), findsOneWidget);
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('not started: form; Generate opens the map with a new seed',
      (tester) async {
    final s = await _pump(tester);
    _expectForm();
    expect(find.bySemanticsLabel('Close'), findsNothing);
    final seed = s.params.seed;

    await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate dungeon'));
    await tester.pumpAndSettle();

    expect(_map, findsOneWidget);
    expect(s.started, isTrue);
    expect(s.params.seed, isNot(seed));
    expect(s.params.cr, const DungeonParams().cr + 1);
  });

  testWidgets('system back returns to the form; Close returns to the map',
      (tester) async {
    final s = await _pump(tester);
    await tester.tap(find.text('Generate dungeon'));
    await tester.pumpAndSettle();
    expect(_map, findsOneWidget);
    final params = s.params;

    await _systemBack(tester);
    _expectForm();
    expect(find.bySemanticsLabel('Close'), findsOneWidget);
    expect(s.params, params);

    // Edits on the form are a draft: Close drops them, same dungeon.
    await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(_map, findsOneWidget);
    expect(s.params, params);
  });

  testWidgets('the map header back goes to the form', (tester) async {
    final s = await _pump(tester, started: true);
    expect(_map, findsOneWidget);
    final params = s.params;

    tester.widget<PhoneMapScreen>(_map).onBack();
    await tester.pumpAndSettle();
    _expectForm();
    expect(s.params, params);

    // And the form shows the current dungeon's settings again.
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(_map, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back to settings'));
    await tester.pumpAndSettle();
    _expectForm();
  });

  testWidgets('a started session opens on the map', (tester) async {
    await _pump(tester, started: true);
    expect(_map, findsOneWidget);
    // The form stays underneath.
    expect(find.byType(NewDungeonScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('system back on the form leaves the app', (tester) async {
    var exits = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await _pump(tester);
    await _systemBack(tester);
    expect(exits, 1);
    expect(_form, findsOneWidget);

    // From the map, back goes to the form first, not out of the app.
    await tester.tap(find.text('Generate dungeon'));
    await tester.pumpAndSettle();
    await _systemBack(tester);
    expect(exits, 1);
    _expectForm();
  });

  testWidgets('system back closes the room sheet before leaving the map',
      (tester) async {
    final s = await _pump(tester, started: true);
    s.selectRoom(1);
    await tester.pumpAndSettle();
    await _systemBack(tester);
    expect(s.selectedRoom, isNull);
    expect(_map, findsOneWidget);
    await _systemBack(tester);
    _expectForm();
  });

  group('DelveShell', () {
    Widget shell() => DelveShell(
          desktop: (context) => const Text('desktop editor'),
        );

    testWidgets('phone flow below the breakpoint', (tester) async {
      await _pump(tester, home: shell(), size: const Size(839, 800));
      expect(find.byType(PhoneFlow), findsOneWidget);
      expect(find.text('desktop editor'), findsNothing);
    });

    testWidgets('desktop builder at the breakpoint', (tester) async {
      await _pump(tester,
          home: shell(), size: const Size(kDesktopBreakpoint, 800));
      expect(find.byType(PhoneFlow), findsNothing);
      expect(find.text('desktop editor'), findsOneWidget);
    });
  });

  testWidgets('Close throws away unsaved edits on the form', (tester) async {
    final s = await _pump(tester, started: true);
    await tester.tap(find.bySemanticsLabel('Back to settings'));
    await tester.pumpAndSettle();
    final cr = s.params.cr;
    await tester.tap(find.bySemanticsLabel('Raise challenge rating'));
    await tester.pumpAndSettle();
    expect(find.text('${cr + 1}'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(s.params.cr, cr);
    await tester.tap(find.bySemanticsLabel('Back to settings'));
    await tester.pumpAndSettle();
    _expectForm();
    // The stepper shows the live CR again, not the abandoned edit.
    expect(find.text('$cr'), findsOneWidget);
    expect(find.text('${cr + 1}'), findsNothing);
  });

  testWidgets('with a room open the header back closes the room',
      (tester) async {
    final s = await _pump(tester, started: true);
    s.selectRoom(s.dungeon.layout.rooms.first.number);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Back to settings'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Back to map'));
    await tester.pumpAndSettle();
    expect(s.selectedRoom, isNull);
    expect(_map, findsOneWidget);
    expect(find.bySemanticsLabel('Back to settings'), findsOneWidget);
  });
}
