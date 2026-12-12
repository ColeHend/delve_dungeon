import 'package:flutter/material.dart';

import '../delve_icons.dart';
import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// A tappable card row leading elsewhere: the phone Grid row
/// (Phone-Generate.dc.html line 74).
///
/// Min height 56, padding 8 x 14, r14, #131924 with a #232C3D border, gap
/// 12; title 15/500, subtitle mono 12.5 #8792A8, 18 px #8792A8 chevron.
class NavRow extends StatelessWidget {
  /// A row titled [title] over [subtitle].
  const NavRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => delveDisabledFade(
        enabled: onTap != null,
        child: DelveTapTarget(
          onTap: onTap,
          focusRadius: DelveRadii.card,
          builder: (context, state) => Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: DelveColors.surface,
              borderRadius: BorderRadius.circular(DelveRadii.card),
              border: Border.all(color: DelveColors.outline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: kitInter(15, weight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style:
                              DelveText.mono(12.5, color: DelveColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const DelveIcon(DelveIcons.chevronRight,
                    size: 18, color: DelveColors.muted),
              ],
            ),
          ),
        ),
      );
}
