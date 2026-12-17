import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cart_item.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/stock_transaction.dart';
import '../services/database_helper.dart';

class InventoryProvider with ChangeNotifier {
  List<InventoryItem> _items = [];
  List<InventoryItem> _lowStockItems = [];
  bool _isLoading = false;
  int _globalThreshold = 5;

  List<InventoryItem> get items => _items;
  List<InventoryItem> get lowStockItems => _lowStockItems;
  bool get isLoading => _isLoading;
  int get globalThreshold => _globalThreshold;

  int get totalProductsCount => _items.length;
  int get trackedCount => _items.where((i) => i.trackStock).length;
  int get lowStockCount =>
      _items.where((i) => i.isLowStock && !i.isOutOfStock).length;
  int get outOfStockCount => _items.where((i) => i.isOutOfStock).length;

  InventoryItem? getItemByMenuItemId(String menuItemId) {
    try {
      return _items.firstWhere((i) => i.menuItemId == menuItemId);
    } catch (_) {
      return null;
    }
  }

  InventoryProvider() {
    loadInventory();
  }

  /// Loads all inventory items, lazily creates database rows for any new menu items,
  /// and joins stock data with the latest product details.
  Future<void> loadInventory() async {
    _isLoading = true;
    notifyListeners();

    try {
      // 1. Fetch current menu items from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      _globalThreshold = prefs.getInt('global_low_stock_threshold') ?? 5;
      final customMenuJson = prefs.getString('custom_menu_items');
      final Map<String, MenuItem> menuMap = {};

      if (customMenuJson != null && customMenuJson.isNotEmpty) {
        try {
          final List<dynamic> decoded = jsonDecode(customMenuJson);
          for (final item in decoded) {
            final m = MenuItem.fromJson(item as Map<String, dynamic>);
            menuMap[m.id] = m;
          }
        } catch (e) {
          debugPrint('Error decoding menu in InventoryProvider: $e');
        }
      }

      // If empty (fresh install before MenuProvider finishes), load defaults
      if (menuMap.isEmpty) {
        const defaultItems = [
          {'id': '1', 'name': 'Royal Oud (100ml)', 'price': 6500.0, 'category': "Men's Perfumes"},
          {'id': '2', 'name': 'Sauvage Impression (100ml)', 'price': 5800.0, 'category': "Men's Perfumes"},
          {'id': '3', 'name': 'Aventus Noir (100ml)', 'price': 7200.0, 'category': "Men's Perfumes"},
          {'id': '4', 'name': 'Bleu Sapphire (50ml)', 'price': 4500.0, 'category': "Men's Perfumes"},
          {'id': '5', 'name': 'Velvet Rose & Jasmine (100ml)', 'price': 5500.0, 'category': "Women's Perfumes"},
          {'id': '6', 'name': 'Vanilla Bloom (50ml)', 'price': 4200.0, 'category': "Women's Perfumes"},
          {'id': '7', 'name': 'Miss Essence (100ml)', 'price': 6000.0, 'category': "Women's Perfumes"},
          {'id': '8', 'name': 'Midnight Amber (50ml)', 'price': 4800.0, 'category': "Women's Perfumes"},
          {'id': '9', 'name': 'Baccarat Rouge Vibe (50ml)', 'price': 8500.0, 'category': 'Unisex Fragrances'},
          {'id': '10', 'name': 'Tobacco Vanille (100ml)', 'price': 7500.0, 'category': 'Unisex Fragrances'},
          {'id': '11', 'name': 'Smoky Wood & Bergamot (50ml)', 'price': 5200.0, 'category': 'Unisex Fragrances'},
          {'id': '12', 'name': 'Pure White Musk Attar (12ml)', 'price': 2200.0, 'category': 'Attars & Oils'},
          {'id': '13', 'name': 'Royal Dehn Al Oud (6ml)', 'price': 3800.0, 'category': 'Attars & Oils'},
          {'id': '14', 'name': 'Golden Amber Attar (12ml)', 'price': 2500.0, 'category': 'Attars & Oils'},
          {'id': '15', 'name': 'Citrus Sparkle Mist (250ml)', 'price': 2800.0, 'category': 'Body Mists & Sprays'},
          {'id': '16', 'name': 'Lavender Dream Mist (250ml)', 'price': 2800.0, 'category': 'Body Mists & Sprays'},
        ];
        for (final d in defaultItems) {
          final m = MenuItem.fromJson(d);
          menuMap[m.id] = m;
        }
      }

      // 2. Ensure each menu item has an inventory row (lazy initialization)
      for (final m in menuMap.values) {
        await DatabaseHelper.instance.initInventoryForItem(
          m.id,
          initialStock: 15,
          lowStockThreshold: _globalThreshold,
          trackStock: true,
        );
      }

      // 3. Fetch all inventory records from SQLite
      final invMaps = await DatabaseHelper.instance.getAllInventory();
      final Map<String, Map<String, dynamic>> invDbMap = {
        for (final m in invMaps) (m['menuItemId'] as String): m
      };

      // 4. Construct InventoryItem list
      final List<InventoryItem> itemsList = [];
      for (final m in menuMap.values) {
        final invData = invDbMap[m.id];
        if (invData != null) {
          final item = InventoryItem(
            id: invData['id'] as String,
            menuItemId: m.id,
            itemName: m.name,
            category: m.category,
            price: m.price,
            currentStock: (invData['currentStock'] as num?)?.toInt() ?? 0,
            lowStockThreshold:
                (invData['lowStockThreshold'] as num?)?.toInt() ?? _globalThreshold,
            lastRestockedAt: invData['lastRestockedAt'] != null &&
                    invData['lastRestockedAt'].toString().isNotEmpty
                ? DateTime.tryParse(invData['lastRestockedAt'] as String)
                : null,
            trackStock: invData['trackStock'] == 1,
          );
          itemsList.add(item);
        }
      }

      _items = itemsList;
      _lowStockItems = _items.where((i) => i.isLowStock).toList();
    } catch (e) {
      debugPrint('Error loading inventory in provider: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Refreshes the low stock items list.
  Future<void> loadLowStockItems() async {
    _lowStockItems = _items.where((i) => i.isLowStock).toList();
    notifyListeners();
  }

  /// Restocks an item by adding the specified quantity.
  Future<void> restockItem(
    String menuItemId,
    int addQuantity, {
    String note = '',
  }) async {
    if (addQuantity <= 0) return;
    final item = getItemByMenuItemId(menuItemId);
    final currentStock = item?.currentStock ?? 0;
    final newStock = currentStock + addQuantity;

    await DatabaseHelper.instance.updateStock(
      menuItemId,
      newStock,
      'restock',
      note.isEmpty ? 'Restocked +$addQuantity units' : note,
    );
    await loadInventory();
  }

  /// Adjusts an item's stock directly to a new absolute quantity.
  Future<void> adjustStock(
    String menuItemId,
    int newAbsoluteStock, {
    String note = '',
  }) async {
    await DatabaseHelper.instance.updateStock(
      menuItemId,
      newAbsoluteStock,
      'adjustment',
      note.isEmpty ? 'Manual stock adjustment to $newAbsoluteStock' : note,
    );
    await loadInventory();
  }

  /// Toggles stock tracking on or off.
  Future<void> setTracking(String menuItemId, bool enabled) async {
    await DatabaseHelper.instance.setTrackStock(menuItemId, enabled);
    await loadInventory();
  }

  /// Sets the low stock warning threshold globally for all perfumes.
  Future<void> setGlobalThreshold(int threshold) async {
    if (threshold <= 0) threshold = 1;
    _globalThreshold = threshold;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('global_low_stock_threshold', threshold);
    await DatabaseHelper.instance.setGlobalLowStockThreshold(threshold);
    await loadInventory();
  }

  /// Sets the low stock warning threshold.
  Future<void> setThreshold(String menuItemId, int threshold) async {
    await DatabaseHelper.instance.setLowStockThreshold(menuItemId, threshold);
    await loadInventory();
  }

  /// Deducts stock for completed orders.
  Future<void> deductForSale(List<CartItem> cartItems) async {
    if (cartItems.isEmpty) return;
    await DatabaseHelper.instance.deductStockForSale(cartItems);
    await loadInventory();
  }

  /// Retrieves full audit transaction history for a specific item.
  Future<List<StockTransaction>> getHistory(String menuItemId) async {
    final rawList =
        await DatabaseHelper.instance.getStockTransactions(menuItemId);
    return rawList.map((m) => StockTransaction.fromJson(m)).toList();
  }
}
