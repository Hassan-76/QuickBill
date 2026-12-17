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

/// An accent colour per category, so the counter can tell sections apart at
/// a glance. Known categories get a food-like hue; anything else gets a
/// stable colour picked from its name.
Color categoryColor(String category) {
  final c = category.trim().toLowerCase();
  bool has(List<String> words) => words.any(c.contains);
  if (has(['burger'])) return const Color(0xFFFFB13B); // toasted bun
  if (has(['biryani', 'rice', 'pulao'])) return const Color(0xFFFFD166); // saffron
  if (has(['karahi', 'bbq', 'grill', 'tikka'])) return const Color(0xFFFF5D47); // coal red
  if (has(['roll', 'side', 'snack'])) return const Color(0xFF5BD69A); // mint chutney
  if (has(['drink', 'beverage', 'shake', 'juice'])) return const Color(0xFF4CC9F0); // ice
  if (has(['deal', 'combo'])) return const Color(0xFFC18CFF); // offer purple
  if (has(['dessert', 'sweet'])) return const Color(0xFFFF8FC7); // rose
  const others = [
    Color(0xFFFF9F68),
    Color(0xFF7BDFF2),
    Color(0xFFB8E986),
    Color(0xFFF7A1C4),
    Color(0xFFA0A7FF),
  ];
  return others[c.codeUnits.fold<int>(0, (a, b) => a + b) % others.length];
}
