/// The starter menu for a new install: a Pakistani café / fast-food menu.
///
/// This is the single source for default items. MenuProvider and
/// InventoryProvider both read it (they used to keep separate copies).
/// Prices are in PKR. IDs are strings '1'..'26'; items added later in the app
/// use millisecondsSinceEpoch, so the two never clash.
///
/// Items 24-26 are deals: bundles defined in lib/data/starter_kitchen.dart.
const List<Map<String, dynamic>> kDefaultMenuItems = [
  // Burgers
  {'id': '1', 'name': 'Zinger Burger', 'price': 650.0, 'category': 'Burgers'},
  {'id': '2', 'name': 'Chicken Burger', 'price': 550.0, 'category': 'Burgers'},
  {'id': '3', 'name': 'Beef Smash Burger', 'price': 850.0, 'category': 'Burgers'},
  {'id': '4', 'name': 'Grilled Chicken Burger', 'price': 750.0, 'category': 'Burgers'},

  // Biryani & Rice
  {'id': '5', 'name': 'Chicken Biryani (Single)', 'price': 450.0, 'category': 'Biryani & Rice'},
  {'id': '6', 'name': 'Chicken Biryani (Full)', 'price': 800.0, 'category': 'Biryani & Rice'},
  {'id': '7', 'name': 'Beef Pulao', 'price': 500.0, 'category': 'Biryani & Rice'},
  {'id': '8', 'name': 'Raita', 'price': 80.0, 'category': 'Biryani & Rice'},

  // Karahi & BBQ
  {'id': '9', 'name': 'Chicken Karahi (Half)', 'price': 1400.0, 'category': 'Karahi & BBQ'},
  {'id': '10', 'name': 'Chicken Karahi (Full)', 'price': 2600.0, 'category': 'Karahi & BBQ'},
  {'id': '11', 'name': 'Chicken Tikka (Leg)', 'price': 450.0, 'category': 'Karahi & BBQ'},
  {'id': '12', 'name': 'Seekh Kebab (4 pcs)', 'price': 600.0, 'category': 'Karahi & BBQ'},
  {'id': '13', 'name': 'Naan', 'price': 50.0, 'category': 'Karahi & BBQ'},

  // Rolls & Sides
  {'id': '14', 'name': 'Chicken Paratha Roll', 'price': 350.0, 'category': 'Rolls & Sides'},
  {'id': '15', 'name': 'Fries (Regular)', 'price': 250.0, 'category': 'Rolls & Sides'},
  {'id': '16', 'name': 'Loaded Fries', 'price': 550.0, 'category': 'Rolls & Sides'},
  {'id': '17', 'name': 'Fresh Salad', 'price': 150.0, 'category': 'Rolls & Sides'},

  // Drinks
  {'id': '18', 'name': 'Soft Drink (345ml)', 'price': 120.0, 'category': 'Drinks'},
  {'id': '19', 'name': 'Soft Drink (1.5L)', 'price': 280.0, 'category': 'Drinks'},
  {'id': '20', 'name': 'Mint Margarita', 'price': 350.0, 'category': 'Drinks'},
  {'id': '21', 'name': 'Sweet Lassi', 'price': 250.0, 'category': 'Drinks'},
  {'id': '22', 'name': 'Mineral Water (500ml)', 'price': 80.0, 'category': 'Drinks'},
  {'id': '23', 'name': 'Doodh Patti Chai', 'price': 120.0, 'category': 'Drinks'},

  // Deals
  {'id': '24', 'name': 'Burger Deal (Zinger + Fries + Drink)', 'price': 899.0, 'category': 'Deals'},
  {'id': '25', 'name': 'Biryani Deal (Biryani + Raita + Drink)', 'price': 599.0, 'category': 'Deals'},
  {'id': '26', 'name': 'Family Karahi Deal (Full Karahi + 4 Naan + 1.5L Drink)', 'price': 2899.0, 'category': 'Deals'},
];
