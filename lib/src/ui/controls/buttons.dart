import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

Widget _labelWithIcon({
  required String label,
  required Widget? icon,
  required double gap,
  required double iconSize,
  required Color color,
  required TextStyle style,
  int maxLines = 1,
}) {
  final text = Text(label,
      maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
  if (icon == null) return text;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconTheme(
        data: IconThemeData(color: color, size: iconSize),
        child: icon,
      ),
      SizedBox(width: gap),
      Flexible(child: text),
    ],
  );
}

/// The brass call to action: Generate dungeon (Phone-Generate.dc.html line
/// 84, Main.dc.html line 111) and Save rules (Rules.dc.html).
///
/// Phone 52 px r14 16/700; desktop 48 px r12 15/700; [compact] 40 px r10
/// 13/700 with padding 0 16 (Save rules, the landing's "New dungeon" in
/// Landing.dc.html). Icon 20 px with gap 10; 16 px with gap 8 when
/// [compact]. Hover and press lighten to #F2C67D. The non-compact button fills the parent's
/// width when that width is bounded. Disabled at opacity .45.
///
/// The heights are minimums: at large text sizes the button grows, and
/// the non-compact label wraps to a second line rather than losing words.
class DelvePrimaryButton extends StatelessWidget {
  /// A brass button labelled [label], with an optional leading [icon]
  /// (usually a [DelveIcon]; it is sized and colored for you). [autofocus]
  /// gives it keyboard focus when its route opens (a dialog's default).
  const DelvePrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.compact = false,
    this.autofocus = false,
  });

  final String label;
  final Widget? icon;
  final VoidCallback? onPressed;
  final bool compact;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final d = DelveDensity.of(context);
    final double h = compact ? 40 : d.ctaHeight;
    final double r = compact ? DelveRadii.control : d.ctaRadius;
    final double fs = compact ? 13 : (d.isDesktop ? 15 : 16);
    final Widget button = delveDisabledFade(
      enabled: onPressed != null,
      child: DelveTapTarget(
        onTap: onPressed,
        autofocus: autofocus,
        // The brass fill lightens on hover itself.
        hoverOverlay: false,
        focusRadius: r,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: BoxConstraints(minHeight: h),
          padding:
              EdgeInsets.symmetric(horizontal: compact ? 16 : 20, vertical: 4),
          decoration: BoxDecoration(
            color: state.hovered || state.pressed
                ? DelveColors.primaryHover
                : DelveColors.primary,
            borderRadius: BorderRadius.circular(r),
          ),
          child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: _labelWithIcon(
                label: label,
                icon: icon,
                gap: compact ? 8 : 10,
                iconSize: compact ? 16 : 20,
                maxLines: compact ? 1 : 2,
                color: DelveColors.onPrimary,
                style: kitInter(fs,
                    weight: FontWeight.w700, color: DelveColors.onPrimary),
              )),
        ),
      ),
    );
    if (compact) return button;
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedWidth
          ? SizedBox(width: constraints.maxWidth, child: button)
          : button,
    );
  }
}

/// A transparent bordered button: Reroll (Phone-Loot.dc.html), Reset to
/// defaults (Rules.dc.html), and with [small] the desktop Reroll items
/// (Main.dc.html line 204).
///
/// 40 px r10, padding 0 12, #2E3950 border, #C9D0DC 13/600, 15 px icon with
/// gap 6. [small]: 30 px r8, padding 0 10, 12/600, 14 px icon. [large]: the
/// phone landing's "Open share code" (Phone-Landing.dc.html), 48 px r12,
/// padding 0 16, 14/600, sized to sit under the 52 px brass button; give
/// it a full-width parent to stretch it as there.
///
/// The heights are minimums: at large text sizes the button grows.
class DelveOutlinedButton extends StatelessWidget {
  /// An outlined button labelled [label] with an optional leading [icon].
  /// [semanticLabel] replaces the label for screen readers; [autofocus]
  /// focuses it when its route opens. [small] and [large] pick the size
  /// (not both).
  const DelveOutlinedButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.small = false,
    this.large = false,
    this.semanticLabel,
    this.autofocus = false,
  }) : assert(!(small && large), 'pick one size');

  final String label;
  final Widget? icon;
  final VoidCallback? onPressed;
  final bool small;
  final bool large;
  final String? semanticLabel;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final r = small
        ? DelveRadii.small
        : large
            ? DelveRadii.controlLarge
            : DelveRadii.control;
    return delveDisabledFade(
      enabled: onPressed != null,
      child: DelveTapTarget(
        onTap: onPressed,
        semanticLabel: semanticLabel,
        autofocus: autofocus,
        focusRadius: r,
        builder: (context, state) => Container(
          constraints: BoxConstraints(
              minHeight: small
                  ? 30
                  : large
                      ? 48
                      : 40),
          padding: EdgeInsets.symmetric(
              horizontal: small
                  ? 10
                  : large
                      ? 16
                      : 12,
              vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            border: Border.all(color: DelveColors.outlineStrong),
          ),
          child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: _labelWithIcon(
                label: label,
                icon: icon,
                gap: 6,
                iconSize: small ? 14 : 15,
                color: DelveColors.onSurfaceSoft,
                style: kitInter(
                    small
                        ? 12
                        : large
                            ? 14
                            : 13,
                    weight: FontWeight.w600,
                    color: DelveColors.onSurfaceSoft),
              )),
        ),
      ),
    );
  }
}

