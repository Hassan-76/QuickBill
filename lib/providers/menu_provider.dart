import 'package:flutter/material.dart';
import '../models/menu_item.dart';
import '../services/database_helper.dart';
import '../services/menu_repository.dart';

/// The menu shown on the till. Backed by the `menu_items` and `categories`
/// tables (ADR-003); the first open of a v7 database imports the old
/// SharedPreferences menu or seeds the restaurant starter menu.
class MenuProvider with ChangeNotifier {
  List<MenuItem> _items = [];
  List<String> _categories = [];

  /// Completes when the first load has finished.
  late final Future<void> ready;

  MenuProvider() {
    ready = reload();
  }

  /// Why the last load failed, or null. The menu loaded before it is kept.
  Object? get loadError => _loadError;
  Object? _loadError;

  List<MenuItem> get items => _items;

  /// Categories with items first (in menu order), then empty categories.
  List<String> get categories {
    final seen = <String>{};
    final result = <String>[];
    for (final c in [..._categories, ..._items.map((i) => i.category)]) {
      final clean = c.trim();
      if (clean.isNotEmpty && seen.add(clean)) result.add(clean);
    }
    return result;
  }

  List<MenuItem> itemsByCategory(String category) =>
      _items.where((i) => i.category.trim() == category.trim()).toList();

  MenuItem? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> reload() async {
    try {
      _items = await MenuRepository.activeItems();
      _categories = await MenuRepository.categories();
      _loadError = null;
    } catch (e) {
      debugPrint('Error loading menu: $e');
      _loadError = e;
    }
    notifyListeners();
  }

  /// Adds a new item to the menu.
  Future<MenuItem> addItem({
    required String name,
    required double price,
    required String category,
    int initialStock = 0,
    bool trackStock = false,
    String itemType = MenuItemType.dish,
    double? cost,
  }) async {
    if (initialStock < 0) initialStock = 0;
    final cleanCategory = category.trim().isEmpty ? 'General' : category.trim();
    final item = MenuItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.trim(),
      price: price,
      category: cleanCategory,
      cost: cost,
      itemType: itemType,
    );
    await MenuRepository.insert(item);
    await DatabaseHelper.instance.initInventoryForItem(
      item.id,
      initialStock: initialStock,
      trackStock: trackStock,
    );
    await reload();
    return item;
  }

  /// Updates an existing item's name, price and category (and optionally
  /// its type).
  Future<bool> updateItem({
    required String id,
    required String name,
    required double price,
    required String category,
    String? itemType,
  }) async {
    final current = byId(id);
    if (current == null) return false;
    final cleanCategory = category.trim().isEmpty ? 'General' : category.trim();
    await MenuRepository.update(current.copyWith(
      name: name.trim(),
      price: price,
      category: cleanCategory,
      itemType: itemType,
    ));
    await reload();
    return true;
  }

  /// Sets (or clears, with null) the owner's manual cost for an item.
  Future<void> setCost(String id, double? cost) async {
    await MenuRepository.setCost(id, cost);
    await reload();
  }

  /// Removes an item from the menu. It is hidden, not deleted, so old orders
  /// and reports keep its name.
  Future<bool> removeItem(String itemId) async {
    if (byId(itemId) == null) return false;
    await MenuRepository.hide(itemId);
    await reload();
    return true;
  }

  Future<void> updatePrice(String itemId, double newPrice) async {
    final current = byId(itemId);
    if (current == null) return;
    await MenuRepository.update(current.copyWith(price: newPrice));
    await reload();
  }

  Future<void> addCategory(String categoryName) async {
    final clean = categoryName.trim();
    if (clean.isEmpty) return;
    await MenuRepository.addCategory(clean);
    await reload();
  }

  /// Deletes a category and removes (hides) all items in it.
  Future<void> deleteCategory(String categoryName) async {
    await MenuRepository.removeCategory(categoryName.trim());
    await reload();
  }

  /// Back to the restaurant starter menu, recipes and deals.
  Future<void> resetToDefaults() async {
    await MenuRepository.resetToDefaults();
    await reload();
  }
}
