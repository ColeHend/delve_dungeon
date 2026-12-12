import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// The square icon button sizes in the artboards.
enum DelveIconButtonSize {
  /// [phone] under phone density, [toolbar] under desktop density.
  auto,

  /// 44 x 44 r12, 20 px icon: phone header and sheet buttons (Close, Back,
  /// Regenerate, More actions).
  phone,

  /// 36 x 34 r8, 18 px icon: desktop toolbar tools, Undo, Redo
  /// (Main.dc.html lines 37-41).
  toolbar,

  /// 32 x 32 r7, 15 px icon: desktop zoom buttons (Main.dc.html lines
  /// 127-129) and the Rules page's remove buttons.
  zoom,

  /// 44 x 44 r12, 20 px icon: the phone tool dock (Phone-Map.dc.html lines
  /// 43-48).
  dock,
}

/// A borderless square icon button (Phone-Map header, Phone-Loot /
/// Phone-Room close, Main toolbar and zoom).
///
/// Default icon color #C9D0DC; [brass] makes it #E2A84B (Regenerate);
/// [selected] gives a #232C3D fill with a brass icon (current map tool).
/// [expanded] true (a menu button whose menu is open, the landing card's
/// kebab in Landing-Actions.dc.html) gives a #1B2332 fill with a #E8ECF3
/// icon. Its accessible name is [tooltip] unless [semanticLabel] is given.
class DelveIconButton extends StatelessWidget {
  /// An icon button showing [icon] (usually a [DelveIcon]; it is sized and
  /// colored for you).
  ///
  /// [color] overrides the resting icon color (the tool palette and
  /// Undo / Redo use #A3ADBF, Rules remove buttons #8792A8). [selectable]
  /// reports a selected / not selected state to accessibility even when
  /// [selected] is false (toolbar tools, `aria-pressed`). [expanded], when
  /// non-null, reports a menu button's open state (`aria-expanded`).
  const DelveIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.brass = false,
    this.selected = false,
    this.size = DelveIconButtonSize.auto,
    this.color,
    this.semanticLabel,
    this.semanticHint,
    this.selectable = false,
    this.expanded,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool brass;
  final bool selected;
  final DelveIconButtonSize size;
  final Color? color;
  final String? semanticLabel;

  /// Read after the name, e.g. why a disabled tool is unavailable (its
  /// tooltip is not read, so the reason goes here too).
  final String? semanticHint;
  final bool selectable;

  /// Whether the menu this button opens is open; null for a plain button.
  final bool? expanded;

  /// Resolves [DelveIconButtonSize.auto] against the ambient density.
  static DelveIconButtonSize resolve(
      BuildContext context, DelveIconButtonSize size) {
    if (size != DelveIconButtonSize.auto) return size;
    return DelveDensity.of(context).isDesktop
        ? DelveIconButtonSize.toolbar
        : DelveIconButtonSize.phone;
  }

  @override
  Widget build(BuildContext context) {
    final s = resolve(context, size);
    final (Size box, double radius, double iconSize) = switch (s) {
      DelveIconButtonSize.toolbar => (const Size(36, 34), DelveRadii.small, 18),
      DelveIconButtonSize.zoom => (
          const Size.square(32),
          DelveRadii.toggleDesktop,
          15
        ),
      _ => (const Size.square(44), DelveRadii.controlLarge, 20),
    };
    final open = expanded ?? false;
    final fg = selected || brass
        ? DelveColors.primary
        : open
            ? DelveColors.onSurface
            : (color ?? DelveColors.onSurfaceSoft);
    return delveDisabledFade(
      enabled: onPressed != null,
      child: DelveTapTarget(
        onTap: onPressed,
        tooltip: tooltip,
        semanticLabel: semanticLabel ?? tooltip,
        semanticHint: semanticHint,
        selected: selectable || selected ? selected : null,
        expanded: expanded,
        focusRadius: radius,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: box.width,
          height: box.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? DelveColors.outline
                : open
                    ? DelveColors.controlRaised
                    : const Color(0x00000000),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: IconTheme(
            data: IconThemeData(color: fg, size: iconSize),
            child: icon,
          ),
        ),
      ),
    );
  }
}
