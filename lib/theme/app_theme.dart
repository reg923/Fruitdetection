import 'package:flutter/material.dart';
import '../models/user_preferences.dart';

/// FruitScan Design System
/// Exact match with FruitScan web design: deep dark canvas (#080c10),
/// lime-300 (#bef264), teal (#57d6c3), and clean card borders.
class AppTheme {
  // FruitScan Palette Colors
  static const Color darkCanvas = Color(0xFF080C10);
  static const Color darkSidebar = Color(0xFF0A1015);
  static const Color darkCard = Color(0xFF0D1319);
  static const Color darkCardBg = Color(0x0AFFFFFF); // 4% white
  static const Color darkCardBorder = Color(0x14FFFFFF); // 8% white
  static const Color darkInnerBox = Color(0x33000000); // black/20

  // Accents
  static const Color lime300 = Color(0xFFBEF264);
  static const Color limeDarkText = Color(0xFF10170B);
  static const Color teal = Color(0xFF57D6C3);
  static const Color tealDarkText = Color(0xFF06201C);
  static const Color rose = Color(0xFFFB7185);
  static const Color amber = Color(0xFFFCD34D);

  // Backward-compatible color constants
  static const Color greenhouse = Color(0xFF2E7D32);
  static const Color primaryGreen = Color(0xFF2E7D32);
  static const Color primaryLight = Color(0xFFE8F5E9);
  static const Color primaryDark = Color(0xFF1B5E20);
  static const Color butternutSquash = Color(0xFFE0B868);
  static const Color accentAmber = Color(0xFFE0B868);
  static const Color trickOrTreat = Color(0xFFCC9569);
  static const Color accentOrange = Color(0xFFCC9569);
  static const Color irishPeach = Color(0xFFF2D8C5);
  static const Color cinnamonSpice = Color(0xFFC62828);
  static const Color lichen = Color(0xFFADBA98);
  static const Color surfaceLichen = Color(0xFFEDF1E7);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F5F2);
  static const Color surfaceMutedDark = Color(0xFF1C2C28);
  static const Color borderLight = Color(0xFFD8E2D9);
  static const Color borderFocus = Color(0xFF2E7D32);
  static const Color borderDark = Color(0xFF2C4239);
  static const Color statusAlertBg = Color(0xFFFFEBEE);
  static const Color statusSuccessBg = Color(0xFFE8F5E9);
  static const Color statusPendingBg = Color(0xFFFDF8EB);
  static const Color statusInfoBg = Color(0xFFE0F2FE);

  // High-Contrast Text Colors
  static const Color textWhite = Color(0xFFFFFFFF);
  static const Color textSlate300 = Color(0xFFCBD5E1);
  static const Color textSlate400 = Color(0xFF94A3B8);
  static const Color textSlate500 = Color(0xFF64748B);
  static const Color textSlate600 = Color(0xFF475569);

  // Compatibility Text Aliases
  static const Color textPrimary = textWhite;
  static const Color textSecondary = textSlate400;
  static const Color textMuted = textSlate500;
  static const Color textLight = textWhite;
  static const Color textLightSecondary = textSlate300;

  static const Color backgroundDark = darkCanvas;
  static const Color surfaceDark = darkCard;
  static const Color backgroundLight = Color(0xFFF8FAF8);

  static const Color statusSuccess = lime300;
  static const Color statusPending = amber;
  static const Color statusAlert = rose;
  static const Color statusInfo = teal;

  // Fruit Specific Recognition Colors (High-Vibrancy Contrast Palette)
  static const Color fruitWatermelon = Color(0xFF22C55E); // Crisp Green
  static const Color fruitDragonFruit = Color(0xFFEC4899); // Vibrant Pink
  static const Color fruitKiwi = Color(0xFFEAB308); // Vivid Golden Kiwi / Amber
  static const Color fruitOrange = Color(0xFFF97316); // Bright Orange

  /// Get color corresponding to a fruit class
  static Color getFruitColor(String fruitName) {
    final lower = fruitName.toLowerCase();
    if (lower.contains('watermelon')) return fruitWatermelon;
    if (lower.contains('dragon')) return fruitDragonFruit;
    if (lower.contains('kiwi')) return fruitKiwi;
    if (lower.contains('orange')) return fruitOrange;
    return lime300;
  }

  /// Build a dynamic theme based on brightness and selected color palette
  static ThemeData buildTheme({
    required Brightness brightness,
    AppColorPalette palette = AppColorPalette.fruitScan,
  }) {
    final isDark = brightness == Brightness.dark;
    final primary = palette == AppColorPalette.fruitScan ? lime300 : palette.primaryColor;
    final secondary = palette == AppColorPalette.fruitScan ? teal : palette.secondaryColor;

    final bgColor = isDark ? darkCanvas : backgroundLight;
    final surfColor = isDark ? darkCard : surfaceWhite;
    final surfMutedColor = isDark ? darkInnerBox : surfaceMuted;
    final bdrColor = isDark ? darkCardBorder : borderLight;
    final txtPrimary = isDark ? textWhite : const Color(0xFF0F172A);
    final txtSecondary = isDark ? textSlate400 : const Color(0xFF475569);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bgColor,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: isDark && palette == AppColorPalette.fruitScan ? limeDarkText : Colors.white,
        secondary: secondary,
        onSecondary: Colors.white,
        error: rose,
        onError: Colors.white,
        surface: surfColor,
        onSurface: txtPrimary,
        surfaceContainerHighest: surfMutedColor,
        outline: bdrColor,
      ),
      fontFamily: 'Segoe UI',
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: txtPrimary),
        bodyMedium: TextStyle(color: txtSecondary),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? darkSidebar : surfaceWhite,
        foregroundColor: txtPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: txtPrimary,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? darkCardBg : surfaceWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: bdrColor, width: 1.2),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: isDark && palette == AppColorPalette.fruitScan ? limeDarkText : Colors.white,
          elevation: 0,
          minimumSize: const Size(120, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: txtPrimary,
          elevation: 0,
          minimumSize: const Size(120, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: BorderSide(color: isDark ? const Color(0x26FFFFFF) : primary, width: 1.2),
          backgroundColor: isDark ? const Color(0x0AFFFFFF) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: bdrColor,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData get lightTheme =>
      buildTheme(brightness: Brightness.light, palette: AppColorPalette.fruitScan);

  static ThemeData get darkTheme =>
      buildTheme(brightness: Brightness.dark, palette: AppColorPalette.fruitScan);
}
