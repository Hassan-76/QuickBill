import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/menu_item.dart';
import '../services/database_helper.dart';

class MenuProvider with ChangeNotifier {
  List<MenuItem> _items = [];
  List<String> _customCategories = [];

  static const List<Map<String, dynamic>> _defaultItems = [
    // Men's Perfumes
    {'id': '1', 'name': 'Royal Oud (100ml)', 'price': 6500.00, 'category': "Men's Perfumes"},
    {'id': '2', 'name': 'Sauvage Impression (100ml)', 'price': 5800.00, 'category': "Men's Perfumes"},
    {'id': '3', 'name': 'Aventus Noir (100ml)', 'price': 7200.00, 'category': "Men's Perfumes"},
    {'id': '4', 'name': 'Bleu Sapphire (50ml)', 'price': 4500.00, 'category': "Men's Perfumes"},

    // Women's Perfumes
    {'id': '5', 'name': 'Velvet Rose & Jasmine (100ml)', 'price': 5500.00, 'category': "Women's Perfumes"},
    {'id': '6', 'name': 'Vanilla Bloom (50ml)', 'price': 4200.00, 'category': "Women's Perfumes"},
    {'id': '7', 'name': 'Miss Essence (100ml)', 'price': 6000.00, 'category': "Women's Perfumes"},
    {'id': '8', 'name': 'Midnight Amber (50ml)', 'price': 4800.00, 'category': "Women's Perfumes"},

    // Unisex Fragrances
    {'id': '9', 'name': 'Baccarat Rouge Vibe (50ml)', 'price': 8500.00, 'category': 'Unisex Fragrances'},
    {'id': '10', 'name': 'Tobacco Vanille (100ml)', 'price': 7500.00, 'category': 'Unisex Fragrances'},
    {'id': '11', 'name': 'Smoky Wood & Bergamot (50ml)', 'price': 5200.00, 'category': 'Unisex Fragrances'},

    // Attars & Oils
    {'id': '12', 'name': 'Pure White Musk Attar (12ml)', 'price': 2200.00, 'category': 'Attars & Oils'},
    {'id': '13', 'name': 'Royal Dehn Al Oud (6ml)', 'price': 3800.00, 'category': 'Attars & Oils'},
    {'id': '14', 'name': 'Golden Amber Attar (12ml)', 'price': 2500.00, 'category': 'Attars & Oils'},

    // Body Mists & Sprays
    {'id': '15', 'name': 'Citrus Sparkle Mist (250ml)', 'price': 2800.00, 'category': 'Body Mists & Sprays'},
    {'id': '16', 'name': 'Lavender Dream Mist (250ml)', 'price': 2800.00, 'category': 'Body Mists & Sprays'},
  ];

  List<MenuItem> get items => _items;

  List<String> get categories {
    final seen = <String>{};
    final result = <String>[];
    for (final item in _items) {
      final c = item.category.trim();
      if (c.isNotEmpty && seen.add(c)) {
        result.add(c);
      }
    }
    for (final cat in _customCategories) {
      final c = cat.trim();
      if (c.isNotEmpty && seen.add(c)) {
        result.add(c);
      }
    }
    return result;
  }

  List<MenuItem> itemsByCategory(String category) =>
      _items.where((i) => i.category.trim() == category.trim()).toList();

  MenuProvider() {
    _loadMenu();
  }

  Future<void> _loadMenu() async {
    final prefs = await SharedPreferences.getInstance();

    final int catalogVersion = prefs.getInt('catalog_version') ?? 1;
    if (catalogVersion < 2) {
      await prefs.setInt('catalog_version', 2);
      await prefs.remove('custom_menu_items');
      await prefs.remove('custom_categories');
      await prefs.remove('menu_prices');
    }

    final List<String>? savedCategories =
        prefs.getStringList('custom_categories');
    if (savedCategories != null) {
      _customCategories = List.from(savedCategories);
    }

    final String? savedMenuJson = prefs.getString('custom_menu_items');
    if (savedMenuJson != null && savedMenuJson.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(savedMenuJson);
        _items = decoded
            .map((data) => MenuItem.fromJson(data as Map<String, dynamic>))
            .toList();
        notifyListeners();
        return;
      } catch (e) {
        debugPrint('Error loading custom menu items: $e');
      }
    }

