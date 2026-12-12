import 'package:delve_dungeon/delve_dungeon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/session.dart';

/// Opens the phone map's "More actions" menu (the header's ⋯ button in
/// Phone-Map.dc.html): a small sheet with Copy seed, Map style and Show
/// coordinates.
Future<void> showMoreMenu(BuildContext context) {
  final session = DungeonScope.read(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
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
    barrierLabel: 'Close menu',
    builder: (context) => MoreMenu(session: session, messenger: messenger),
  );
}

TextStyle _rowLabel() => GoogleFonts.getFont('Inter',
    fontSize: 15, fontWeight: FontWeight.w500, color: DelveColors.onSurface);

/// The More actions sheet body: rows at least 52 px tall, Inter 15/500
/// labels, a 20 px leading icon where the kit has one. Built from the
/// phone sheet surface (Phone-Loot.dc.html / Phone-Room.dc.html) and the
/// kit's pills and switch; there is no artboard for the menu itself.
class MoreMenu extends StatelessWidget {
  /// The menu for [session]. [messenger] shows "Seed copied" after the
  /// sheet closes.
  const MoreMenu({super.key, required this.session, this.messenger});

  final DungeonSession session;
  final ScaffoldMessengerState? messenger;

  Future<void> _copySeed(BuildContext context) async {
    final navigator = Navigator.of(context);
    await Clipboard.setData(
        ClipboardData(text: formatSeed(session.params.seed)));
    navigator.maybePop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Seed copied')));
  }

  @override
  Widget build(BuildContext context) {
    return DelveSheetSurface(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final seed = formatSeed(session.params.seed);
          // Scrolls when a landscape phone is too short for every row.
          return SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MenuRow(
                key: const ValueKey('more-copy-seed'),
                leading: const DelveIcon(DelveIcons.copy, size: 20),
                label: 'Copy seed',
                semanticLabel: 'Copy seed $seed',
                trailing: Text(seed,
                    style: DelveText.mono(13, color: DelveColors.muted)),
                onTap: () => _copySeed(context),
              ),
              // Export goes here (a later phase).
              Semantics(
                container: true,
                explicitChildNodes: true,
                label: 'Map style',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: ExcludeSemantics(
                            child: Text('Map style', style: _rowLabel())),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final p in MapPalette.all)
                              DelvePill(
                                key: ValueKey('more-palette-${p.name}'),
                                label: p.name,
                                selected: session.palette == p,
                                onTap: () => session.setPalette(p),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _MenuRow(
                key: const ValueKey('more-coordinates'),
                label: 'Show coordinates',
                toggled: session.phoneCoordinates,
                trailing: DelveSwitchTrack(value: session.phoneCoordinates),
                onTap: () =>
                    session.setPhoneCoordinates(!session.phoneCoordinates),
              ),
              // House rules goes here (a later phase).
            ],
          ));
        },
      ),
    );
  }
}

/// One tappable menu row: optional 20 px [leading] icon, [label], optional
/// [trailing]. With [toggled] it reads as a switch.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.label,
    required this.onTap,
    this.leading,
    this.trailing,
    this.semanticLabel,
    this.toggled,
  });

  final String label;
  final VoidCallback onTap;
  final Widget? leading;
  final Widget? trailing;
  final String? semanticLabel;
  final bool? toggled;

  @override
  Widget build(BuildContext context) => DelveTapTarget(
        onTap: onTap,
        button: toggled == null,
        toggled: toggled,
        semanticLabel: semanticLabel ?? label,
        focusRadius: DelveRadii.controlLarge,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: state.pressed || state.hovered
                ? DelveColors.surfaceContainer
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(DelveRadii.controlLarge),
          ),
          child: Row(
            children: [
              IconTheme(
                data: const IconThemeData(
                    color: DelveColors.onSurfaceSoft, size: 20),
                child: SizedBox(width: 20, child: leading),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: _rowLabel())),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                trailing!,
              ],
            ],
          ),
        ),
      );
}
