import 'dart:ui' show FontVariation, lerpDouble;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/models.dart';

/// Interface colors from the design's token sheet and artboards.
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

  /// Desktop header and the phone's sticky footer.
  static const bar = Color(0xFF10151F);

  /// Phone header and footer rules, the map well's border.
  static const hairline = Color(0xFF1D2534);

  /// Raised controls: Export button, current nav link, tooltips, snack bars.
  static const controlRaised = Color(0xFF1B2332);

  /// The selected segment of a DM view / Players style toggle.
  static const segmentSelected = Color(0xFF2A3448);

  /// Bottom-sheet drag handle, dead-end ladder hatching, dashed borders.
  static const handle = Color(0xFF3A4458);

  /// Secondary text on controls: outlined buttons, unselected chips, icons.
  static const onSurfaceSoft = Color(0xFFC9D0DC);

  /// Background of an ordinary loot row.
  static const itemRow = Color(0xFF161D2A);

  /// The dark well the map sits in, and code blocks.
  static const mapWell = Color(0xFF0A0E14);

  /// Brass hover and gold highlights.
  static const primaryHover = Color(0xFFF2C67D);

  /// The 6 % brass wash a hovered control shows on desktop (the theme's
  /// hover overlay; DelveTapTarget paints it over custom controls).
  static const hoverOverlay = Color(0x0FE2A84B);

  /// Secondary text on a brass fill (the room range under S M L H G).
  static const onPrimaryMuted = Color(0xFF4A3510);

  /// The gem of a removed top prize (dead end).
  static const disabledGem = Color(0xFF4A5570);

  /// Map coordinate labels (A B C / 1 2 3).
  static const coordinate = Color(0xFF7C879D);

  /// Outline around loot pins on the map.
  static const pinOutline = Color(0xFF0F1E33);

  /// Door glyphs and the night map's walls.
  static const doorGlyph = Color(0xFF9DBDEB);

  /// Fill of the top-prize row: brass at 7 %.
  static const primaryTint = Color(0x12E2A84B);

  /// Border of the top-prize row and card: brass at 40 %.
  static const primaryBorder = Color(0x66E2A84B);

  /// Glow around the selected room on the map: brass at 28 %.
  static const selectionGlow = Color(0x47E2A84B);

  /// Fill of the "rooms did not fit" warning: danger at 10 %.
  static const dangerTint = Color(0x1AF06A55);

  /// Border of the warning: danger at 35 %.
  static const dangerBorder = Color(0x59F06A55);

  /// Warning text.
  static const dangerText = Color(0xFFF5B7AC);

  /// Text of the warning's action button.
  static const dangerTextStrong = Color(0xFFF7C6BD);

  /// Modal barrier behind bottom sheets: rgba(5, 8, 12, .62).
  static const scrim = Color(0x9E05080C);

  /// Border of the empty selection card's tile (Main-Draw.dc.html).
  static const emptyTileBorder = Color(0xFF3A4660);

  /// The dots between the desktop tool hint's parts (Main-Draw.dc.html).
  static const hintSeparator = Color(0xFF5C6780);
}

/// Corner radii used in the design, named by their main use.
class DelveRadii {
  DelveRadii._();

  /// Map trap and secret-door markers, the loot ladder's needle.
  static const double marker = 2;

  /// Sheet drag handle, loot ladder segments.
  static const double handle = 3;

  /// Map selection outline, room-number labels, legend swatches.
  static const double mapLabel = 4;

  /// Room badge (R4) on a loot row.
  static const double badge = 6;

  /// Desktop toggle segments and zoom buttons, the small roll button.
  static const double toggleDesktop = 7;

  /// Desktop toolbar tools, 30 px outlined buttons, door chips.
  static const double small = 8;

  /// Phone toggle segments, desktop size segments, desktop nav links.
  static const double toggle = 9;

  /// Desktop controls: steppers, inputs, outlined buttons, toggle tracks.
  static const double control = 10;

  /// Phone size segments, the room-number tile in the room sheet.
  static const double segment = 11;

  /// Phone controls and icon buttons, list rows, the desktop CTA.
  static const double controlLarge = 12;

