import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colour tokens for QuickBill Restaurant.
///
/// Palette: chilli red and saffron on warm cream (light) or warm charcoal
/// (dark). Chosen for a busy counter: strong contrast, quick to scan, and
/// colours that read as food rather than retail. White text on [brandDark]
/// and on [buttonGradient] meets WCAG AA for large/bold text.
class RestaurantTheme {
  // Brand
  static const Color brand = Color(0xFFE8572A); // chilli red-orange
  static const Color brandLight = Color(0xFFFFB59A);
  static const Color brandDark = Color(0xFFBF360C);
  static const Color saffron = Color(0xFFFFE3B3); // light accent on dark

  // Dark mode surfaces (warm charcoal)
  static const Color darkBg = Color(0xFF121110);
  static const Color darkCard = Color(0xFF1A1816);
  static const Color darkCardHigh = Color(0xFF23201E);
  static const Color darkCardHighest = Color(0xFF2D2A27);
  static const Color darkBorder = Color(0xFF443E39);
  static const Color darkBorderSubtle = Color(0xFF2E2A26);

  // Light mode surfaces (warm cream)
  static const Color lightBg = Color(0xFFFBF8F3);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFF0E2D3);

  // Text on light surfaces
  static const Color ink = Color(0xFF231C17);

  // Gradients
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFFF26B3A), Color(0xFFDC4B1E)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [Color(0xFFE8572A), Color(0xFFD4461B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkCardGradient = LinearGradient(
    colors: [Color(0xFF1E1C1A), Color(0xFF1A1816)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Stock status backgrounds (dark mode)
  static const LinearGradient inStockGradient = LinearGradient(
    colors: [Color(0xFF163326), Color(0xFF0F241B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient lowStockGradient = LinearGradient(
    colors: [Color(0xFF3A2514), Color(0xFF2B1B0E)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient outOfStockGradient = LinearGradient(
    colors: [Color(0xFF3B161B), Color(0xFF2A0D11)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  // Shape and spacing tokens, used across screens.
  static const double radius = 14;
  static const double radiusSmall = 10;

  /// The whole app theme for one brightness. One builder for both modes so
  /// light and dark can't drift apart.
  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: brightness,
      primary: dark ? brand : brandDark,
      onPrimary: Colors.white,
      primaryContainer: dark ? const Color(0xFF3F2014) : const Color(0xFFFFE6DA),
      onPrimaryContainer: dark ? saffron : const Color(0xFF5A1A05),
      surface: dark ? darkBg : lightBg,
      surfaceContainerLowest: dark ? const Color(0xFF0D0C0B) : Colors.white,
      surfaceContainerLow: dark ? darkCard : const Color(0xFFF6EFE6),
      surfaceContainer: dark ? darkCardHigh : Colors.white,
      surfaceContainerHigh: dark ? darkCardHighest : const Color(0xFFF1E8DD),
      surfaceContainerHighest: dark ? const Color(0xFF383330) : const Color(0xFFEADFD2),
      outline: dark ? darkBorder : const Color(0xFFD9C8B7),
      outlineVariant: dark ? darkBorderSubtle : lightBorder,
    );
    final base = dark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
    final text = GoogleFonts.interTextTheme(base).copyWith(
      headlineLarge: GoogleFonts.outfit(fontWeight: FontWeight.w700),
      headlineMedium: GoogleFonts.outfit(fontWeight: FontWeight.w700),
      headlineSmall: GoogleFonts.outfit(fontWeight: FontWeight.w600),
      titleLarge: GoogleFonts.outfit(fontWeight: FontWeight.w600),
      titleMedium: GoogleFonts.outfit(fontWeight: FontWeight.w600),
      bodyLarge: GoogleFonts.inter(),
      bodyMedium: GoogleFonts.inter(),
      labelLarge: GoogleFonts.inter(fontWeight: FontWeight.w600),
    );
    final r = BorderRadius.circular(radius);
    final rs = BorderRadius.circular(radiusSmall);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.outfit(
            fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: r, side: BorderSide(color: scheme.outlineVariant)),
        margin: const EdgeInsets.all(6),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        border: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: scheme.outlineVariant)),
        enabledBorder: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: scheme.outlineVariant)),
        focusedBorder: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: scheme.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: rs),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: rs),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: rs),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: rs)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: rs),
        textStyle: GoogleFonts.inter(fontSize: 12, color: scheme.onInverseSurface),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        labelType: NavigationRailLabelType.all,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: dark ? saffron : scheme.primary, size: 24),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 24),
        selectedLabelTextStyle: GoogleFonts.inter(
            fontSize: 12, fontWeight: FontWeight.w700, color: scheme.onSurface),
        unselectedLabelTextStyle: GoogleFonts.inter(
            fontSize: 12, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
            GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        indicatorColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        dividerColor: scheme.outlineVariant,
        labelStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
        unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: rs),
      ),
    );
  }
}