/// The solid red button that confirms something that cannot be undone:
/// Delete in the landing's delete dialog (Landing-Delete.dc.html,
/// Phone-Landing-Delete.dc.html).
///
/// 40 px r10, padding 0 16, #F06A55 fill with #1B1408 13/700 text (about
/// 5.9:1). The design draws no hover colour, so hover shows the kit's 6 %
/// brass wash like the other controls. The height is a minimum. Disabled at
/// opacity .45.
class DelveDangerButton extends StatelessWidget {
  /// A danger button labelled [label]. [autofocus] focuses it when its
  /// route opens (the delete dialog focuses Cancel instead).
  const DelveDangerButton({
    super.key,
    required this.label,
    this.onPressed,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onPressed != null,
        child: DelveTapTarget(
          onTap: onPressed,
          autofocus: autofocus,
          focusRadius: DelveRadii.control,
          builder: (context, state) => Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            decoration: BoxDecoration(
              color: DelveColors.danger,
              borderRadius: BorderRadius.circular(DelveRadii.control),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitInter(13,
                      weight: FontWeight.w700, color: DelveColors.onPrimary)),
            ),
          ),
        ),
      );
}

/// The raised header button: Export (Main.dc.html line 45).
///
/// 36 px r10, padding 0 14, #1B2332 fill, #2E3950 border, #E8ECF3 13/600,
/// 16 px icon with gap 8.
class DelveRaisedButton extends StatelessWidget {
  /// A raised button labelled [label] with an optional leading [icon].
  /// [expanded], when non-null, reports a menu button's open state to
  /// screen readers.
  const DelveRaisedButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.expanded,
  });

  final String label;
  final Widget? icon;
  final VoidCallback? onPressed;
  final bool? expanded;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onPressed != null,
        child: DelveTapTarget(
          onTap: onPressed,
          expanded: expanded,
          focusRadius: DelveRadii.control,
          builder: (context, state) => Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: DelveColors.controlRaised,
              borderRadius: BorderRadius.circular(DelveRadii.control),
              border: Border.all(color: DelveColors.outlineStrong),
            ),
            child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: _labelWithIcon(
                  label: label,
                  icon: icon,
                  gap: 8,
                  iconSize: 16,
                  color: DelveColors.onSurface,
                  style: kitInter(13, weight: FontWeight.w600),
                )),
          ),
        ),
      );
}

/// The small brass dice beside the Rooms label (Main.dc.html line 70):
/// 28 x 24 r7, #2E3950 border on #182030, 15 px dice icon.
class DelveDiceButton extends StatelessWidget {
  /// A dice button showing [tooltip] ("Roll in range"). [semanticLabel]
  /// is its accessible name, defaulting to [tooltip]; the design uses
  /// "Roll a room count in range".
  const DelveDiceButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
    this.semanticLabel,
  });

  final VoidCallback? onPressed;
  final String tooltip;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onPressed != null,
        child: DelveTapTarget(
          onTap: onPressed,
          tooltip: tooltip,
          semanticLabel: semanticLabel ?? tooltip,
          focusRadius: DelveRadii.toggleDesktop,
          builder: (context, state) => Container(
            width: 28,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DelveColors.surfaceContainer,
              borderRadius: BorderRadius.circular(DelveRadii.toggleDesktop),
              border: Border.all(color: DelveColors.outlineStrong),
            ),
            child: const DelveIcon(DelveIcons.dice,
                size: 15, color: DelveColors.primary),
          ),
        ),
      );
}
