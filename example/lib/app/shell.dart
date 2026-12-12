import 'package:flutter/widgets.dart';

import '../phone/phone_flow.dart';

/// Window width at which the app switches from the phone flow
/// (Phone-*.dc.html, 390 wide artboards) to the desktop editor
/// (Main.dc.html).
const double kDesktopBreakpoint = 840;

/// Windows shorter than this use the phone flow at any width: a phone in
/// landscape is up to ~930 wide but at most ~430 tall (844x390 is the
/// reference), and the desktop editor needs more height than that.
const double kPhoneMaxHeight = 500;

/// Whether a window of [size] gets the phone flow (and phone density)
/// rather than the desktop editor: narrower than [kDesktopBreakpoint], or
/// shorter than [kPhoneMaxHeight] (a phone in landscape). main.dart picks
/// the theme density with the same rule.
bool usesPhoneLayout(Size size) =>
    size.width < kDesktopBreakpoint || size.height < kPhoneMaxHeight;

/// Picks the layout by available size ([usesPhoneLayout]): the [PhoneFlow]
/// on phones, [desktop] otherwise.
///
/// Each branch is rebuilt from the session when the window crosses the
/// breakpoint; the session holds everything that matters (the phone flow
/// reopens on the map once a dungeon has been seen).
class DelveShell extends StatelessWidget {
  /// A shell showing [desktop] on wide windows.
  const DelveShell({super.key, required this.desktop});

  /// Builds the desktop layout.
  final WidgetBuilder desktop;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => usesPhoneLayout(constraints.biggest)
            ? const PhoneFlow()
            : desktop(context),
      );
}
