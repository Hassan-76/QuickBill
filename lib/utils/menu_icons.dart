import 'package:flutter/material.dart';

/// Returns a contextual icon for a fragrance/product based on its name and category.
IconData getMenuItemIcon(String name, String category) {
  final lowerName = name.toLowerCase();

  // Name keywords for fragrances
  if (lowerName.contains('oud') ||
      lowerName.contains('wood') ||
      lowerName.contains('cedar') ||
      lowerName.contains('sandal')) {
    return Icons.spa;
  }
  if (lowerName.contains('rose') ||
      lowerName.contains('jasmine') ||
      lowerName.contains('bloom') ||
      lowerName.contains('blossom') ||
      lowerName.contains('floral') ||
      lowerName.contains('orchid') ||
      lowerName.contains('lavender')) {
    return Icons.local_florist;
  }
  if (lowerName.contains('musk') ||
      lowerName.contains('amber') ||
      lowerName.contains('oil') ||
      lowerName.contains('attar') ||
      lowerName.contains('droplet') ||
      lowerName.contains('pure')) {
    return Icons.water_drop;
  }
  if (lowerName.contains('mist') ||
      lowerName.contains('spray') ||
      lowerName.contains('breeze') ||
      lowerName.contains('air') ||
      lowerName.contains('fresh')) {
    return Icons.air;
  }
  if (lowerName.contains('aventus') ||
      lowerName.contains('sauvage') ||
      lowerName.contains('bleu') ||
      lowerName.contains('homme') ||
      lowerName.contains('man') ||
      lowerName.contains('men')) {
    return Icons.male;
  }
  if (lowerName.contains('femme') ||
      lowerName.contains('woman') ||
      lowerName.contains('women') ||
      lowerName.contains('miss') ||
      lowerName.contains('queen')) {
    return Icons.female;
  }
  if (lowerName.contains('baccarat') ||
      lowerName.contains('roughe') ||
      lowerName.contains('royal') ||
      lowerName.contains('crystal') ||
      lowerName.contains('sapphire') ||
      lowerName.contains('diamond') ||
      lowerName.contains('luxury') ||
      lowerName.contains('gold')) {
    return Icons.diamond_outlined;
  }
  if (lowerName.contains('set') ||
      lowerName.contains('gift') ||
      lowerName.contains('box') ||
      lowerName.contains('discovery') ||
      lowerName.contains('pack')) {
    return Icons.card_giftcard;
  }
  if (lowerName.contains('tobacco') ||
      lowerName.contains('vanille') ||
      lowerName.contains('vanilla') ||
      lowerName.contains('smoke')) {
    return Icons.flare;
  }

  // Category fallback
  switch (category.trim()) {
    case "Men's Perfumes":
    case "Men's Fragrances":
    case 'Men':
      return Icons.male;
    case "Women's Perfumes":
    case "Women's Fragrances":
    case 'Women':
      return Icons.female;
    case 'Unisex Fragrances':
    case 'Unisex':
      return Icons.auto_awesome;
    case 'Attars & Oils':
    case 'Attars':
    case 'Oils':
      return Icons.water_drop;
    case 'Body Mists & Sprays':
    case 'Body Mists':
    case 'Mists':
      return Icons.air;
    case 'Gift Sets':
    case 'Sets':
      return Icons.card_giftcard;
    default:
      return Icons.auto_awesome;
  }
}
