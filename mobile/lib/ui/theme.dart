import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Extra semantic colours that Material's ColorScheme does not have (status badges, WhatsApp, gold).
@immutable
class ClubPalette extends ThemeExtension<ClubPalette> {
  const ClubPalette({
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.dangerContainer,
    required this.neutral,
    required this.neutralContainer,
    required this.whatsapp,
    required this.gold,
    required this.goldLight,
    required this.dark,
    required this.onDarkMuted,
  });

  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color danger;
  final Color dangerContainer;
  final Color neutral;
  final Color neutralContainer;
  final Color whatsapp;
  final Color gold;
  final Color goldLight;
  final Color dark;
  final Color onDarkMuted;

  static const club = ClubPalette(
    success: ClubColors.success,
    successContainer: ClubColors.successSoft,
    warning: ClubColors.goldText,
    warningContainer: ClubColors.goldSoft,
    danger: ClubColors.redDark,
    dangerContainer: ClubColors.redSoft,
    neutral: ClubColors.grayDark,
    neutralContainer: ClubColors.surfaceMuted,
    whatsapp: ClubColors.whatsapp,
    gold: ClubColors.gold,
    goldLight: ClubColors.goldLight,
    dark: ClubColors.black,
    onDarkMuted: ClubColors.onDarkMuted,
  );

  static ClubPalette of(BuildContext context) => Theme.of(context).extension<ClubPalette>() ?? club;

  @override
  ClubPalette copyWith() => this;

  @override
  ClubPalette lerp(ThemeExtension<ClubPalette>? other, double t) => this;
}

TextStyle _display(double size, FontWeight weight, {double height = 1.15, double spacing = 0}) => TextStyle(
      fontFamily: displayFont,
      fontSize: size,
      fontWeight: weight,
      // Oswald is a variable font: the weight is set on its "wght" axis too
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
      height: height,
      letterSpacing: spacing,
    );

TextTheme _textTheme(Color onSurface, Color muted) {
  return TextTheme(
    displaySmall: _display(34, FontWeight.w700),
    headlineMedium: _display(28, FontWeight.w700),
    headlineSmall: _display(24, FontWeight.w700),
    titleLarge: _display(21, FontWeight.w600, spacing: 0.2),
    titleMedium: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.3),
    titleSmall: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.3),
    bodyLarge: const TextStyle(fontSize: 16, height: 1.45),
    bodyMedium: const TextStyle(fontSize: 15, height: 1.45),
    bodySmall: TextStyle(fontSize: 13, height: 1.4, color: muted),
    labelLarge: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.2),
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: muted),
    labelSmall: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.3),
  ).apply(bodyColor: onSurface, displayColor: onSurface);
}

