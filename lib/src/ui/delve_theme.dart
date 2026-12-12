import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/models.dart';

/// Interface colors from the design's token sheet.
class DelveColors {
  DelveColors._();

  static const background = Color(0xFF0D1118);
  static const surface = Color(0xFF131924);
  static const surfaceContainer = Color(0xFF182030);
  static const surfaceSunken = Color(0xFF0F141D);
  static const outline = Color(0xFF232C3D);
  static const outlineStrong = Color(0xFF2E3950);
  static const onSurface = Color(0xFFE8ECF3);
  static const onSurfaceVariant = Color(0xFFA3ADBF);
  static const muted = Color(0xFF8792A8);

  /// Brass: primary buttons, selection, gold.
  static const primary = Color(0xFFE2A84B);
  static const onPrimary = Color(0xFF1B1408);
  static const danger = Color(0xFFF06A55);

  /// Trap marks and the boss skull on the map.
  static const trap = Color(0xFFC8412F);
}

const _rarityColors = [
  Color(0xFFB4BCCB),
  Color(0xFF57C98E),
  Color(0xFF5BA4FF),
  Color(0xFFB992FF),
  Color(0xFFFFA24C),
];

extension RarityColor on Rarity {
  /// Common grey, uncommon green, rare blue, very rare purple, legendary
  /// orange. Always pair with the rarity's name, not color alone.
  Color get color => _rarityColors[index];
}

/// Colors for one map style.
class MapPalette {
  const MapPalette({
    required this.name,
    required this.rock,
    required this.paper,
    required this.wall,
    required this.grid,
    required this.rockGrid,
    required this.selectedFloor,
  });

  final String name;
  final Color rock;
  final Color paper;
  final Color wall;

  /// Grid lines on floor.
  final Color grid;

  /// Grid lines on rock.
  final Color rockGrid;
  final Color selectedFloor;

  /// The old-school blue module map: blue rock, white rooms.
  static const classicBlue = MapPalette(
    name: 'Classic blue',
    rock: Color(0xFF2F64A8),
    paper: Color(0xFFF4F1E8),
    wall: Color(0xFF163A68),
    grid: Color(0xFFC9DAEE),
    rockGrid: Color(0x1AFFFFFF),
    selectedFloor: Color(0xFFFAEFD4),
  );

  static const parchment = MapPalette(
    name: 'Parchment',
    rock: Color(0xFF2B241E),
    paper: Color(0xFFEFE3C6),
    wall: Color(0xFF3B2A19),
    grid: Color(0xFFDCCBA5),
    rockGrid: Color(0x0DFFFFFF),
    selectedFloor: Color(0xFFF6DFAE),
  );

  /// Dark map for screens and virtual tabletops.
  static const night = MapPalette(
    name: 'Night',
    rock: Color(0xFF0E131D),
    paper: Color(0xFF273148),
    wall: Color(0xFF9DBDEB),
    grid: Color(0xFF323E58),
    rockGrid: Color(0x0AFFFFFF),
    selectedFloor: Color(0xFF3A3A52),
  );

  static const all = [classicBlue, parchment, night];
}

/// The three type families: Fraunces for names, Inter for interface text,
/// JetBrains Mono for numbers, seeds and coordinates.
///
/// The design uses Fraunces with its SOFT axis at 100. google_fonts serves
/// fixed instances, so for the soft look bundle the variable Fraunces font
/// as an asset and add `fontVariations: [FontVariation('SOFT', 100)]`.
class DelveText {
  DelveText._();

  static TextStyle display(double size, {Color color = DelveColors.onSurface}) =>
      GoogleFonts.getFont('Fraunces',
          fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1.15);

  static TextStyle mono(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = DelveColors.onSurface,
  }) =>
      GoogleFonts.getFont('JetBrains Mono',
          fontSize: size, fontWeight: weight, color: color);

  /// 11 px uppercase section label, e.g. LOOT SCORE.
  static TextStyle overline({Color color = DelveColors.muted}) =>
      GoogleFonts.getFont('Inter',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.4,
          color: color);
}

/// Material 3 theme matching the design.
ThemeData delveTheme() {
  const scheme = ColorScheme.dark(
    primary: DelveColors.primary,
    onPrimary: DelveColors.onPrimary,
    secondary: DelveColors.primary,
    onSecondary: DelveColors.onPrimary,
    surface: DelveColors.surface,
    onSurface: DelveColors.onSurface,
    onSurfaceVariant: DelveColors.onSurfaceVariant,
    outline: DelveColors.outlineStrong,
    outlineVariant: DelveColors.outline,
    error: DelveColors.danger,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: DelveColors.background,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: DelveColors.onSurface,
      displayColor: DelveColors.onSurface,
    ),
    dividerColor: DelveColors.outline,
  );
}
