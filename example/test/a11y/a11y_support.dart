import 'package:delve_dungeon_example/app/exporter.dart';
import 'package:delve_dungeon_example/app/library.dart';
import 'package:delve_dungeon_example/app/prefs.dart';
import 'package:delve_dungeon_example/app/session.dart';
import 'package:delve_dungeon_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Shared set-up for the Phase 6 accessibility suites (semantics, text
// scale, keyboard): pump the real app at a window size, find semantics
// nodes, and record what the app announces.

/// Pumps [DelveDemo] in a [size] window at pixel ratio 1 on [session],
/// with an in-memory prefs store and a fake exporter. Returns the session.
/// With a [library] the app opens on the landing screen; the library resets
/// [session] (or the one made here) whenever a dungeon is opened or started,
/// so its initial params do not matter.
Future<DungeonSession> pumpDelve(
  WidgetTester tester, {
  required Size size,
  DungeonSession? session,
  DungeonLibrary? library,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prefs = await DelvePrefs.load(MemoryPrefsStore());
  final s = session ?? DungeonSession(rules: prefs.rules, started: true);
  addTearDown(s.dispose);
  await tester.pumpWidget(DelveDemo(
      session: s, prefs: prefs, library: library, exporter: FakeMapExporter()));
  await tester.pumpAndSettle();
  return s;
}

bool _matches(String text, Pattern p) =>
    p is String ? text == p : p.allMatches(text).isNotEmpty;

/// The one semantics node labelled [label] (a String matches exactly),
/// reading merged nodes as a screen reader does: a node merged into its
/// parent is not a stop of its own, the parent is. [where] narrows the
/// match (for example to the route node). When an on-screen node matches,
/// off-screen (hidden) ones are ignored. Fails when none or more than one
/// is left, so a control read twice shows up here.
SemanticsNode semanticsNode(Pattern label,
    {bool Function(SemanticsData data)? where}) {
  var nodes = find.semantics
      .byPredicate((n) {
        if (n.isMergedIntoParent) return false;
        final data = n.getSemanticsData();
        return _matches(data.label, label) && (where?.call(data) ?? true);
      })
      .evaluate()
      .toList();
  if (nodes.length > 1) {
    final shown = nodes
        .where((n) => !n.getSemanticsData().flagsCollection.isHidden)
        .toList();
    if (shown.isNotEmpty) nodes = shown;
  }
  expect(nodes, hasLength(1),
      reason: 'expected one semantics node labelled "$label", found '
          '${nodes.length}: ${nodes.map((n) => n.toString()).join('\n')}');
  return nodes.single;
}

/// Checks that the node labelled [label] (see [semanticsNode]) matches
/// [matcher].
void expectNode(Pattern label, Matcher matcher,
        {bool Function(SemanticsData data)? where}) =>
    expect(semanticsNode(label, where: where), matcher,
        reason: 'node "$label"');

/// A route-naming node (a dialog or modal sheet's name).
bool isRoute(SemanticsData d) => d.flagsCollection.namesRoute;

/// Anything but a route-naming node.
bool notRoute(SemanticsData d) => !d.flagsCollection.namesRoute;

/// A header node.
bool isHeaderNode(SemanticsData d) => d.flagsCollection.isHeader;

/// Records the screen reader announcements the app sends (the
/// accessibility channel's "announce" messages) for the current test.
class Announcements {
  Announcements._();

  /// The messages, oldest first.
  final List<String> messages = [];

  /// Starts recording.
  static Announcements record(WidgetTester tester) {
    final a = Announcements._();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockDecodedMessageHandler<dynamic>(
        SystemChannels.accessibility, (dynamic message) async {
      if (message is Map && message['type'] == 'announce') {
        final data = message['data'];
        if (data is Map && data['message'] is String) {
          a.messages.add(data['message'] as String);
        }
      }
      return null;
    });
    addTearDown(() => messenger.setMockDecodedMessageHandler<dynamic>(
        SystemChannels.accessibility, null));
    return a;
  }
}

/// Scrolls the first [Scrollable] above [finder] until it is on screen.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}