/// The only theme of the app (Material 3, same identity as the website).
ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: ClubColors.red,
    onPrimary: Colors.white,
    primaryContainer: ClubColors.redSoft,
    onPrimaryContainer: ClubColors.redDark,
    secondary: ClubColors.gold,
    onSecondary: ClubColors.black,
    secondaryContainer: ClubColors.goldSoft,
    onSecondaryContainer: ClubColors.goldText,
    tertiary: ClubColors.black,
    onTertiary: Colors.white,
    error: ClubColors.redDark,
    onError: Colors.white,
    errorContainer: ClubColors.redSoft,
    onErrorContainer: ClubColors.redDark,
    surface: ClubColors.surface,
    onSurface: ClubColors.black,
    onSurfaceVariant: ClubColors.gray,
    surfaceContainerLowest: ClubColors.surface,
    surfaceContainerLow: ClubColors.background,
    surfaceContainer: ClubColors.background,
    surfaceContainerHigh: ClubColors.surfaceMuted,
    surfaceContainerHighest: ClubColors.surfaceMuted,
    outline: ClubColors.gray,
    outlineVariant: ClubColors.outline,
    inverseSurface: ClubColors.black,
    onInverseSurface: Colors.white,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  // Base Material typography (Roboto) merged with the club styles, so every style has a font family
  final text = Typography.material2021(platform: TargetPlatform.android)
      .black
      .merge(_textTheme(scheme.onSurface, scheme.onSurfaceVariant));
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill));
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.sm),
    borderSide: const BorderSide(color: ClubColors.outline, width: 1.5),
  );
  const buttonSize = Size(AppSizes.touch, AppSizes.buttonHeight);
  const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpace.xl, vertical: AppSpace.md);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: ClubColors.background,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkRipple.splashFactory, // lighter than the sparkle effect on low-end phones
    extensions: const [ClubPalette.club],
    appBarTheme: AppBarTheme(
      backgroundColor: ClubColors.black,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: AppSpace.lg,
      titleTextStyle: text.titleLarge?.copyWith(color: Colors.white),
      // Edge-to-edge (Android 15): transparent system bars with light icons over the black bar
      systemOverlayStyle: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
    ),
    cardTheme: CardThemeData(
      color: ClubColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: ClubColors.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ClubColors.red,
        foregroundColor: Colors.white,
        disabledBackgroundColor: ClubColors.surfaceMuted,
        disabledForegroundColor: ClubColors.gray,
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ClubColors.black,
        minimumSize: buttonSize,
        padding: buttonPadding,
        side: const BorderSide(color: ClubColors.black, width: 1.5),
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ClubColors.redDark,
        minimumSize: const Size(AppSizes.touch, AppSizes.touch),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(AppSizes.touch, AppSizes.touch)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ClubColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.lg),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: const BorderSide(color: ClubColors.black, width: 2)),
      errorBorder: field.copyWith(borderSide: const BorderSide(color: ClubColors.redDark, width: 1.5)),
      focusedErrorBorder: field.copyWith(borderSide: const BorderSide(color: ClubColors.redDark, width: 2)),
      labelStyle: text.bodyMedium?.copyWith(color: ClubColors.grayDark),
      floatingLabelStyle: text.bodyMedium?.copyWith(color: ClubColors.black, fontWeight: FontWeight.w600),
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall?.copyWith(color: ClubColors.redDark, fontWeight: FontWeight.w600),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ClubColors.surface,
      selectedColor: ClubColors.black,
      secondarySelectedColor: ClubColors.black,
      labelStyle: text.labelSmall?.copyWith(fontSize: 13, color: ClubColors.black),
      secondaryLabelStyle: text.labelSmall?.copyWith(fontSize: 13, color: Colors.white),
      side: const BorderSide(color: ClubColors.outline),
      shape: pill,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
      showCheckmark: false,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: ClubColors.onDarkMuted,
      indicatorColor: ClubColors.gold,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: text.titleSmall,
      unselectedLabelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w500),
      tabAlignment: TabAlignment.start,
      overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.08)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ClubColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: ClubColors.goldSoft,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall?.copyWith(
          color: states.contains(WidgetState.selected) ? ClubColors.black : ClubColors.gray,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? ClubColors.black : ClubColors.gray),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: ClubColors.surface,
      indicatorColor: ClubColors.goldSoft,
      selectedIconTheme: const IconThemeData(color: ClubColors.black),
      unselectedIconTheme: const IconThemeData(color: ClubColors.gray),
      selectedLabelTextStyle: text.labelSmall?.copyWith(color: ClubColors.black),
      unselectedLabelTextStyle: text.labelSmall?.copyWith(color: ClubColors.gray),
      labelType: NavigationRailLabelType.all,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.xs),
      minVerticalPadding: AppSpace.sm,
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ClubColors.black,
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
    ),
    dividerTheme: const DividerThemeData(color: ClubColors.outline, thickness: 1, space: AppSpace.xl),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: ClubColors.red),
    dropdownMenuTheme: DropdownMenuThemeData(textStyle: text.bodyMedium),
  );
}