    // Migration / fallback from old menu_prices key
    final String? savedPrices = prefs.getString('menu_prices');
    Map<String, double> priceOverrides = {};
    if (savedPrices != null) {
      try {
        final Map<String, dynamic> decoded = jsonDecode(savedPrices);
        priceOverrides =
            decoded.map((k, v) => MapEntry(k, (v as num).toDouble()));
      } catch (_) {}
    }

    _items = _defaultItems.map((data) {
      final item = MenuItem.fromJson(data);
      if (priceOverrides.containsKey(item.id)) {
        item.price = priceOverrides[item.id]!;
      }
      return item;
    }).toList();

    await _saveMenu();
    notifyListeners();
  }

  Future<void> _saveMenu() async {
    final prefs = await SharedPreferences.getInstance();
    final itemsJson = jsonEncode(_items.map((i) => i.toJson()).toList());
    await prefs.setString('custom_menu_items', itemsJson);

    // Keep menu_prices updated for backward compatibility
    final Map<String, double> prices = {};
    for (var item in _items) {
      prices[item.id] = item.price;
    }
    await prefs.setString('menu_prices', jsonEncode(prices));
    await prefs.setStringList('custom_categories', _customCategories);
  }

  /// Adds a new product to the menu.
  Future<MenuItem> addItem({
    required String name,
    required double price,
    required String category,
    int initialStock = 0,
    bool trackStock = true,
  }) async {
    if (initialStock < 0) initialStock = 0;
    final cleanCategory =
        category.trim().isEmpty ? 'General' : category.trim();
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final newItem = MenuItem(
      id: id,
      name: name.trim(),
      price: price,
      category: cleanCategory,
    );

    _items.add(newItem);
    if (!_customCategories.contains(cleanCategory)) {
      _customCategories.add(cleanCategory);
    }

    notifyListeners();
    await _saveMenu();
    await DatabaseHelper.instance.initInventoryForItem(
      newItem.id,
      initialStock: initialStock,
      trackStock: trackStock,
    );
    return newItem;
  }

  /// Updates an existing product's details.
  Future<bool> updateItem({
    required String id,
    required String name,
    required double price,
    required String category,
  }) async {
    final index = _items.indexWhere((i) => i.id == id);
    if (index >= 0) {
      final cleanCategory =
          category.trim().isEmpty ? 'General' : category.trim();
      _items[index].name = name.trim();
      _items[index].price = price;
      _items[index].category = cleanCategory;
      if (!_customCategories.contains(cleanCategory)) {
        _customCategories.add(cleanCategory);
      }
      notifyListeners();
      await _saveMenu();
      return true;
    }
    return false;
  }

  /// Removes a product by its ID.
  Future<bool> removeItem(String itemId) async {
    final index = _items.indexWhere((i) => i.id == itemId);
    if (index >= 0) {
      _items.removeAt(index);
      notifyListeners();
      await _saveMenu();
      await DatabaseHelper.instance.deleteInventoryForItem(itemId);
      return true;
    }
    return false;
  }

  /// Updates price only (keeps existing behavior).
  Future<void> updatePrice(String itemId, double newPrice) async {
    final index = _items.indexWhere((i) => i.id == itemId);
    if (index >= 0) {
      _items[index].price = newPrice;
      notifyListeners();
      await _saveMenu();
    }
  }

  /// Adds a new category name.
  Future<void> addCategory(String categoryName) async {
    final clean = categoryName.trim();
    if (clean.isNotEmpty && !_customCategories.contains(clean)) {
      _customCategories.add(clean);
      notifyListeners();
      await _saveMenu();
    }
  }

  /// Deletes a category and removes all items belonging to it.
  Future<void> deleteCategory(String categoryName) async {
    final clean = categoryName.trim();
    _customCategories.remove(clean);
    _items.removeWhere((item) => item.category.trim() == clean);
    notifyListeners();
    await _saveMenu();
  }

  /// Resets menu back to default factory items.
  Future<void> resetToDefaults() async {
    _items = _defaultItems.map((data) => MenuItem.fromJson(data)).toList();
    _customCategories.clear();
    notifyListeners();
    await _saveMenu();
  }
}
