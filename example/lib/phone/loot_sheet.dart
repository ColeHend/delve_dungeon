import 'dart:math' as math;

import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';

import '../app/session.dart';

/// Opens the loot sheet over the phone map (Phone-Loot.dc.html): a modal
/// bottom sheet behind a #05080C 62 % scrim. Drag it down, tap the scrim,
/// press Close or system back to dismiss it.
Future<void> showLootSheet(BuildContext context) {
  final session = DungeonScope.read(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The surface draws its own handle; the theme's would add a second
    // one in a 48 px strip above the sheet.
    showDragHandle: false,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    barrierColor: DelveColors.scrim,
    barrierLabel: 'Close loot sheet',
    builder: (context) => LootSheet(session: session),
  );
}

/// The loot sheet body (Phone-Loot.dc.html): 712 of 844 px tall, padding
/// 8 16 20, a handle, the "Loot" heading (Fraunces 24) with Close, then the
/// scrolling [LootPanel]. Follows [session], so Reroll updates it in place.
class LootSheet extends StatelessWidget {
  /// The sheet for [session]'s dungeon.
  const LootSheet({super.key, required this.session});

  final DungeonSession session;

  /// The sheet's height in the 844 px tall artboard.
  static const double designHeight = 712;

  /// Height for a screen [screenHeight] tall with a [topInset] status bar:
  /// the artboard's share of the height, at least 24 px below the status
  /// bar.
  static double heightFor(double screenHeight, double topInset) => math.max(
      0.0,
      math.min(
          screenHeight * designHeight / 844, screenHeight - topInset - 24));

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // The route removes the top padding for useSafeArea; read the window's.
    final top = MediaQueryData.fromView(View.of(context)).padding.top;
    return SizedBox(
      height: heightFor(screen.height, top),
      child: DelveSheetSurface(
        routeName: 'Loot',
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DelveSheetHeader(
              title: 'Loot',
              onClose: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('loot-sheet-scroll'),
                child: ListenableBuilder(
                  listenable: session,
                  builder: (context, _) => LootPanel(
                    dungeon: session.dungeon,
                    rules: session.rules,
                    onReroll: session.rerollLoot,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
