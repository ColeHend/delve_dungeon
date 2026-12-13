import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dungeon_generator.dart';
import '../delve_icons.dart';
import '../delve_theme.dart';
import 'focus_ring.dart';

/// The seed button in the desktop header (Main.dc.html line 44): 36 px r10,
/// padding 0 12, #2E3950 border on #131924, mono 12.5 "Seed" in #8792A8,
/// the seed in #C9D0DC and a 15 px copy icon, gap 8.
///
/// Tapping copies [formatSeed] of the seed to the clipboard and shows a
/// "Seed copied" snack bar.
///
/// With [edited] (the map has hand edits, Floors-Details.dc.html) the chip
/// adds a brass "· edited" after the seed and says so in its name and
/// tooltip: the seed alone no longer rebuilds the map.
class SeedChip extends StatelessWidget {
  /// A chip for [seed]. [onCopied] runs after the clipboard write.
  const SeedChip(
      {super.key, required this.seed, this.onCopied, this.edited = false});

  final int seed;
  final VoidCallback? onCopied;

  /// Whether the map has been edited by hand since it was generated.
  final bool edited;

  /// Tooltip of an [edited] chip (Main-Floors.dc.html).
  static const editedTooltip =
      "Copy seed. The map has hand edits, so the seed alone won't rebuild it.";

  /// The accessible name: "Copy seed 77FB FDAE" (", map edited" when
  /// [edited]). The visible middle dot is left out; screen readers read it
  /// as "middle dot".
  static String semanticLabelFor(int seed, {bool edited = false}) =>
      'Copy seed ${formatSeed(seed).replaceAll('·', ' ')}'
      '${edited ? ', map edited' : ''}';

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: formatSeed(seed)));
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Seed copied')));
    onCopied?.call();
  }

  @override
  Widget build(BuildContext context) {
    final text = formatSeed(seed);
    return DelveTapTarget(
      onTap: () => _copy(context),
      semanticLabel: semanticLabelFor(seed, edited: edited),
      tooltip: edited ? editedTooltip : 'Copy seed',
      focusRadius: DelveRadii.control,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: DelveColors.surface,
          borderRadius: BorderRadius.circular(DelveRadii.control),
          border: Border.all(color: DelveColors.outlineStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Seed', style: DelveText.mono(12.5, color: DelveColors.muted)),
            const SizedBox(width: 8),
            Text(text,
                style: DelveText.mono(12.5, color: DelveColors.onSurfaceSoft)),
            if (edited) ...[
              const SizedBox(width: 8),
              Text('·\u00a0edited',
                  style: DelveText.mono(12.5, color: DelveColors.primary)),
            ],
            const SizedBox(width: 8),
            const DelveIcon(DelveIcons.copy,
                size: 15, color: DelveColors.onSurfaceSoft),
          ],
        ),
      ),
    );
  }
}
