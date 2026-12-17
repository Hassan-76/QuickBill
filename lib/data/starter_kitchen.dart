/// Starter ingredients, recipes and deals for the default menu
/// (lib/data/default_menu.dart), seeded on a fresh install only.
///
/// Costs are realistic 2026 Lahore wholesale estimates so profit and menu
/// analysis work out of the box. They are starting values: the owner should
/// correct them, and restocking with a purchase price updates them.
library;

/// id, name, unit, starting stock, low-stock threshold, Rs per unit.
const List<(String, String, String, double, double, double)>
    kStarterIngredients = [
  ('ing-chicken', 'Chicken (boneless)', 'kg', 20, 5, 900),
  ('ing-beef', 'Beef mince', 'kg', 8, 2, 1400),
  ('ing-rice', 'Basmati rice', 'kg', 25, 5, 400),
  ('ing-flour', 'Flour (atta/maida)', 'kg', 15, 3, 150),
  ('ing-oil', 'Cooking oil', 'L', 15, 4, 600),
  ('ing-potato', 'Potatoes', 'kg', 20, 5, 120),
  ('ing-yogurt', 'Yogurt', 'kg', 6, 2, 300),
  ('ing-tomato', 'Tomatoes', 'kg', 10, 3, 200),
  ('ing-onion', 'Onions', 'kg', 10, 3, 150),
  ('ing-cucumber', 'Cucumber', 'kg', 4, 1, 150),
  ('ing-spice', 'Spice mix', 'kg', 3, 0.5, 2000),
  ('ing-bun', 'Burger bun', 'pcs', 60, 15, 40),
  ('ing-cheese', 'Cheese slice', 'pcs', 50, 10, 30),
  ('ing-paratha', 'Frozen paratha', 'pcs', 40, 10, 35),
  ('ing-drink-345', 'Soft drink 345ml', 'pcs', 48, 12, 80),
  ('ing-drink-1500', 'Soft drink 1.5L', 'pcs', 12, 4, 200),
  ('ing-water', 'Mineral water 500ml', 'pcs', 48, 12, 50),
  ('ing-milk', 'Milk', 'L', 10, 3, 260),
  ('ing-tea', 'Tea leaves', 'kg', 2, 0.5, 1600),
  ('ing-sugar', 'Sugar', 'kg', 8, 2, 160),
  ('ing-lemon', 'Lemons', 'kg', 3, 1, 300),
  ('ing-mint', 'Mint', 'kg', 1, 0.3, 400),
];

/// Recipe per default menu id: ingredient id -> quantity per dish.
const Map<String, Map<String, double>> kStarterRecipes = {
  '1': {'ing-chicken': 0.15, 'ing-flour': 0.05, 'ing-oil': 0.05, 'ing-bun': 1, 'ing-spice': 0.005}, // Zinger
  '2': {'ing-chicken': 0.12, 'ing-bun': 1, 'ing-oil': 0.03, 'ing-cheese': 1}, // Chicken burger
  '3': {'ing-beef': 0.15, 'ing-bun': 1, 'ing-cheese': 1, 'ing-onion': 0.03, 'ing-oil': 0.02}, // Smash
  '4': {'ing-chicken': 0.15, 'ing-bun': 1, 'ing-spice': 0.005, 'ing-tomato': 0.03}, // Grilled
  '5': {'ing-chicken': 0.12, 'ing-rice': 0.15, 'ing-oil': 0.03, 'ing-spice': 0.01, 'ing-onion': 0.04, 'ing-yogurt': 0.02}, // Biryani single
  '6': {'ing-chicken': 0.24, 'ing-rice': 0.3, 'ing-oil': 0.06, 'ing-spice': 0.02, 'ing-onion': 0.08, 'ing-yogurt': 0.04}, // Biryani full
  '7': {'ing-beef': 0.12, 'ing-rice': 0.15, 'ing-oil': 0.03, 'ing-onion': 0.04, 'ing-spice': 0.005}, // Pulao
  '8': {'ing-yogurt': 0.1, 'ing-cucumber': 0.02}, // Raita
  '9': {'ing-chicken': 0.5, 'ing-tomato': 0.25, 'ing-oil': 0.08, 'ing-spice': 0.02, 'ing-yogurt': 0.05}, // Karahi half
  '10': {'ing-chicken': 1.0, 'ing-tomato': 0.5, 'ing-oil': 0.15, 'ing-spice': 0.04, 'ing-yogurt': 0.1}, // Karahi full
  '11': {'ing-chicken': 0.25, 'ing-spice': 0.01, 'ing-yogurt': 0.03}, // Tikka
  '12': {'ing-beef': 0.2, 'ing-onion': 0.03, 'ing-spice': 0.01}, // Seekh kebab
  '13': {'ing-flour': 0.12}, // Naan
  '14': {'ing-chicken': 0.1, 'ing-paratha': 1, 'ing-onion': 0.02, 'ing-spice': 0.005}, // Paratha roll
  '15': {'ing-potato': 0.2, 'ing-oil': 0.04}, // Fries
  '16': {'ing-potato': 0.25, 'ing-oil': 0.05, 'ing-cheese': 2, 'ing-chicken': 0.05}, // Loaded fries
  '17': {'ing-tomato': 0.05, 'ing-onion': 0.05, 'ing-cucumber': 0.05}, // Salad
  '18': {'ing-drink-345': 1},
  '19': {'ing-drink-1500': 1},
  '20': {'ing-lemon': 0.05, 'ing-mint': 0.02, 'ing-sugar': 0.03}, // Mint margarita
  '21': {'ing-yogurt': 0.25, 'ing-sugar': 0.03}, // Lassi
  '22': {'ing-water': 1},
  '23': {'ing-milk': 0.15, 'ing-tea': 0.005, 'ing-sugar': 0.015}, // Chai
};

/// Deal id -> component menu id -> quantity per deal.
const Map<String, Map<String, int>> kStarterDeals = {
  '24': {'1': 1, '15': 1, '18': 1}, // Zinger + Fries + Drink
  '25': {'5': 1, '8': 1, '18': 1}, // Biryani + Raita + Drink
  '26': {'10': 1, '13': 4, '19': 1}, // Full Karahi + 4 Naan + 1.5L
};