  /// Desktop cards and map well, phone CTA and size-segment track.
  static const double card = 14;

  /// Phone cards, Rules page cards, the phone tool palette.
  static const double cardLarge = 16;

  /// Top corners of a bottom sheet.
  static const double sheet = 22;

  /// Chips and switches.
  static const double pill = 999;
}

/// Drop shadows from the design.
class DelveShadows {
  DelveShadows._();

  /// The map on the desktop editor.
  static const mapDesktop = [
    BoxShadow(color: Color(0x80000000), offset: Offset(0, 14), blurRadius: 40),
  ];

  /// The map on a phone.
  static const mapPhone = [
    BoxShadow(color: Color(0x80000000), offset: Offset(0, 12), blurRadius: 34),
  ];

  /// An open bottom sheet.
  static const sheet = [
    BoxShadow(color: Color(0x80000000), offset: Offset(0, -12), blurRadius: 34),
  ];

  /// A centred dialog card: the sheet's depth, cast downward.
  static const dialog = [
    BoxShadow(color: Color(0x80000000), offset: Offset(0, 12), blurRadius: 34),
  ];

  /// The peeking loot sheet under the phone map.
  static const peek = [
    BoxShadow(color: Color(0x73000000), offset: Offset(0, -10), blurRadius: 30),
  ];
}

/// Opacities the design applies to whole controls.
class DelveOpacity {
  DelveOpacity._();

  /// A disabled row or control (e.g. a modifier that does not apply).
  static const double disabled = 0.45;
}

/// Control sizes that differ between the phone and desktop layouts.
///
/// Registered on the theme by [delveTheme]; read it with
/// `Theme.of(context).extension<DelveDensity>()!`.
@immutable
class DelveDensity extends ThemeExtension<DelveDensity> {
  const DelveDensity({
    required this.segmentHeight,
    required this.stepperButton,
    required this.stepperValueHeight,
    required this.pillHeight,
    required this.ctaHeight,
    required this.ctaRadius,
    required this.switchSize,
    required this.switchKnob,
    required this.toggleHeight,
    required this.toggleRadius,
    required this.trackRadius,
    required this.controlRadius,
    required this.cardRadius,
    required this.iconButton,
    required this.iconButtonRadius,
  });

  /// Phone artboards (Phone-Generate, Phone-Map, Phone-Room, Phone-Loot).
  static const phone = DelveDensity(
    segmentHeight: 48,
    stepperButton: Size(44, 48),
    stepperValueHeight: 48,
    pillHeight: 40,
    ctaHeight: 52,
    ctaRadius: 14,
    switchSize: Size(44, 26),
    switchKnob: 20,
    toggleHeight: 36,
    toggleRadius: 9,
    trackRadius: 12,
    controlRadius: 12,
    cardRadius: 16,
    iconButton: 44,
    iconButtonRadius: 12,
  );

  /// The desktop editor (Main).
  static const desktop = DelveDensity(
    segmentHeight: 44,
    stepperButton: Size(34, 40),
    stepperValueHeight: 40,
    pillHeight: 34,
    ctaHeight: 48,
    ctaRadius: 12,
    switchSize: Size(34, 20),
    switchKnob: 16,
    toggleHeight: 32,
    toggleRadius: 7,
    trackRadius: 10,
    controlRadius: 10,
    cardRadius: 14,
    iconButton: 36,
    iconButtonRadius: 8,
  );

  /// The density registered on the nearest [Theme] (see [delveTheme]), or
  /// [phone] when the theme has none.
  static DelveDensity of(BuildContext context) =>
      Theme.of(context).extension<DelveDensity>() ?? phone;

  /// Height of one size segment (S M L H G).
  final double segmentHeight;

  /// The minus / plus buttons beside a stepper's value.
  final Size stepperButton;
  final double stepperValueHeight;

  /// Danger chips.
  final double pillHeight;

  /// The Generate button.
  final double ctaHeight;
  final double ctaRadius;

  /// Modifier switch track and knob.
  final Size switchSize;
  final double switchKnob;

  /// One segment of a DM view / Players toggle, and its corner radius.
  final double toggleHeight;
  final double toggleRadius;

