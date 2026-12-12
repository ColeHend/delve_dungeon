import 'package:flutter/material.dart';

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
/// through to the app, which leaves.
class PhoneFlow extends StatefulWidget {
  /// The flow; it reads the session from [DungeonScope].
  const PhoneFlow({super.key});

  /// Page key of the New dungeon form.
  static const newDungeonPageKey = ValueKey('new-dungeon');

  /// Page key of the map screen.
  static const mapPageKey = ValueKey('map');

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

  @override
  Widget build(BuildContext context) {
    final session = DungeonScope.of(context);
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: Navigator(
        key: _navigator,
        pages: [
          MaterialPage<void>(
            key: PhoneFlow.newDungeonPageKey,
            child: NewDungeonScreen(
              initial: session.params,
              canClose: session.started,
              onClose: () => _setShowMap(true),
              // "Generate with these rules" on the Rules page leaves it
              // with a new dungeon: show it.
              onHouseRules: () =>
                  openHouseRules(context, onGenerated: () => _setShowMap(true)),
              onGenerate: (draft) {
                session.generate(draft);
                _setShowMap(true);
              },
            ),
          ),
          if (_showMap)
            MaterialPage<void>(
              key: PhoneFlow.mapPageKey,
              child: PhoneMapScreen(onBack: () => _setShowMap(false)),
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
