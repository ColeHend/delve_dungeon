import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';

import '../delve_theme.dart';

/// Inter at an exact size and weight. google_fonts registers one family per
/// weight, so a weight change needs a fresh style rather than `copyWith`.
/// Only the bundled weights (400, 500, 600, 700) may be asked for.
TextStyle kitInter(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = DelveColors.onSurface,
  double? height,
}) =>
    GoogleFonts.getFont('Inter',
        fontSize: size, fontWeight: weight, color: color, height: height);

/// Which artboard family a [DelveDensity] stands for.
extension DelveDensityKind on DelveDensity {
  /// True for [DelveDensity.desktop] (the Main and Rules artboards), false
  /// for the phone artboards.
  bool get isDesktop => ctaHeight < 50;
}
