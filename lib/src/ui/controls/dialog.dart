import 'package:flutter/material.dart';

import '../delve_theme.dart';
import 'kit_style.dart';

/// The design's centred dialog card (Landing-Rename.dc.html,
/// Landing-Delete.dc.html, Phone-Landing-Rename.dc.html,
/// Phone-Landing-Delete.dc.html; the same card as the paste dialog's).
///
/// At most 420 wide with 24 px around it (342 wide on a 390 phone),
/// padding 24, #131924, r16, a 1 px #2E3950 border and the dialog shadow.
/// The [title] is Fraunces 20/700 at line height 1.15 and is announced as
/// a header; the route is named after it. Under it, either:
///
/// * [body]: 10 px gap, then Inter 14/1.45 #A3ADBF text (the delete
///   confirmation), or
/// * [content]: 16 px gap, then any widget (the rename field);
///
/// then 22 px and the [actions] in a row that wraps and is aligned right,
/// 8 px apart. The card stays above the on-screen keyboard (the route is
/// padded by `MediaQuery.viewInsets`, as Material's Dialog is) and scrolls
/// when it is taller than the room left (large text, a phone in landscape,
/// the keyboard open).
///
/// Show it with [showDelveDialog], which puts the #05080C 62 % scrim
/// behind it.
class DelveDialog extends StatelessWidget {
  /// A dialog titled [title] with [actions] (usually a [DelveOutlinedButton]
  /// Cancel and a brass or danger button). Give [body] text or a [content]
  /// widget, or neither.
  const DelveDialog({
    super.key,
    required this.title,
    this.body,
    this.content,
    required this.actions,
  }) : assert(body == null || content == null, 'body or content, not both');

  /// The heading, and the route's name for screen readers.
  final String title;

  /// Explanatory text under the title.
  final String? body;

  /// A widget under the title, in place of [body].
  final Widget? content;

  /// The buttons, in reading order (the last one sits at the right).
  final List<Widget> actions;

  /// Gap between the title and [body].
  static const double bodyGap = 10;

  /// Gap between the title and [content].
  static const double contentGap = 16;

  /// Gap above the actions.
  static const double actionsGap = 22;

  /// Widest the card gets.
  static const double maxWidth = 420;

  /// How long the card takes to move when the keyboard opens or closes.
  static const Duration insetDuration = Duration(milliseconds: 100);

  @override
  Widget build(BuildContext context) => AnimatedPadding(
        // The keyboard: showDialog's SafeArea covers only the padding.
        padding: MediaQuery.viewInsetsOf(context),
        duration: insetDuration,
        curve: Curves.decelerate,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeLeft: true,
          removeTop: true,
          removeRight: true,
          removeBottom: true,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxWidth),
                child: Material(
                  type: MaterialType.transparency,
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: title,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: DelveColors.surface,
                        borderRadius:
                            BorderRadius.circular(DelveRadii.cardLarge),
                        border: Border.all(color: DelveColors.outlineStrong),
                        boxShadow: DelveShadows.dialog,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(title, style: DelveText.display(20)),
                          ),
                          if (body != null) ...[
                            const SizedBox(height: bodyGap),
                            Text(
                              body!,
                              style: kitInter(14,
                                  height: 1.45,
                                  color: DelveColors.onSurfaceVariant),
                            ),
                          ],
                          if (content != null) ...[
                            const SizedBox(height: contentGap),
                            content!,
                          ],
                          const SizedBox(height: actionsGap),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: actions,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Shows the dialog [builder] makes (usually a [DelveDialog]) over the
/// design's scrim (#05080C at 62 %). Tapping the scrim or pressing Escape
/// closes it with null.
Future<T?> showDelveDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) =>
    showDialog<T>(
      context: context,
      barrierColor: DelveColors.scrim,
      barrierLabel: 'Close',
      builder: builder,
    );
