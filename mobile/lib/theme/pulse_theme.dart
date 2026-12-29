import 'package:flutter/material.dart';

/// SOYO-inspired Pulse design tokens.
///
/// Bright sky blue, electric yellow, heavyweight rounded type, white cards and
/// vivid candy accents. Every value here is a visual token only — screens still
/// read real API data and real errors.
class PulseColors {
  PulseColors._();

  static const sky = Color(0xFF2AA4E8);
  static const skyDeep = Color(0xFF1577B5);
  static const skySoft = Color(0xFFE2F3FC);
  static const skyMist = Color(0xFFF2F7FC);
  static const yellow = Color(0xFFFFE600);
  static const yellowSoft = Color(0xFFFFF8CC);
  static const ink = Color(0xFF142133);
  static const inkSoft = Color(0xFF4A5A70);
  static const muted = Color(0xFF7A8799);
  static const border = Color(0xFFE2ECF6);
  static const orange = Color(0xFFFF8A3D);
  static const pink = Color(0xFFFF5C93);
  static const mint = Color(0xFF23C99A);
  static const lilac = Color(0xFF7B6CF6);
  static const online = Color(0xFF22C55E);
  static const danger = Color(0xFFFF3B5C);
}

class PulseShadows {
  PulseShadows._();

  static const soft = [
    BoxShadow(color: Color(0x142A6FA8), blurRadius: 18, offset: Offset(0, 8)),
  ];

  static const card = [
    BoxShadow(color: Color(0x0F2A6FA8), blurRadius: 14, offset: Offset(0, 5)),
  ];
}

ThemeData buildPulseTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: 'Poppins',
    scaffoldBackgroundColor: PulseColors.skyMist,
    colorScheme: ColorScheme.fromSeed(
      seedColor: PulseColors.sky,
      brightness: Brightness.light,
      primary: PulseColors.sky,
      onPrimary: Colors.white,
      secondary: PulseColors.yellow,
      onSecondary: PulseColors.ink,
      tertiary: PulseColors.pink,
      surface: Colors.white,
      onSurface: PulseColors.ink,
      error: PulseColors.danger,
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'Poppins',
      bodyColor: PulseColors.ink,
      displayColor: PulseColors.ink,
    ).copyWith(
      displayLarge: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, color: PulseColors.ink, letterSpacing: -1.2),
      displayMedium: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, color: PulseColors.ink, letterSpacing: -0.8),
      headlineMedium: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, color: PulseColors.ink, letterSpacing: -0.4),
      headlineSmall: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, color: PulseColors.ink),
      titleLarge: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, color: PulseColors.ink),
      titleMedium: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, color: PulseColors.ink),
      bodyMedium: const TextStyle(fontFamily: 'Poppins', color: PulseColors.ink),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: PulseColors.skyMist,
      foregroundColor: PulseColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        color: PulseColors.ink,
        fontSize: 21,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.4,
      ),
      iconTheme: IconThemeData(color: PulseColors.ink),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: PulseColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: PulseColors.muted, fontWeight: FontWeight.w500),
      prefixIconColor: PulseColors.skyDeep,
      suffixIconColor: PulseColors.skyDeep,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: PulseColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: PulseColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: PulseColors.sky, width: 1.8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PulseColors.sky,
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 14.5),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PulseColors.skyDeep,
        side: const BorderSide(color: PulseColors.sky, width: 1.5),
        textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 14.5),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PulseColors.skyDeep,
        textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: PulseColors.sky,
      foregroundColor: Colors.white,
      elevation: 4,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: PulseColors.skySoft,
      secondarySelectedColor: PulseColors.sky,
      checkmarkColor: PulseColors.skyDeep,
      side: const BorderSide(color: PulseColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, color: PulseColors.ink),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, color: PulseColors.skyDeep),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 0,
      height: 68,
      surfaceTintColor: Colors.transparent,
      indicatorColor: PulseColors.skySoft,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Poppins',
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? PulseColors.skyDeep : PulseColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? PulseColors.sky : PulseColors.muted,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titleTextStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w900, fontSize: 19, color: PulseColors.ink),
      contentTextStyle: const TextStyle(fontFamily: 'Poppins', fontSize: 14, color: PulseColors.inkSoft, height: 1.45),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PulseColors.ink,
      contentTextStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: const DividerThemeData(color: PulseColors.border, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: PulseColors.sky),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? PulseColors.sky : null),
    ),
  );
}
