import 'package:flutter/material.dart';

/// Returns an icon for a menu item, from keywords in its name, then its
/// category. Unknown items get a generic dish icon.
IconData getMenuItemIcon(String name, String category) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);

  if (has(['deal', 'combo', 'family', 'platter'])) return Icons.local_offer;
  if (has(['burger', 'zinger', 'smash'])) return Icons.lunch_dining;
  if (has(['biryani', 'pulao', 'rice'])) return Icons.rice_bowl;
  if (has(['karahi', 'handi', 'curry', 'qorma', 'nihari'])) {
    return Icons.soup_kitchen;
  }
  if (has(['tikka', 'kebab', 'kabab', 'bbq', 'boti', 'grill'])) {
    return Icons.outdoor_grill;
  }
  if (has(['roll', 'paratha', 'wrap', 'shawarma'])) return Icons.kebab_dining;
  if (has(['fries', 'chips'])) return Icons.fastfood;
  if (has(['naan', 'roti', 'bread'])) return Icons.bakery_dining;
  if (has(['salad', 'raita'])) return Icons.eco;
  if (has(['pizza'])) return Icons.local_pizza;
  if (has(['chai', 'tea', 'coffee'])) return Icons.coffee;
  if (has(['ice cream', 'kheer', 'dessert', 'halwa', 'gulab'])) {
    return Icons.icecream;
  }
  if (has(['drink', 'margarita', 'lassi', 'water', 'juice', 'shake', 'cola'])) {
    return Icons.local_drink;
  }

  switch (category.trim().toLowerCase()) {
    case 'burgers':
      return Icons.lunch_dining;
    case 'biryani & rice':
    case 'rice':
      return Icons.rice_bowl;
    case 'karahi & bbq':
    case 'bbq':
      return Icons.outdoor_grill;
    case 'rolls & sides':
    case 'sides':
      return Icons.fastfood;
    case 'drinks':
    case 'beverages':
      return Icons.local_drink;
    case 'desserts':
      return Icons.icecream;
    case 'deals':
      return Icons.local_offer;
    default:
      return Icons.restaurant;
  }
}