  /// The track around toggle segments.
  final double trackRadius;

  /// Steppers, inputs and other boxed controls.
  final double controlRadius;
  final double cardRadius;

  /// Square icon buttons (close, back, zoom, toolbar tools).
  final double iconButton;

  /// Corner radius of those icon buttons: 12 on phone (44x44), 8 for the
  /// desktop toolbar tools (36x34). The desktop zoom buttons use
  /// [DelveRadii.toggleDesktop] instead.
  final double iconButtonRadius;

  @override
  DelveDensity copyWith({
    double? segmentHeight,
    Size? stepperButton,
    double? stepperValueHeight,
    double? pillHeight,
    double? ctaHeight,
    double? ctaRadius,
    Size? switchSize,
    double? switchKnob,
    double? toggleHeight,
    double? toggleRadius,
    double? trackRadius,
    double? controlRadius,
    double? cardRadius,
    double? iconButton,
    double? iconButtonRadius,
  }) =>
      DelveDensity(
        segmentHeight: segmentHeight ?? this.segmentHeight,
        stepperButton: stepperButton ?? this.stepperButton,
        stepperValueHeight: stepperValueHeight ?? this.stepperValueHeight,
        pillHeight: pillHeight ?? this.pillHeight,
        ctaHeight: ctaHeight ?? this.ctaHeight,
        ctaRadius: ctaRadius ?? this.ctaRadius,
        switchSize: switchSize ?? this.switchSize,
        switchKnob: switchKnob ?? this.switchKnob,
        toggleHeight: toggleHeight ?? this.toggleHeight,
        toggleRadius: toggleRadius ?? this.toggleRadius,
        trackRadius: trackRadius ?? this.trackRadius,
        controlRadius: controlRadius ?? this.controlRadius,
        cardRadius: cardRadius ?? this.cardRadius,
        iconButton: iconButton ?? this.iconButton,
        iconButtonRadius: iconButtonRadius ?? this.iconButtonRadius,
      );

  @override
  DelveDensity lerp(DelveDensity? other, double t) {
    if (other == null) return this;
    double d(double a, double b) => lerpDouble(a, b, t)!;
    return DelveDensity(
      segmentHeight: d(segmentHeight, other.segmentHeight),
      stepperButton: Size.lerp(stepperButton, other.stepperButton, t)!,
      stepperValueHeight: d(stepperValueHeight, other.stepperValueHeight),
      pillHeight: d(pillHeight, other.pillHeight),
      ctaHeight: d(ctaHeight, other.ctaHeight),
      ctaRadius: d(ctaRadius, other.ctaRadius),
      switchSize: Size.lerp(switchSize, other.switchSize, t)!,
      switchKnob: d(switchKnob, other.switchKnob),
      toggleHeight: d(toggleHeight, other.toggleHeight),
      toggleRadius: d(toggleRadius, other.toggleRadius),
      trackRadius: d(trackRadius, other.trackRadius),
      controlRadius: d(controlRadius, other.controlRadius),
      cardRadius: d(cardRadius, other.cardRadius),
      iconButton: d(iconButton, other.iconButton),
      iconButtonRadius: d(iconButtonRadius, other.iconButtonRadius),
    );
  }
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
/// Inter and JetBrains Mono come through google_fonts (static files bundled
/// in assets/google_fonts). Fraunces is the variable font bundled as the
/// package font `DelveFraunces` (assets/fonts), so its SOFT axis can sit at
/// 100 as in the design.
class DelveText {
  DelveText._();

  /// Inter's CSS `line-height: normal`: (ascender + descender) / em of the
  /// bundled files. The artboards set no line height on most text, so this
  /// is what their rows are built from. Flutter has no "normal": a null
  /// height in the theme is filled from Material's typography (1.43), so
  /// the theme spells this out.
  static const double interNormal = 1.21;

  /// JetBrains Mono's CSS `line-height: normal`, as [interNormal].
  static const double monoNormal = 1.32;

