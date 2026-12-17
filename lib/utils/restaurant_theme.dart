import 'package:flutter/material.dart';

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
  static const Color darkBg = Color(0xFF141210);
  static const Color darkCard = Color(0xFF1F1B18);
  static const Color darkCardHigh = Color(0xFF2A2521);
  static const Color darkCardHighest = Color(0xFF35302B);
  static const Color darkBorder = Color(0xFF4A423B);
  static const Color darkBorderSubtle = Color(0xFF3A332D);

  // Light mode surfaces (warm cream)
  static const Color lightBg = Color(0xFFFBF8F3);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFF0E2D3);

  // Text on light surfaces
  static const Color ink = Color(0xFF231C17);

  // Gradients
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFFFF7A45), Color(0xFFD84315)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [Color(0xFFE64A19), Color(0xFFB7300A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkCardGradient = LinearGradient(
    colors: [Color(0xFF26211D), Color(0xFF1A1714)],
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
}
