import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../data/default_menu.dart';
import '../data/starter_kitchen.dart';
import '../models/kitchen.dart';
import '../models/menu_item.dart';
import 'database_helper.dart';
import 'kitchen_repository.dart';
import 'schema_v7.dart';

/// The menu, stored in SQLite (ADR-003).
///
/// Removing an item or category **hides** it (`is_active = 0`) rather than
/// deleting it, so old orders, recipes and reports still resolve its name.
class MenuRepository {
  MenuRepository._();

  static Future<Database> get _db => DatabaseHelper.instance.database;

  /// Active items in menu order.
  static Future<List<MenuItem>> activeItems() async {
    final rows = await (await _db).query('menu_items',
        where: 'is_active = 1', orderBy: 'sort_order, created_at');
    return rows.map(MenuItem.fromRow).toList();
  }

  /// Category names in display order (includes empty categories).
  static Future<List<String>> categories() async {
    final rows =
        await (await _db).query('categories', orderBy: 'sort_order, name');
    return rows.map((r) => r['name'] as String).toList();
  }

  static void _checkMoney(MenuItem item) {
    final cost = item.cost ?? 0;
    if (!item.price.isFinite || item.price < 0 || !cost.isFinite || cost < 0) {
      throw ArgumentError('Price and cost must be 0 or more');
    }
  }

  static Future<void> insert(MenuItem item) async {
    _checkMoney(item);
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final maxOrder = firstInt(await txn
              .rawQuery('SELECT COALESCE(MAX(sort_order), 0) FROM menu_items')) ??
          0;
      await txn.insert('menu_items', {
        'id': item.id,
        'name': item.name,
        'price': item.price,
        'cost': item.cost,
        'category': item.category,
        'item_type': item.itemType,
        'is_active': 1,
        'sort_order': maxOrder + 1,
        'created_at': now,
        'updated_at': now,
      });
      await _ensureCategory(txn, item.category);
    });
  }

  /// Saves name, price, category, cost and type.
  static Future<void> update(MenuItem item, {bool clearCost = false}) async {
    _checkMoney(item);
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update(
          'menu_items',
          {
            'name': item.name,
            'price': item.price,
            'category': item.category,
            'item_type': item.itemType,
            if (item.cost != null || clearCost) 'cost': item.cost,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [item.id]);
      await _ensureCategory(txn, item.category);
    });
  }

  /// Sets or clears (null) the owner's manual cost for an item.
  static Future<void> setCost(String id, double? cost) async {
    if (cost != null && (cost < 0 || !cost.isFinite)) {
      throw ArgumentError('Cost cannot be negative');
    }
    await (await _db).update(
        'menu_items',
        {'cost': cost, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id]);
  }

  static Future<void> hide(String id) async {
    await (await _db).update(
        'menu_items',
        {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id]);
  }

  static Future<void> addCategory(String name) async {
    final db = await _db;
    await _ensureCategory(db, name);
  }

  /// Removes a category and hides its items.
  static Future<void> removeCategory(String name) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update(
          'menu_items',
          {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
          where: 'category = ? AND is_active = 1',
          whereArgs: [name]);
      await txn.delete('categories', where: 'name = ?', whereArgs: [name]);
    });
  }

  /// Back to the restaurant starter menu: all current items are hidden, the
  /// starter items are restored (with their original prices), and starter
  /// recipes, deals and ingredients are added back if missing. Order history
  /// and any ingredient stock are kept.
  static Future<void> resetToDefaults() async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.update('menu_items', {'is_active': 0, 'updated_at': now});
      await txn.delete('categories');
      final cats = <String>[];
      var order = 0;
      for (final m in kDefaultMenuItems) {
        final item = MenuItem.fromJson(m);
        await txn.insert(
            'menu_items',
            {
              'id': item.id,
              'name': item.name,
              'price': item.price,
              'cost': null,
              'category': item.category,
              'item_type': kStarterDeals.containsKey(item.id)
                  ? MenuItemType.deal
                  : MenuItemType.dish,
              'is_active': 1,
              'sort_order': order++,
              'created_at': now,
              'updated_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
        if (!cats.contains(item.category)) cats.add(item.category);
      }
      for (var i = 0; i < cats.length; i++) {
        await txn.insert('categories', {'name': cats[i], 'sort_order': i});
      }
      // Restore starter recipes and deal contents exactly.
      for (final id in [...kStarterRecipes.keys, ...kStarterDeals.keys]) {
        await txn.delete('recipe_items', where: 'menu_item_id = ?', whereArgs: [id]);
        await txn.delete('deal_items', where: 'deal_id = ?', whereArgs: [id]);
      }
      // Re-activate starter ingredients if they were removed, under their
      // original name (removing one and adding a namesake renames it to
      // "X (removed ing-…)"). If the owner has since added their own active
      // ingredient with that name, the starter recipes use theirs, converted
      // to its unit. If it is counted in something that can't be converted
      // (pieces instead of kg), the starter comes back as "X (starter)".
      final owners = <String, (String, double)>{};
      final names = <String, String>{};
      for (final s in kStarterIngredients) {
        final clash = await txn.query('ingredients',
            columns: ['id', 'unit'],
            where: 'name = ? COLLATE NOCASE AND is_active = 1 AND id != ?',
            whereArgs: [s.$2, s.$1],
            limit: 1);
        var name = s.$2;
        if (clash.isNotEmpty) {
          final factor = IngredientUnit.factor(
              s.$3, clash.first['unit'] as String);
          if (factor != null) {
            owners[s.$1] = (clash.first['id'] as String, factor);
            continue;
          }
          name = '$name (starter)';
          names[s.$1] = name;
        }
        await KitchenRepository.freeRemovedName(txn, name, forId: s.$1);
        await txn.update('ingredients', {'name': name, 'is_active': 1},
            where: 'id = ?', whereArgs: [s.$1]);
        // The owner may have changed the starter's unit since.
        final own = await txn.query('ingredients',
            columns: ['unit'], where: 'id = ?', whereArgs: [s.$1]);
        if (own.isNotEmpty) {
          final f = IngredientUnit.factor(s.$3, own.first['unit'] as String);
          if (f != null) owners[s.$1] = (s.$1, f);
        }
      }
      await seedStarterKitchen(txn, now, owners: owners, names: names);
    });
  }

  static Future<void> _ensureCategory(DatabaseExecutor ex, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final maxOrder = firstInt(await ex
            .rawQuery('SELECT COALESCE(MAX(sort_order), -1) FROM categories')) ??
        -1;
    await ex.insert('categories', {'name': clean, 'sort_order': maxOrder + 1},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}
