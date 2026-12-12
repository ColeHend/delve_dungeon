import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'focus_ring.dart';
import 'kit_style.dart';

/// The danger-tinted warning under the desktop grid inputs ("Only 6 of 8
/// rooms fit on this grid.", Main.dc.html lines 104-107).
///
/// Padding 10 x 12, r10, danger at 10 % fill and 35 % border, 12.5/1.4
/// #F5B7AC text, gap 8, and an optional 30 px r8 action button (danger at
/// 50 % border, #F7C6BD 12/600, padding 0 10).
class DangerCallout extends StatelessWidget {
  /// A warning reading [message], with an [actionLabel] button when both it
  /// and [onAction] are given.
  const DangerCallout({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: DelveColors.dangerTint,
        borderRadius: BorderRadius.circular(DelveRadii.control),
        border: Border.all(color: DelveColors.dangerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message,
              style:
                  kitInter(12.5, height: 1.4, color: DelveColors.dangerText)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 8),
            DelveTapTarget(
              onTap: onAction,
              focusRadius: DelveRadii.small,
              builder: (context, state) => Container(
                constraints: const BoxConstraints(minHeight: 30),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(DelveRadii.small),
                  border: Border.all(
                      color: DelveColors.danger.withValues(alpha: 0.5)),
                ),
                child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(actionLabel!,
                        style: kitInter(12,
                            weight: FontWeight.w600,
                            color: DelveColors.dangerTextStrong))),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