  /// Fraunces at SOFT 100. The optical-size axis follows the font size, as
  /// browsers do automatically and Flutter does not.
  static TextStyle display(
    double size, {
    Color color = DelveColors.onSurface,
    FontWeight weight = FontWeight.w700,
  }) =>
      TextStyle(
        fontFamily: 'DelveFraunces',
        package: 'delve_dungeon',
        fontSize: size,
        fontWeight: weight,
        height: 1.15,
        color: color,
        fontVariations: [
          FontVariation('wght', weight.value.toDouble()),
          const FontVariation('SOFT', 100),
          FontVariation('opsz', size.clamp(9, 144).toDouble()),
        ],
      );

  /// Page heading, e.g. "House rules" (32, tighter 1.1 leading).
  static TextStyle pageTitle({Color color = DelveColors.onSurface}) =>
      display(32, color: color).copyWith(height: 1.1);

  /// The dungeon's name above the desktop map (28).
  static TextStyle dungeonTitle({Color color = DelveColors.onSurface}) =>
      display(28, color: color);

  /// Bottom-sheet heading, e.g. the loot sheet's dungeon name (24).
  static TextStyle sheetTitle({Color color = DelveColors.onSurface}) =>
      display(24, color: color);

  /// "Delve" in the desktop header (22).
  static TextStyle wordmark({Color color = DelveColors.onSurface}) =>
      display(22, color: color);

  /// Room name in the room sheet (21).
  static TextStyle roomTitle({Color color = DelveColors.onSurface}) =>
      display(21, color: color);

  /// Dungeon name in a phone header (18).
  static TextStyle headerTitle({Color color = DelveColors.onSurface}) =>
      display(18, color: color);

  /// Dungeon name in the phone map header, which shares its row with
  /// actions (16).
  static TextStyle headerTitleSmall({Color color = DelveColors.onSurface}) =>
      display(16, color: color);

  /// JetBrains Mono. The design's mono text inherits weight 400 unless it
  /// says otherwise, and its line height is the font's normal one
  /// ([monoNormal]).
  static TextStyle mono(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = DelveColors.onSurface,
  }) =>
      GoogleFonts.getFont('JetBrains Mono',
          fontSize: size, fontWeight: weight, color: color, height: monoNormal);

  /// 11 px uppercase section label, e.g. LOOT SCORE. The phone footer uses
  /// letterSpacing 1.2.
  static TextStyle overline({
    Color color = DelveColors.muted,
    double letterSpacing = 1.4,
  }) =>
      GoogleFonts.getFont('Inter',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: letterSpacing,
          height: interNormal,
          color: color);
}

TextStyle _inter(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = DelveColors.onSurface,
  double? height,
  double? letterSpacing,
}) =>
    GoogleFonts.getFont('Inter',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing);

/// Interface type: Inter at the sizes the design uses. Only weights bundled
/// in assets/google_fonts (400, 500, 600, 700) are requested.
TextTheme _textTheme() => TextTheme(
      // The display and headline slots are unused by the design (its big
      // type is Fraunces via DelveText); filled so nothing falls back to a
      // weight that is not bundled.
      displayLarge: _inter(32, weight: FontWeight.w700, height: 1.15),
      displayMedium: _inter(28, weight: FontWeight.w700, height: 1.15),
      displaySmall: _inter(24, weight: FontWeight.w700, height: 1.2),
      headlineLarge: _inter(22, weight: FontWeight.w600, height: 1.2),
      headlineMedium: _inter(20, weight: FontWeight.w600, height: 1.25),
      headlineSmall: _inter(18, weight: FontWeight.w600, height: 1.3),
      // The artboards' text mostly uses CSS line-height `normal`
      // (DelveText.interNormal). Text that sets no height inherits
      // bodyMedium's, so anything taller makes every kit row taller than
      // its artboard. Blurbs set 1.45 themselves.
      titleLarge:
          _inter(17, weight: FontWeight.w600, height: DelveText.interNormal),
      titleMedium:
          _inter(15, weight: FontWeight.w600, height: DelveText.interNormal),
      titleSmall:
          _inter(14, weight: FontWeight.w600, height: DelveText.interNormal),
      bodyLarge: _inter(15, height: DelveText.interNormal),
      bodyMedium: _inter(14, height: DelveText.interNormal),
      bodySmall:
          _inter(12.5, height: 1.45, color: DelveColors.onSurfaceVariant),
      labelLarge:
          _inter(13.5, weight: FontWeight.w600, height: DelveText.interNormal),
      labelMedium:
          _inter(13, weight: FontWeight.w600, height: DelveText.interNormal),
      labelSmall: DelveText.overline(),
    );

