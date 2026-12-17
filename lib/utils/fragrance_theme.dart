import 'package:flutter/material.dart';

/// Haute Parfumerie Design System for QuickBill
/// Palette: Rose Gold & Velvet Noir (French luxury perfume boutique aesthetic)
class FragranceTheme {
  // Primary Rose Gold & Champagne Accent Colors
  static const Color roseGold = Color(0xFFD98875);
  static const Color roseGoldLight = Color(0xFFF5C2B6);
  static const Color roseGoldDark = Color(0xFFB85942);
  static const Color champagne = Color(0xFFF7E6DC);
  static const Color warmCopper = Color(0xFFC76D56);

  // Velvet Noir Dark Mode Surfaces
  static const Color velvetBg = Color(0xFF131112);
  static const Color velvetCard = Color(0xFF1E1A1B);
  static const Color velvetCardHigh = Color(0xFF282325);
  static const Color velvetCardHighest = Color(0xFF342D30);
  static const Color velvetBorder = Color(0xFF483C3F);
  static const Color velvetBorderSubtle = Color(0xFF352B2D);

  // Alabaster Light Mode Surfaces
  static const Color alabasterBg = Color(0xFFFAF7F6);
  static const Color alabasterCard = Color(0xFFFFFFFF);
  static const Color alabasterBorder = Color(0xFFEEDCD8);

  // Signature Gradients
  static const LinearGradient roseGoldGradient = LinearGradient(
    colors: [Color(0xFFEAA291), Color(0xFFC56B55)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient roseGoldShimmer = LinearGradient(
    colors: [Color(0xFFF8D1C7), Color(0xFFE08E7B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [Color(0xFFE49683), Color(0xFFB85842)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient velvetCardGradient = LinearGradient(
    colors: [Color(0xFF241F21), Color(0xFF1A1718)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient velvetCardSelectedGradient = LinearGradient(
    colors: [Color(0xFF342B2E), Color(0xFF221C1E)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Status Gradients (Fragrance Boutique Edition)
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
