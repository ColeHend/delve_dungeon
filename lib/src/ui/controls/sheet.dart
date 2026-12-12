import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'icon_button.dart';

/// The phone bottom-sheet body (Phone-Loot.dc.html, Phone-Room.dc.html and
/// the peeking loot sheet in Phone-Map.dc.html line 50).
///
/// Top corners r22, #131924, a 1 px #2E3950 top edge, a drop shadow, and a
/// 40 x 5 r3 #3A4458 drag handle 12 px above [child]. The bottom padding
/// grows by the device's bottom inset.
class DelveSheetSurface extends StatelessWidget {
  /// A sheet around [child]. Use [DelveShadows.peek] for the peeking sheet.
  ///
  /// [routeName] names a modal sheet for screen readers ("Loot"), read
  /// when it opens; without it a modal bottom sheet is announced as
  /// "Dialog".
  const DelveSheetSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 20),
    this.shadow = DelveShadows.sheet,
    this.handle = true,
    this.routeName,
  });

  final Widget child;
  final EdgeInsets padding;
  final List<BoxShadow> shadow;
  final bool handle;
  final String? routeName;

  static const _top = BorderRadius.vertical(top: Radius.circular(22));

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    // The outer box is the 1 px top edge: the surface sits 1 px lower
    // inside it, so the edge shows along the top and thins out round the
    // corners, as a CSS border-top on a rounded box does.
    final Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: DelveColors.outlineStrong,
        borderRadius: _top,
        boxShadow: shadow,
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: DelveColors.surface,
            borderRadius: _top,
          ),
          child: Padding(
            padding: padding.copyWith(bottom: padding.bottom + bottomInset),
            child: LayoutBuilder(
                builder: (context, constraints) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (handle) ...[
                          Center(
                            child: Container(
                              width: 40,
                              height: 5,
                              decoration: BoxDecoration(
                                color: DelveColors.handle,
                                borderRadius:
                                    BorderRadius.circular(DelveRadii.handle),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // A sheet given a fixed height lets [child] fill the rest;
                        // an unbounded one sizes to it.
                        if (constraints.hasBoundedHeight)
                          Flexible(child: child)
                        else
                          child,
                      ],
                    )),
          ),
        ),
      ),
    );
    if (routeName == null) return surface;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: routeName,
      child: surface,
    );
  }
}

/// A sheet's title row: a Fraunces heading and a 44 px close button
/// (Phone-Loot.dc.html "Loot" + "Close"; Phone-Room.dc.html "Close room").
class DelveSheetHeader extends StatelessWidget {
  /// A header reading [title] (24 px Fraunces unless [titleStyle] is
  /// given) with a close button labelled [closeLabel]. [leading] sits
  /// before the title with a 12 px gap (the room-number tile).
  const DelveSheetHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.titleStyle,
    this.closeLabel = 'Close',
    this.leading,
  });

  final String title;
  final VoidCallback onClose;
  final TextStyle? titleStyle;
  final String closeLabel;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle ?? DelveText.sheetTitle(),
              ),
            ),
          ),
          DelveIconButton(
            icon: const DelveIcon(DelveIcons.close),
            tooltip: closeLabel,
            size: DelveIconButtonSize.phone,
            onPressed: onClose,
          ),
        ],
      );
}
