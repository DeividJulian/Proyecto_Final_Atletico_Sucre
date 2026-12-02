import 'package:flutter/material.dart';

/// Design tokens of the club (the same values as the website's CSS variables).
/// Screens never use raw colours or sizes: they use these tokens, the [ColorScheme], the [TextTheme] or
/// [ClubPalette] from the theme.
abstract final class ClubColors {
  static const red = Color(0xFFE10600);
  static const redDark = Color(0xFFA30400);
  static const redSoft = Color(0xFFFDE8E7);
  static const black = Color(0xFF111111);
  static const charcoal = Color(0xFF232323);
  static const gold = Color(0xFFD4A017);
  static const goldLight = Color(0xFFF5C842);
  static const goldSoft = Color(0xFFFBF3DC);
  static const goldText = Color(0xFF7A5A00); // gold that reads on light backgrounds (contrast 6.9:1)
  static const background = Color(0xFFF7F6F3);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEFEEEA);
  static const outline = Color(0xFFE2E0DA);
  static const gray = Color(0xFF6B6862);
  static const grayDark = Color(0xFF3D3B37);
  static const onDarkMuted = Color(0xFFD9D6CF);
  static const success = Color(0xFF15803D);
  static const successSoft = Color(0xFFE3F5EA);
  static const whatsapp = Color(0xFF0F7A3D); // white text on it: contrast 5.4:1
}

/// Spacing scale (dp).
abstract final class AppSpace {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class AppRadius {
  static const sm = 8.0;
  static const md = 14.0;
  static const lg = 22.0;
  static const pill = 999.0;
}

abstract final class AppSizes {
  /// Minimum touch target (Material and WCAG).
  static const touch = 48.0;
  static const buttonHeight = 52.0;
  static const avatar = 64.0;
  static const avatarLarge = 84.0;
  static const crest = 110.0;
  static const crestSmall = 32.0;
  static const icon = 24.0;
  static const spinner = 18.0;

  /// Readable column for forms and detail screens.
  static const formWidth = 480.0;
  static const contentWidth = 760.0;
  static const wideContentWidth = 1100.0;
}

/// Window width classes (dp) used across the app.
abstract final class Breakpoints {
  static const small = 360.0; // < 360: small phones (Android Go, low-end)
  static const large = 412.0; // 412–599: large phones
  static const medium = 600.0; // 600–839: tablets and unfolded foldables (navigation rail)
  static const expanded = 840.0; // ≥ 840: large tablets (two columns)
}

/// Club font for titles (Oswald, bundled in assets/fonts; licence OFL). Body text uses the system font (Roboto).
const displayFont = 'Oswald';
