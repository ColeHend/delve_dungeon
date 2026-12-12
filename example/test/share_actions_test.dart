import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/app/share_actions.dart';
import 'package:delve_dungeon_example/desktop/editor_screen.dart';
import 'package:delve_dungeon_example/desktop/top_bar.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/fonts.dart';
import 'support/app_flow.dart';

List<Object> _fingerprint(Dungeon d) => [
      d.name,
      d.meta,
      d.summary,
      d.loot.score,
      d.loot.items.map((i) => i.name).join('|'),
      d.layout.rooms
          .map((r) => '${r.number}:${r.x},${r.y},${r.width},${r.height}')
          .join(';'),
    ];

/// House rules that roll different loot from the defaults.
final _theirRules =
    HouseRules.defaults().copyWith(goldPerCrPerRoom: 100, topPrizes: 2);

class _Harness {
  _Harness(this.session, this.exporter, this.clip, this.context);

  final DungeonSession session;
  final FakeMapExporter exporter;
  final FakeClipboard clip;
  final BuildContext context;
}

/// A bare app around a Builder whose context the actions get.
Future<_Harness> _pump(WidgetTester tester, {DungeonSession? session}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = session ?? DungeonSession();
  addTearDown(s.dispose);
  final exporter = FakeMapExporter();
  final clip = FakeClipboard.install(tester);
  late BuildContext context;
  await tester.pumpWidget(DungeonScope(
    session: s,
    child: MapExporterScope(
      exporter: exporter,
      child: MaterialApp(
        theme: delveTheme(density: DelveDensity.desktop),
        home: Scaffold(
          body: Builder(builder: (c) {
            context = c;
            return const SizedBox.expand();
          }),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return _Harness(s, exporter, clip, context);
}

/// A dungeon somewhere else: other settings, a new seed, rerolled loot.
DungeonSession _source({HouseRules? rules}) {
  final s = DungeonSession(rules: rules);
  s.apply(s.params.copyWith(cr: 9, danger: Danger.horde, deadEnd: true));
  s.generate();
  s.rerollLoot();
  return s;
}

/// Runs [action] (which may wait for the rules dialog) and settles.
Future<T> _run<T>(WidgetTester tester, Future<T> Function() action) async {
  final result = action();
  await tester.pumpAndSettle();
  return result;
}

void main() {
  setUpAll(loadBundledFonts);

  group('mapFileName', () {
    test('keeps letters, digits, spaces and hyphens', () {
      expect(mapFileName('The Sunken Crypt'), 'The Sunken Crypt.png');
      expect(mapFileName("Vel'Thar's  Vault: Part 2/3"),
          'VelThars Vault Part 23.png');
      expect(mapFileName('Halls of the Ash-King'), 'Halls of the Ash-King.png');
      expect(mapFileName('  ··· '), 'Delve map.png');
    });
  });

  testWidgets('copy puts a share code that parses back to the session',
      (tester) async {
    final h = await _pump(tester, session: _source());
    await copyShareCode(h.context, h.session);
    await tester.pumpAndSettle();
    expect(find.text(kShareCodeCopied), findsOneWidget);
    expect(h.clip.text, startsWith(ShareCode.prefix));
    final parsed = ShareCode.parse(h.clip.text!)! as ShareCodeContent;
    expect(parsed.params, h.session.params);
    expect(parsed.rules.toJson(), h.session.rules.toJson());
  });

  testWidgets('paste with the same rules loads it as one undo step',
      (tester) async {
    final source = _source();
    addTearDown(source.dispose);
    final h = await _pump(tester);
    final before = h.session.params;
    final beforeFp = _fingerprint(h.session.dungeon);
    h.clip.text = ShareCode.encode(source.params, source.rules);

    final outcome =
        await _run(tester, () => pasteShareCode(h.context, h.session));
    expect(outcome, PasteOutcome.loaded);
    expect(find.text(kRulesDialogTitle), findsNothing);
    expect(find.text(kDungeonLoaded), findsOneWidget);
    expect(h.session.params, source.params);
    expect(_fingerprint(h.session.dungeon), _fingerprint(source.dungeon));
    expect(h.session.started, isTrue);

    h.session.undo();
    expect(h.session.params, before);
    expect(_fingerprint(h.session.dungeon), beforeFp);
    expect(h.session.canUndo, isFalse);
  });

  testWidgets('paste trims whitespace around a code', (tester) async {
    final source = _source();
    addTearDown(source.dispose);
    final h = await _pump(tester);
    h.clip.text = '\n  ${ShareCode.encode(source.params, source.rules)}  \n';
    await _run(tester, () => pasteShareCode(h.context, h.session));
    expect(h.session.params, source.params);
  });

  testWidgets('different rules: the dialog, then Keep mine', (tester) async {
    final source = _source(rules: _theirRules);
    addTearDown(source.dispose);
    final h = await _pump(tester);
    final mine = h.session.rules;
    h.clip.text = ShareCode.encode(source.params, source.rules);

    final pending = pasteShareCode(h.context, h.session);
    await tester.pumpAndSettle();
    expect(find.text(kRulesDialogTitle), findsOneWidget);
    expect(find.text(kRulesDialogBody), findsOneWidget);
    expect(find.text('Keep mine'), findsOneWidget);
    expect(find.text('Use its rules'), findsOneWidget);
    // Kit styling: Fraunces 20 title, 14 px #A3ADBF body, kit buttons.
    final title = tester.widget<Text>(find.text(kRulesDialogTitle));
    expect(title.style!.fontSize, 20);
    expect(title.style!.fontFamily, contains('DelveFraunces'));
    final body = tester.widget<Text>(find.text(kRulesDialogBody));
    expect(body.style!.fontSize, 14);
    expect(body.style!.color, DelveColors.onSurfaceVariant);
    expect(
        find.ancestor(
            of: find.text('Use its rules'),
            matching: find.byType(DelvePrimaryButton)),
        findsOneWidget);
    expect(
        find.ancestor(
            of: find.text('Keep mine'),
            matching: find.byType(DelveOutlinedButton)),
        findsOneWidget);
    expect(h.session.params, isNot(source.params));

    await tester.tap(find.text('Keep mine'));
    await tester.pumpAndSettle();
    expect(await pending, PasteOutcome.loaded);
    expect(find.text(kRulesDialogTitle), findsNothing);
    expect(find.text(kDungeonLoaded), findsOneWidget);
    expect(h.session.rules, same(mine));
    expect(h.session.params, source.params);
    expect(_fingerprint(h.session.dungeon),
        _fingerprint(DungeonGenerator(rules: mine).generate(source.params)));
  });

  testWidgets('different rules: Use its rules gives the exact dungeon',
      (tester) async {
    final source = _source(rules: _theirRules);
    addTearDown(source.dispose);
    final h = await _pump(tester);
    h.clip.text = ShareCode.encode(source.params, source.rules);

    final pending = pasteShareCode(h.context, h.session);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use its rules'));
    await tester.pumpAndSettle();
    expect(await pending, PasteOutcome.loaded);
    expect(h.session.rules.toJson(), _theirRules.toJson());
    expect(h.session.params, source.params);
    expect(h.session.params.seed, source.params.seed);
    expect(h.session.dungeon.summary, source.dungeon.summary);
    expect(h.session.dungeon.loot.score, source.dungeon.loot.score);
    expect(_fingerprint(h.session.dungeon), _fingerprint(source.dungeon));
    expect(find.text(kDungeonLoaded), findsOneWidget);
  });

  testWidgets('different rules: Escape dismisses and changes nothing',
      (tester) async {
    final source = _source(rules: _theirRules);
    addTearDown(source.dispose);
    final h = await _pump(tester);
    final before = h.session.params;
    final rules = h.session.rules;
    h.clip.text = ShareCode.encode(source.params, source.rules);

    final pending = pasteShareCode(h.context, h.session);
    await tester.pumpAndSettle();
    // "Use its rules" has focus; Escape closes the dialog.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await pending, PasteOutcome.cancelled);
    expect(find.text(kRulesDialogTitle), findsNothing);
    expect(find.text(kDungeonLoaded), findsNothing);
    expect(h.session.params, before);
    expect(h.session.rules, same(rules));
    expect(h.session.canUndo, isFalse);
  });

  testWidgets('a bare seed keeps the settings and changes the seed',
      (tester) async {
    final h = await _pump(tester);
    h.session.apply(h.session.params.copyWith(cr: 12, danger: Danger.puzzle));
    final before = h.session.params;
    for (final (text, seed) in const [
      ('77FB·FDAE', 0x77FBFDAE),
      ('12345678', 0x12345678),
      ('2012017070', 2012017070),
    ]) {
      h.clip.text = text;
      expect(await _run(tester, () => pasteShareCode(h.context, h.session)),
          PasteOutcome.loaded,
          reason: text);
      // Hex up to 8 digits, decimal for 9 or 10; loot nonce back to 0.
      expect(h.session.params, before.copyWith(seed: seed, lootNonce: 0),
          reason: text);
      expect(find.text(kDungeonLoaded), findsOneWidget);
    }
  });

  testWidgets('garbage shows the error and changes nothing', (tester) async {
    final h = await _pump(tester);
    final before = h.session.params;
    final fp = _fingerprint(h.session.dungeon);
    for (final text in [
      'hello there',
      '${ShareCode.prefix}not-base64!!',
      '',
      null,
    ]) {
      h.clip.text = text;
      expect(await _run(tester, () => pasteShareCode(h.context, h.session)),
          PasteOutcome.invalid,
          reason: '$text');
      expect(find.text(kNotAShareCode), findsOneWidget, reason: '$text');
      expect(h.session.params, before);
      expect(_fingerprint(h.session.dungeon), fp);
      expect(h.session.canUndo, isFalse);
      expect(h.session.started, isFalse);
    }
  });

  testWidgets('save PNG: bytes at 48 px a cell, a clean name, SnackBars',
      (tester) async {
    final h = await _pump(tester, session: _source());
    final layout = h.session.dungeon.layout;

    // A button calling saveMapPng, so the tap helper can wait on it.
    await tester.pumpWidget(DungeonScope(
      session: h.session,
      child: MapExporterScope(
        exporter: h.exporter,
        child: MaterialApp(
          theme: delveTheme(density: DelveDensity.desktop),
          home: Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: DelveRaisedButton(
                  label: 'Save',
                  onPressed: () => saveMapPng(c, h.session),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    for (final (outcome, snack) in const [
      (ExportOutcome.saved, kMapSaved),
      (ExportOutcome.shared, kMapShared),
      (ExportOutcome.failed, kMapSaveFailed),
      (ExportOutcome.cancelled, null),
    ]) {
      h.exporter.outcome = outcome;
      ScaffoldMessenger.of(tester.element(find.text('Save')))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tapAndWaitForExport(tester, find.text('Save'), h.exporter);
      final call = h.exporter.calls.last;
      expect(pngSize(call.bytes), (layout.width * 48, layout.height * 48));
      expect(call.suggestedName, mapFileName(h.session.dungeon.name));
      expect(call.suggestedName, matches(RegExp(r'^[A-Za-z0-9 \-]+\.png$')));
      for (final s in [kMapSaved, kMapShared, kMapSaveFailed]) {
        expect(find.text(s), s == snack ? findsOneWidget : findsNothing,
            reason: '$outcome');
      }
    }
    expect(h.exporter.calls, hasLength(4));
  });

  testWidgets('desktop Export menu: copy, paste and save from the app',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clip = FakeClipboard.install(tester);
    final exporter = FakeMapExporter();
    final source = _source(rules: _theirRules);
    addTearDown(source.dispose);
    await tester.pumpWidget(DelveDemo(exporter: exporter));
    await tester.pumpAndSettle();
    final session =
        DungeonScope.read(tester.element(find.byType(EditorScreen)));

    Future<void> open() async {
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(find.byKey(ExportMenu.copyKey), findsOneWidget);
    }

    // Escape closes the menu.
    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(ExportMenu.copyKey), findsNothing);

    await open();
    await tester.tap(find.byKey(ExportMenu.copyKey));
    await tester.pumpAndSettle();
    expect(find.text(kShareCodeCopied), findsOneWidget);
    expect((ShareCode.parse(clip.text!)! as ShareCodeContent).params,
        session.params);

    clip.text = ShareCode.encode(source.params, source.rules);
    await open();
    await tester.tap(find.byKey(ExportMenu.pasteKey));
    await tester.pumpAndSettle();
    expect(find.text(kRulesDialogTitle), findsOneWidget);
    await tester.tap(find.text('Use its rules'));
    await tester.pumpAndSettle();
    expect(_fingerprint(session.dungeon), _fingerprint(source.dungeon));
    expect(find.text(source.dungeon.name), findsWidgets);

    await open();
    await tapAndWaitForExport(tester, find.byKey(ExportMenu.saveKey), exporter);
    expect(
        exporter.calls.single.suggestedName, mapFileName(source.dungeon.name));
    expect(find.text(kMapSaved), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
