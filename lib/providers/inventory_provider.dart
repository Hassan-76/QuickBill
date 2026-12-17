import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cart_item.dart';
import '../models/inventory_item.dart';
import '../data/default_menu.dart';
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
        const defaultItems = kDefaultMenuItems;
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

  /// Sets the low stock warning threshold globally for all items.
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