/// Low-alpha brass for hover, focus and press highlights. The design has no
/// ripples, so splashes are off and these subtle overlays remain.
const _hoverOverlay = DelveColors.hoverOverlay; // 6 %
const _focusOverlay = Color(0x1FE2A84B); // 12 %
const _pressOverlay = Color(0x1AE2A84B); // 10 %

WidgetStateProperty<Color?> _overlay(Color base) =>
    WidgetStateProperty<Color?>.fromMap(<WidgetState, Color?>{
      WidgetState.pressed: base.withValues(alpha: 0.10),
      WidgetState.hovered: base.withValues(alpha: 0.06),
      WidgetState.focused: base.withValues(alpha: 0.12),
    });

RoundedRectangleBorder _rounded(double radius,
        [BorderSide side = BorderSide.none]) =>
    RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius), side: side);

/// Material 3 theme matching the design.
///
/// [density] picks the phone or desktop control sizes; it is registered as a
/// [DelveDensity] theme extension and also sizes the card, icon button and
/// input themes.
ThemeData delveTheme({DelveDensity density = DelveDensity.phone}) {
  const scheme = ColorScheme.dark(
    primary: DelveColors.primary,
    onPrimary: DelveColors.onPrimary,
    secondary: DelveColors.primary,
    onSecondary: DelveColors.onPrimary,
    secondaryContainer: DelveColors.segmentSelected,
    onSecondaryContainer: DelveColors.onSurface,
    surface: DelveColors.surface,
    onSurface: DelveColors.onSurface,
    onSurfaceVariant: DelveColors.onSurfaceVariant,
    surfaceContainerLowest: DelveColors.surfaceSunken,
    surfaceContainerLow: DelveColors.surface,
    surfaceContainer: DelveColors.surfaceContainer,
    surfaceContainerHigh: DelveColors.controlRaised,
    surfaceContainerHighest: DelveColors.outlineStrong,
    surfaceTint: Colors.transparent,
    outline: DelveColors.outlineStrong,
    outlineVariant: DelveColors.outline,
    error: DelveColors.danger,
    scrim: DelveColors.scrim,
  );
  final text = _textTheme();

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: DelveColors.background,
    textTheme: text,
    extensions: [density],
    dividerColor: DelveColors.outline,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: _pressOverlay,
    hoverColor: _hoverOverlay,
    focusColor: _focusOverlay,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: DelveColors.primary,
      selectionColor: DelveColors.primary.withValues(alpha: 0.3),
      selectionHandleColor: DelveColors.primary,
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: DelveColors.background,
      foregroundColor: DelveColors.onSurface,
      toolbarHeight: 56,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: _inter(17, weight: FontWeight.w600),
      iconTheme:
          const IconThemeData(color: DelveColors.onSurfaceSoft, size: 20),
      actionsIconTheme:
          const IconThemeData(color: DelveColors.onSurfaceSoft, size: 20),
    ),
    cardTheme: CardThemeData(
      color: DelveColors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: _rounded(
          density.cardRadius, const BorderSide(color: DelveColors.outline)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: DelveColors.primary,
        foregroundColor: DelveColors.onPrimary,
        disabledBackgroundColor:
            DelveColors.primary.withValues(alpha: DelveOpacity.disabled),
        disabledForegroundColor: DelveColors.onPrimary,
        minimumSize: const Size(64, 48),
        shape: _rounded(DelveRadii.controlLarge),
        textStyle: _inter(15, weight: FontWeight.w700),
        elevation: 0,
      ).copyWith(
        // Brass buttons lighten to the brass hover token instead of taking a
        // dark overlay.
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return DelveColors.primary.withValues(alpha: DelveOpacity.disabled);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused) ||
              states.contains(WidgetState.pressed)) {
            return DelveColors.primaryHover;
          }
          return DelveColors.primary;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: DelveColors.onSurfaceSoft,
        side: const BorderSide(color: DelveColors.outlineStrong),
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: _rounded(DelveRadii.control),
        textStyle: _inter(13, weight: FontWeight.w600),
      ).copyWith(overlayColor: _overlay(DelveColors.primary)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: DelveColors.primary,
        textStyle: _inter(14, weight: FontWeight.w600),
        shape: _rounded(DelveRadii.controlLarge),
      ).copyWith(
        // Links: brass, lightening to the brass hover colour (a:hover in
        // every artboard).
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)
                ? DelveColors.primaryHover
                : DelveColors.primary),
        overlayColor: _overlay(DelveColors.primary),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: DelveColors.onSurfaceSoft,
        minimumSize: Size.square(density.iconButton),
        iconSize: 20,
        shape: _rounded(density.iconButtonRadius),
      ).copyWith(overlayColor: _overlay(DelveColors.primary)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      showCheckmark: false,
      color: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? DelveColors.primary
              : Colors.transparent),
      backgroundColor: Colors.transparent,
      selectedColor: DelveColors.primary,
      checkmarkColor: DelveColors.onPrimary,
      side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? DelveColors.primary
              : DelveColors.outlineStrong)),
      labelStyle: _inter(13.5, weight: FontWeight.w600).copyWith(
        color: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? DelveColors.onPrimary
                : DelveColors.onSurfaceSoft),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      elevation: 0,
      pressElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? DelveColors.segmentSelected
                : DelveColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? DelveColors.onSurface
                : DelveColors.onSurfaceVariant),
        overlayColor: _overlay(DelveColors.primary),
        side: const WidgetStatePropertyAll(
            BorderSide(color: DelveColors.outline)),
        shape: WidgetStatePropertyAll(_rounded(density.trackRadius)),
        minimumSize: WidgetStatePropertyAll(Size(0, density.toggleHeight)),
        textStyle:
            WidgetStatePropertyAll(_inter(13.5, weight: FontWeight.w600)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        final c = states.contains(WidgetState.selected)
            ? DelveColors.onPrimary
            : DelveColors.onSurfaceVariant;
        return states.contains(WidgetState.disabled)
            ? c.withValues(alpha: DelveOpacity.disabled)
            : c;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        final c = states.contains(WidgetState.selected)
            ? DelveColors.primary
            : DelveColors.outlineStrong;
        return states.contains(WidgetState.disabled)
            ? c.withValues(alpha: DelveOpacity.disabled)
            : c;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackOutlineWidth: const WidgetStatePropertyAll(0),
      overlayColor: _overlay(DelveColors.primary),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: DelveColors.surface,
      modalBackgroundColor: DelveColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: DelveColors.scrim,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(DelveRadii.sheet)),
      ),
      showDragHandle: true,
      dragHandleColor: DelveColors.handle,
      dragHandleSize: Size(40, 5),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: DelveColors.surfaceSunken,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: _inter(14, color: DelveColors.muted),
      labelStyle: _inter(13, color: DelveColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.outlineStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.outlineStrong),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(density.controlRadius),
        borderSide: const BorderSide(color: DelveColors.danger, width: 2),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: _inter(15, weight: FontWeight.w600),
      subtitleTextStyle: _inter(12.5, color: DelveColors.onSurfaceVariant),
      iconColor: DelveColors.onSurfaceSoft,
    ),
    dividerTheme: const DividerThemeData(
      color: DelveColors.outline,
      thickness: 1,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: DelveColors.controlRaised,
        borderRadius: BorderRadius.circular(DelveRadii.small),
        border: Border.all(color: DelveColors.outlineStrong),
      ),
      textStyle: _inter(12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: DelveColors.controlRaised,
      behavior: SnackBarBehavior.floating,
      shape: _rounded(DelveRadii.control,
          const BorderSide(color: DelveColors.outlineStrong)),
      contentTextStyle: _inter(14),
      actionTextColor: DelveColors.primary,
    ),
  );
}
