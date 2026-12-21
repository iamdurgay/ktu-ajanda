import 'package:flutter/material.dart';

class KtuColors {
  const KtuColors._();

  // KTÜ Kurumsal Mavi Tonları
  static const Color primary = Color(0xFF00406C);
  static const Color primaryHover = Color(0xFF003255);
  static const Color secondary = Color(0xFF0066B3);
  static const Color accent = Color(0xFF0284C7);
  static const Color iceBlue = Color(0xFFEAF3FB);

  // Açık Tema Yüzeyler
  static const Color surfaceLight = Color(0xFFF6F9FC);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFDCE7F2);
  static const Color textPrimaryLight = Color(0xFF0F2233);
  static const Color textSecondaryLight = Color(0xFF516579);

  // Koyu Tema Yüzeyler
  static const Color surfaceDark = Color(0xFF0B1622);
  static const Color cardDark = Color(0xFF122336);
  static const Color borderDark = Color(0xFF1E3A57);
  static const Color textPrimaryDark = Color(0xFFE8F1F8);
  static const Color textSecondaryDark = Color(0xFF8FA7BE);

  // Durum Renkleri
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color success = Color(0xFF0D9488);

  // Ders renk seçenekleri (minimalist KTÜ mavi/lacivert/turkuaz/arduvaz paleti)
  static const List<String> courseColorOptions = <String>[
    '#00406C', // KTÜ Lacivert
    '#0066B3', // KTÜ Mavi
    '#0284C7', // Açık Gökyüzü
    '#0D9488', // Turkuaz
    '#1D4ED8', // Kobalt
    '#334155', // Arduvaz
    '#4338CA', // İndigo
    '#0F766E', // Koyu Deniz
  ];
}

class KtuTheme {
  const KtuTheme._();

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: KtuColors.primary,
      brightness: Brightness.light,
      primary: KtuColors.primary,
      secondary: KtuColors.secondary,
      surface: KtuColors.surfaceLight,
      error: KtuColors.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: KtuColors.surfaceLight,
      appBarTheme: const AppBarTheme(
        backgroundColor: KtuColors.cardLight,
        foregroundColor: KtuColors.textPrimaryLight,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: KtuColors.textPrimaryLight,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardTheme(
        color: KtuColors.cardLight,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: KtuColors.borderLight, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: KtuColors.borderLight,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: KtuColors.surfaceLight,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: KtuColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: KtuColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: KtuColors.secondary, width: 1.5),
        ),
        labelStyle: const TextStyle(color: KtuColors.textSecondaryLight),
        hintStyle: const TextStyle(color: KtuColors.textSecondaryLight),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: KtuColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: KtuColors.primary,
          side: const BorderSide(color: KtuColors.borderLight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: KtuColors.cardLight,
        selectedColor: KtuColors.iceBlue,
        side: const BorderSide(color: KtuColors.borderLight),
        labelStyle: const TextStyle(
          fontSize: 13,
          color: KtuColors.textPrimaryLight,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          fontSize: 13,
          color: KtuColors.primary,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: KtuColors.cardLight,
        indicatorColor: KtuColors.iceBlue,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color:
                isSelected ? KtuColors.primary : KtuColors.textSecondaryLight,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color:
                isSelected ? KtuColors.primary : KtuColors.textSecondaryLight,
            size: 22,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: KtuColors.cardLight,
        indicatorColor: KtuColors.iceBlue,
        selectedIconTheme: IconThemeData(color: KtuColors.primary, size: 22),
        unselectedIconTheme:
            IconThemeData(color: KtuColors.textSecondaryLight, size: 22),
        selectedLabelTextStyle: TextStyle(
          color: KtuColors.primary,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: KtuColors.textSecondaryLight,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: KtuColors.primary,
        foregroundColor: Colors.white,
        elevation: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: KtuColors.primary,
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: KtuColors.secondary,
      brightness: Brightness.dark,
      primary: const Color(0xFF4DA3E8),
      secondary: KtuColors.accent,
      surface: KtuColors.surfaceDark,
      error: const Color(0xFFF87171),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: KtuColors.surfaceDark,
      appBarTheme: const AppBarTheme(
        backgroundColor: KtuColors.cardDark,
        foregroundColor: KtuColors.textPrimaryDark,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: KtuColors.textPrimaryDark,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardTheme(
        color: KtuColors.cardDark,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: KtuColors.borderDark, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: KtuColors.borderDark,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: KtuColors.surfaceDark,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: KtuColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: KtuColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF4DA3E8), width: 1.5),
        ),
        labelStyle: const TextStyle(color: KtuColors.textSecondaryDark),
        hintStyle: const TextStyle(color: KtuColors.textSecondaryDark),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: KtuColors.secondary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF7BC0F5),
          side: const BorderSide(color: KtuColors.borderDark),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: KtuColors.cardDark,
        selectedColor: const Color(0xFF1A3A5C),
        side: const BorderSide(color: KtuColors.borderDark),
        labelStyle: const TextStyle(
          fontSize: 13,
          color: KtuColors.textPrimaryDark,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          fontSize: 13,
          color: Color(0xFF93CCF8),
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: KtuColors.cardDark,
        indicatorColor: const Color(0xFF1A3A5C),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? const Color(0xFF93CCF8)
                : KtuColors.textSecondaryDark,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected
                ? const Color(0xFF93CCF8)
                : KtuColors.textSecondaryDark,
            size: 22,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: KtuColors.cardDark,
        indicatorColor: Color(0xFF1A3A5C),
        selectedIconTheme: IconThemeData(color: Color(0xFF93CCF8), size: 22),
        unselectedIconTheme:
            IconThemeData(color: KtuColors.textSecondaryDark, size: 22),
        selectedLabelTextStyle: TextStyle(
          color: Color(0xFF93CCF8),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: KtuColors.textSecondaryDark,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: KtuColors.secondary,
        foregroundColor: Colors.white,
        elevation: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: const Color(0xFF1A3A5C),
      ),
    );
  }
}

Color parseHexColor(String hex, {Color fallback = KtuColors.primary}) {
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  } else if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}
