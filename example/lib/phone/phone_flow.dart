import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/library.dart';
import '../app/session.dart';
import '../rules/house_rules_screen.dart';
import 'map_screen.dart';
import 'new_dungeon_screen.dart';

/// The phone flow (Phone-Generate.dc.html -> Phone-Map.dc.html): a nested
/// [Navigator] holding the New dungeon form and, once a dungeon has been
/// generated, the map on top of it.
///
/// The form's "House rules" link opens the House rules page over the whole
/// app ([openHouseRules]); generating from there shows the map.
///
/// System back pops inside it ([NavigatorPopHandler]): from the map (after
/// its own sheets have closed) back to the form; from the form it falls
/// through to the root navigator. Without [onExit] (the flow is the whole
/// app) that leaves the app; with it (the landing's dungeon route) it pops
/// the route, back to the list.
///
/// With [onExit] (Phone-Ways-Back.dc.html):
///
/// * the form always offers Close: back to the map once a dungeon exists
///   ([DungeonSession.started]), otherwise [onExit] (a New dungeon left
///   before Generate saves nothing);
/// * reached from an open dungeon (the map's back arrow), the form is
///   titled "Dungeon settings": it regenerates the open dungeon in place;
/// * the map's More menu ends with an "All dungeons" row calling [onExit].
class PhoneFlow extends StatefulWidget {
  /// The flow; it reads the session from [DungeonScope]. [onExit] leaves
  /// the landing's dungeon route; null when the flow is the whole app.
  const PhoneFlow({super.key, this.onExit});

  /// Back to all dungeons, or null when there is no landing screen.
  final VoidCallback? onExit;

  /// Page key of the New dungeon form.
  static const newDungeonPageKey = ValueKey('new-dungeon');

  /// Page key of the map screen.
  static const mapPageKey = ValueKey('map');

  /// The form's title when an open dungeon reaches it with [onExit] set.
  static const settingsTitle = 'Dungeon settings';

  @override
  State<PhoneFlow> createState() => _PhoneFlowState();
}

class _PhoneFlowState extends State<PhoneFlow> {
  final _navigator = GlobalKey<NavigatorState>(debugLabel: 'PhoneFlow');

  /// Opens on the map when the session already has a dungeon the user has
  /// seen, otherwise on the form.
  late bool _showMap = DungeonScope.read(context).started;

  void _setShowMap(bool show) {
    if (!mounted || show == _showMap) return;
    setState(() => _showMap = show);
  }

  // "Start with a blank map": a new entry on an empty grid with the
  // form's grid and floors (or, without a library, the session itself),
  // and a fresh seed, so its generated name is its own.
  void _startBlank(DungeonParams draft) {
    final session = DungeonScope.read(context);
    final library = DungeonLibraryScope.read(context);
    final params =
        draft.copyWith(seed: DungeonGenerator.randomSeed(), lootNonce: 0);
    if (library != null) {
      library.startBlank(session,
          params: params, rules: session.rules, palette: session.palette);
    } else {
      session.startBlank(params);
    }
    _setShowMap(true);
  }

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    final exit = widget.onExit;
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: Navigator(
        key: _navigator,
        pages: [
          MaterialPage<void>(
            key: PhoneFlow.newDungeonPageKey,
            child: NewDungeonScreen(
              initial: session.params,
              title: exit != null && session.started
                  ? PhoneFlow.settingsTitle
                  : NewDungeonScreen.defaultTitle,
              canClose: session.started || exit != null,
              // Close shows the dungeon if there is one, else leaves.
              onClose: () =>
                  session.started || exit == null ? _setShowMap(true) : exit(),
              // "Generate with these rules" on the Rules page leaves it
              // with a new dungeon: show it.
              onHouseRules: () =>
                  openHouseRules(context, onGenerated: () => _setShowMap(true)),
              onGenerate: (draft) {
                session.generate(draft);
                _setShowMap(true);
              },
              // On an existing dungeon Generate still makes a new map; on
              // a custom one it says so.
              generateLabel: session.started && session.custom
                  ? NewDungeonScreen.newMapLabel
                  : NewDungeonScreen.defaultGenerateLabel,
              // Only a form that creates a new dungeon (first run, the
              // landing's New dungeon) offers a blank start.
              onStartBlank: session.started ? null : _startBlank,
            ),
          ),
          if (_showMap)
            MaterialPage<void>(
              key: PhoneFlow.mapPageKey,
              child: PhoneMapScreen(
                onBack: () => _setShowMap(false),
                onAllDungeons: exit,
              ),
            ),
        ],
        // A pop of the map page (system back, a back gesture) removes it
        // here; removals caused by [pages] changing find _showMap already
        // false and do nothing.
        onDidRemovePage: (page) {
          if (page.key == PhoneFlow.mapPageKey) _setShowMap(false);
        },
      ),
    );
  }
}
