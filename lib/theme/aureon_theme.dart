import 'package:material_ui/material_ui.dart';

class AureonColors {
  AureonColors._();

  // Core Obsidian & Warm Charcoal Surfaces (unified warm obsidian-bronze hue family)
  static const Color obsidianDeep = Color(0xFF08080A);
  static const Color obsidianBase = Color(0xFF100F0D);
  static const Color obsidianMid = Color(0xFF181512);
  static const Color obsidianElevated = Color(0xFF211E1B);
  static const Color obsidianCardTop = Color(0xFF292623);
  static const Color obsidianCardBottom = Color(0xFF121110);

  // Champagne & Sand Gold Accents
  static const Color champagne = Color(0xFFE5C5A3);
  static const Color champagneLight = Color(0xFFF3DEC4);
  static const Color champagneDeep = Color(0xFFC5A079);
  static const Color champagneGlow = Color(0x30E5C5A3);

  // Warm Neutrals & High-Contrast Typography
  static const Color ivoryText = Color(0xFFF4EFE8);
  static const Color warmGrey = Color(0xFFAEA69C);
  static const Color mutedSlate = Color(0xFF8C847A);

  // Specular & Glass Borders
  static const Color glassFillLight = Color(0x18FFFFFF);
  static const Color glassFillDark = Color(0xB8141311);
  static const Color borderTopHighlight = Color(0x47FFFFFF);
  static const Color borderChampagne = Color(0x4DE5C5A3);
  static const Color borderSubtle = Color(0x1FFFFFFF);

  // Color-tinted warm shadows (replacing plain black shadows)
  static const Color shadowWarmDeep = Color(0x8A150F09);
  static const Color shadowWarmSoft = Color(0x66120D07);
  static const Color shadowChampagne = Color(0x44E5C5A3);

  // Tabular + slashed-zero numeric rendering features
  static const List<FontFeature> numericFeatures = [
    FontFeature.tabularFigures(),
    FontFeature.slashedZero(),
  ];

  // Store & Semantic Accents (subtle, luxury-tuned)
  static const Color steamAccent = Color(0xFF8BBCE8);
  static const Color epicAccent = Color(0xFFEAE5DD);
  static const Color gogAccent = Color(0xFFC8A4E8);
  static const Color emeraldClaim = Color(0xFF9BD9B0);
  static const Color amberWarn = Color(0xFFE8BE7B);
  static const Color coralAlert = Color(0xFFE08C84);
}

class AureonTheme {
  AureonTheme._();

  static ThemeData buildTheme() {
    const baseTextColor = AureonColors.ivoryText;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AureonColors.obsidianDeep,
      focusColor: AureonColors.champagne.withValues(alpha: 0.24),
      hoverColor: AureonColors.champagne.withValues(alpha: 0.08),
      highlightColor: AureonColors.champagne.withValues(alpha: 0.14),
      splashColor: AureonColors.champagne.withValues(alpha: 0.12),
      colorScheme: const ColorScheme.dark(
        primary: AureonColors.champagne,
        onPrimary: AureonColors.obsidianBase,
        secondary: AureonColors.champagneDeep,
        onSecondary: AureonColors.obsidianDeep,
        surface: AureonColors.obsidianBase,
        onSurface: baseTextColor,
        error: AureonColors.coralAlert,
      ),
      fontFamily: 'PlusJakartaSans',
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 42,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.9,
          height: 1.05,
          color: AureonColors.champagne,
        ),
        displayMedium: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 34,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.6,
          height: 1.08,
          color: AureonColors.champagne,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 24,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.3,
          color: AureonColors.champagneLight,
        ),
        titleLarge: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 18,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: AureonColors.ivoryText,
        ),
        titleMedium: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AureonColors.ivoryText,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: AureonColors.warmGrey,
        ),
        labelMedium: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.4,
          color: AureonColors.champagne,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide:
              const BorderSide(color: AureonColors.champagne, width: 1.3),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AureonColors.obsidianElevated,
        contentTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          color: AureonColors.ivoryText,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AureonColors.borderChampagne, width: 0.9),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
