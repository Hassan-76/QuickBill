import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../data/default_menu.dart';
import '../data/starter_kitchen.dart';
import '../models/menu_item.dart';

/// Database version 7: the data the AI features need (ADR-003..006).
///
/// - `menu_items`, `categories`: the menu moves out of SharedPreferences.
/// - `deal_items`: deals are bundles of other menu items.
/// - `ingredients`, `recipe_items`: ingredient stock and recipes.
/// - `order_items`: one row per order line with price and cost at sale time.
/// - `stock_transactions` gains `item_kind` and `order_id` so one ledger holds
///   both dish and ingredient movements.
Future<void> createV7Tables(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS menu_items (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      price REAL NOT NULL,
      cost REAL,
      category TEXT NOT NULL,
      item_type TEXT NOT NULL DEFAULT 'dish',
      is_active INTEGER NOT NULL DEFAULT 1,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS categories (
      name TEXT PRIMARY KEY,
      sort_order INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS deal_items (
      deal_id TEXT NOT NULL,
      menu_item_id TEXT NOT NULL,
      quantity INTEGER NOT NULL CHECK (quantity > 0),
      PRIMARY KEY (deal_id, menu_item_id)
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS ingredients (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL UNIQUE COLLATE NOCASE,
      unit TEXT NOT NULL,
      current_stock REAL NOT NULL DEFAULT 0,
      low_stock_threshold REAL NOT NULL DEFAULT 0,
      cost_per_unit REAL,
      last_restocked_at TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS recipe_items (
      menu_item_id TEXT NOT NULL,
      ingredient_id TEXT NOT NULL,
      quantity REAL NOT NULL CHECK (quantity > 0),
      PRIMARY KEY (menu_item_id, ingredient_id)
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS order_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      order_id TEXT NOT NULL,
      menu_item_id TEXT NOT NULL,
      name TEXT NOT NULL,
      category TEXT NOT NULL,
      item_type TEXT NOT NULL DEFAULT 'dish',
      quantity INTEGER NOT NULL,
      unit_price REAL NOT NULL,
      unit_cost REAL,
      line_total REAL NOT NULL
    )
  ''');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_order_items_order ON order_items(order_id)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_order_items_item ON order_items(menu_item_id)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_orders_datetime ON orders(dateTime)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_stock_tx_inventory ON stock_transactions(inventoryId)');
}

/// Adds the v7 ledger columns to an existing `stock_transactions` table.
Future<void> addLedgerColumns(DatabaseExecutor db) async {
  final cols = (await db.rawQuery('PRAGMA table_info(stock_transactions)'))
      .map((c) => c['name'])
      .toSet();
  if (!cols.contains('item_kind')) {
    await db.execute(
        "ALTER TABLE stock_transactions ADD COLUMN item_kind TEXT NOT NULL DEFAULT 'menu_item'");
  }
  if (!cols.contains('order_id')) {
    await db.execute('ALTER TABLE stock_transactions ADD COLUMN order_id TEXT');
  }
}

/// Fills `menu_items`/`categories` once.
///
/// If SharedPreferences holds a restaurant menu (catalog_version >= 3), it is
/// imported as-is. Otherwise the restaurant starter menu is seeded, together
/// with the starter ingredients, recipes and deals. Does nothing if the menu
/// table already has rows.
Future<void> importOrSeedMenu(DatabaseExecutor db) async {
  final existing = firstInt(
      await db.rawQuery('SELECT COUNT(*) FROM menu_items'));
  if ((existing ?? 0) > 0) return;

  final now = DateTime.now().toIso8601String();
  final prefs = await SharedPreferences.getInstance();
  final catalogVersion = prefs.getInt('catalog_version') ?? 1;
  final savedMenu = prefs.getString('custom_menu_items');

  List<MenuItem>? imported;
  if (catalogVersion >= 3 && savedMenu != null && savedMenu.isNotEmpty) {
    try {
      final saved = jsonDecode(savedMenu) as List;
      final items = <MenuItem>[];
      for (final m in saved) {
        // One unreadable item is left out; the rest of the menu is kept.
        try {
          final item = MenuItem.fromJson(m as Map<String, dynamic>);
          if (item.price.isFinite) items.add(item);
        } catch (e) {
          debugPrint('Menu import left out one item: $e');
        }
      }
      if (saved.isEmpty || items.isNotEmpty) imported = items;
    } catch (e) {
      debugPrint('Menu import failed, seeding defaults instead: $e');
    }
  }

  final source = imported ??
      [for (final m in kDefaultMenuItems) MenuItem.fromJson(m)];
  final categories = <String>[];
  var order = 0;
  for (final item in source) {
    final isStarterDeal =
        imported == null && kStarterDeals.containsKey(item.id);
    await db.insert('menu_items', {
      'id': item.id,
      'name': item.name.trim(),
      'price': item.price,
      'cost': item.cost,
      'category': item.category.trim(),
      'item_type': isStarterDeal ? MenuItemType.deal : item.itemType,
      'is_active': 1,
      'sort_order': order++,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    if (!categories.contains(item.category.trim())) {
      categories.add(item.category.trim());
    }
  }
  // Empty categories the owner created in the old version.
  if (imported != null) {
    for (final c in prefs.getStringList('custom_categories') ?? const []) {
      if (c.trim().isNotEmpty && !categories.contains(c.trim())) {
        categories.add(c.trim());
      }
    }
  }
  for (var i = 0; i < categories.length; i++) {
    await db.insert('categories', {'name': categories[i], 'sort_order': i},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  if (imported == null) await seedStarterKitchen(db, now);
}

/// Starter ingredients (with an opening stock entry in the ledger), recipes
/// and deal contents for the default menu.
///
/// [owners] maps a starter ingredient to the existing ingredient its recipe
/// lines should use, with the factor from the starter's unit to that one's.
/// [names] overrides starter names that are taken.
Future<void> seedStarterKitchen(DatabaseExecutor db, String now,
    {Map<String, (String, double)> owners = const {},
    Map<String, String> names = const {}}) async {
  for (final (id, name, unit, stock, low, cost) in kStarterIngredients) {
    if (owners.containsKey(id)) continue; // already in the kitchen
    await db.insert('ingredients', {
      'id': id,
      'name': names[id] ?? name,
      'unit': unit,
      'current_stock': stock,
      'low_stock_threshold': low,
      'cost_per_unit': cost,
      'last_restocked_at': now,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert('stock_transactions', {
      'id': 'open-$id',
      'inventoryId': id,
      'menuItemId': '',
      'type': 'restock',
      'quantity': stock,
      'previousStock': 0,
      'newStock': stock,
      'note': 'Opening stock',
      'createdAt': now,
      'item_kind': 'ingredient',
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  for (final MapEntry(key: dish, value: lines) in kStarterRecipes.entries) {
    for (final MapEntry(key: ing, value: qty) in lines.entries) {
      final (id, factor) = owners[ing] ?? (ing, 1.0);
      await db.insert('recipe_items',
          {'menu_item_id': dish, 'ingredient_id': id, 'quantity': qty * factor},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
  for (final MapEntry(key: deal, value: parts) in kStarterDeals.entries) {
    for (final MapEntry(key: item, value: qty) in parts.entries) {
      await db.insert('deal_items',
          {'deal_id': deal, 'menu_item_id': item, 'quantity': qty},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
}

/// Builds `order_items` rows from each existing order's `items_json`.
/// Cost at sale time is unknown for these old orders, so `unit_cost` is null.
Future<void> backfillOrderItems(DatabaseExecutor db) async {
  final orderCols =
      (await db.rawQuery('PRAGMA table_info(orders)')).map((c) => c['name']);
  if (!orderCols.contains('items_json')) return;
  final orders = await db.rawQuery('''
    SELECT id, items_json FROM orders
    WHERE id NOT IN (SELECT DISTINCT order_id FROM order_items)
  ''');
  for (final o in orders) {
    // Parse every line first and insert only when all of them parsed, so an
    // order is never left half-copied (the NOT IN guard would then skip it).
    final List<Map<String, Object?>> rows;
    try {
      final lines = jsonDecode(o['items_json'] as String) as List;
      rows = [
        for (final l in lines)
          {
            'order_id': o['id'],
            'menu_item_id': l['id'].toString(),
            'name': l['name'],
            'category': l['category'] ?? '',
            'item_type': l['itemType'] ?? MenuItemType.dish,
            'quantity': (l['quantity'] as num).toInt(),
            'unit_price': (l['price'] as num).toDouble(),
            'unit_cost': null,
            'line_total':
                (l['price'] as num).toDouble() * (l['quantity'] as num).toInt(),
          },
      ];
    } catch (e) {
      debugPrint('order_items backfill skipped order ${o['id']}: $e');
      continue;
    }
    try {
      for (final row in rows) {
        await db.insert('order_items', row);
      }
    } catch (e) {
      debugPrint('order_items backfill skipped order ${o['id']}: $e');
    }
  }
}

/// The first column of the first row as an int (for COUNT/MAX queries).
int? firstInt(List<Map<String, Object?>> rows) {
  if (rows.isEmpty || rows.first.isEmpty) return null;
  return (rows.first.values.first as num?)?.toInt();
}
