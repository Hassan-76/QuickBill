import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/kitchen.dart';
import '../models/menu_item.dart';
import 'database_helper.dart';

/// Ingredients, recipes, deal contents and cost calculation (ADR-004/005).
///
/// All money here is per unit of the ingredient's own unit (Rs per kg, per
/// L, per piece). Quantities in recipes use the same unit.
class KitchenRepository {
  KitchenRepository._();

  static Future<Database> get _db => DatabaseHelper.instance.database;

  // -------------------------------------------------------------------------
  // Ingredients
  // -------------------------------------------------------------------------

  static Future<List<Ingredient>> ingredients({bool activeOnly = true}) async {
    final rows = await (await _db).query('ingredients',
        where: activeOnly ? 'is_active = 1' : null,
        orderBy: 'name COLLATE NOCASE');
    return rows.map(Ingredient.fromRow).toList();
  }

  /// Adds an ingredient. Throws [ArgumentError] for a blank name, an unknown
  /// unit, negative numbers or a duplicate name.
  static Future<Ingredient> addIngredient({
    required String name,
    required String unit,
    double openingStock = 0,
    double lowStockThreshold = 0,
    double? costPerUnit,
  }) async {
    final clean = name.trim();
    _validateIngredient(clean, unit, openingStock, lowStockThreshold, costPerUnit);
    final db = await _db;
    final dup = await db.query('ingredients',
        where: 'name = ? COLLATE NOCASE AND is_active = 1', whereArgs: [clean]);
    if (dup.isNotEmpty) throw ArgumentError('"$clean" already exists');

    final id = 'ing-${const Uuid().v4().substring(0, 8)}';
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await freeRemovedName(txn, clean, forId: id);
      await txn.insert('ingredients', {
        'id': id,
        'name': clean,
        'unit': unit,
        'current_stock': openingStock,
        'low_stock_threshold': lowStockThreshold,
        'cost_per_unit': costPerUnit,
        'last_restocked_at': openingStock > 0 ? now : null,
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      });
      if (openingStock > 0) {
        await _ledger(txn, id, 'restock', openingStock, 0, openingStock,
            'Opening stock', now);
      }
    });
    return Ingredient(
        id: id,
        name: clean,
        unit: unit,
        currentStock: openingStock,
        lowStockThreshold: lowStockThreshold,
        costPerUnit: costPerUnit);
  }

  /// Names are unique across active and removed ingredients. Renames any
  /// removed one called [name] to "X (removed ing-...)" so that [forId] can
  /// use the name.
  static Future<void> freeRemovedName(DatabaseExecutor ex, String name,
          {required String forId}) =>
      ex.rawUpdate(
          "UPDATE ingredients SET name = name || ' (removed ' || id || ')' "
          'WHERE name = ? COLLATE NOCASE AND is_active = 0 AND id != ?',
          [name, forId]);

  /// Edits name, unit, threshold and cost. Stock changes go through
  /// [restock] / [adjust] so they're recorded in the ledger.
  ///
  /// [lowStockThreshold] and [costPerUnit] are in the new [unit]. Stock,
  /// recipes and history are converted to it. Units that can't be converted
  /// (kg to pcs) are refused once the ingredient has been used.
  static Future<void> updateIngredient({
    required String id,
    required String name,
    required String unit,
    required double lowStockThreshold,
    double? costPerUnit,
  }) async {
    final clean = name.trim();
    _validateIngredient(clean, unit, 0, lowStockThreshold, costPerUnit);
    final db = await _db;
    final dup = await db.query('ingredients',
        where: 'name = ? COLLATE NOCASE AND id != ? AND is_active = 1',
        whereArgs: [clean, id]);
    if (dup.isNotEmpty) throw ArgumentError('"$clean" already exists');
    await db.transaction((txn) async {
      await freeRemovedName(txn, clean, forId: id);
      final ing = await _get(txn, id);
      if (ing.unit != unit) await _convertUnit(txn, ing, unit);
      await txn.update(
          'ingredients',
          {
            'name': clean,
            'unit': unit,
            'low_stock_threshold': lowStockThreshold,
            'cost_per_unit': costPerUnit,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id]);
    });
  }

  static Future<void> _convertUnit(
      DatabaseExecutor txn, Ingredient ing, String unit) async {
    final f = IngredientUnit.factor(ing.unit, unit);
    if (f == null) {
      final used = await txn.rawQuery('''
        SELECT 1 FROM recipe_items WHERE ingredient_id = ?1
        UNION ALL SELECT 1 FROM stock_transactions
          WHERE item_kind = 'ingredient' AND inventoryId = ?1
        LIMIT 1
      ''', [ing.id]);
      if (used.isEmpty && ing.currentStock == 0) return;
      throw ArgumentError('${ing.name} already has stock or recipes in '
          '${ing.unit}, which can\'t be converted to $unit. Add a new '
          'ingredient counted in $unit instead');
    }
    await txn.rawUpdate(
        'UPDATE ingredients SET current_stock = ROUND(current_stock * ?, 6) '
        'WHERE id = ?', [f, ing.id]);
    await txn.rawUpdate(
        'UPDATE recipe_items SET quantity = quantity * ? WHERE ingredient_id = ?',
        [f, ing.id]);
    await txn.rawUpdate('''
      UPDATE stock_transactions SET quantity = quantity * ?1,
        previousStock = previousStock * ?1, newStock = newStock * ?1
      WHERE item_kind = 'ingredient' AND inventoryId = ?2
    ''', [f, ing.id]);
  }

  /// Hides an ingredient. History is kept, and so are the recipe lines that
  /// use it: those dishes have an unknown cost until the owner updates the
  /// recipe, rather than one that is too low. No more stock is deducted.
  static Future<void> removeIngredient(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update('ingredients',
          {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
          where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Adds [quantity] to stock. If [totalPrice] is given, the ingredient's
  /// cost per unit becomes the price paid for this delivery
  /// (totalPrice / quantity): the latest purchase price.
  static Future<void> restock(String id, double quantity,
      {double? totalPrice, String note = ''}) async {
    if (quantity <= 0 || !quantity.isFinite) throw ArgumentError('Quantity must be more than 0');
    if (totalPrice != null && (totalPrice < 0 || !totalPrice.isFinite)) {
      throw ArgumentError('Price cannot be negative');
    }
    final db = await _db;
    await db.transaction((txn) async {
      final ing = await _get(txn, id);
      final now = DateTime.now().toIso8601String();
      final newStock = ing.currentStock + quantity;
      await txn.update(
          'ingredients',
          {
            'current_stock': newStock,
            'last_restocked_at': now,
            'updated_at': now,
            if (totalPrice != null) 'cost_per_unit': totalPrice / quantity,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await _ledger(txn, id, 'restock', quantity, ing.currentStock, newStock,
          note.isNotEmpty
              ? note
              : totalPrice != null
                  ? 'Restocked ${_fmt(quantity)} ${ing.unit} paid ${_fmt(totalPrice)}'
                  : 'Restocked ${_fmt(quantity)} ${ing.unit}',
          now);
    });
  }

  /// Sets stock to an absolute count after a physical check ([type]
  /// 'adjustment') or records spoilage ([type] 'waste').
  static Future<void> adjust(String id, double newStock,
      {String type = 'adjustment', String note = ''}) async {
    if (type != 'adjustment' && type != 'waste') {
      throw ArgumentError('type must be adjustment or waste');
    }
    if (!newStock.isFinite) throw ArgumentError('Enter a number');
    final db = await _db;
    await db.transaction((txn) async {
      final ing = await _get(txn, id);
      final now = DateTime.now().toIso8601String();
      await txn.update('ingredients',
          {'current_stock': newStock, 'updated_at': now},
          where: 'id = ?', whereArgs: [id]);
      await _ledger(txn, id, type, newStock - ing.currentStock,
          ing.currentStock, newStock,
          note.isNotEmpty ? note : 'Stock set to ${_fmt(newStock)} ${ing.unit}',
          now);
    });
  }

  static Future<List<IngredientTransaction>> history(String ingredientId,
      {int limit = 100}) async {
    final rows = await (await _db).query('stock_transactions',
        where: "item_kind = 'ingredient' AND inventoryId = ?",
        whereArgs: [ingredientId],
        orderBy: 'createdAt DESC',
        limit: limit);
    return rows.map(IngredientTransaction.fromRow).toList();
  }

  // -------------------------------------------------------------------------
  // Recipes and deals
  // -------------------------------------------------------------------------

  static Future<List<RecipeLine>> recipe(String menuItemId) async {
    final rows = await (await _db).query('recipe_items',
        where: 'menu_item_id = ?', whereArgs: [menuItemId]);
    return rows.map(RecipeLine.fromRow).toList();
  }

  static Future<Map<String, List<RecipeLine>>> allRecipes(
      [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? await _db).query('recipe_items');
    final out = <String, List<RecipeLine>>{};
    for (final r in rows.map(RecipeLine.fromRow)) {
      out.putIfAbsent(r.menuItemId, () => []).add(r);
    }
    return out;
  }

  /// Replaces a dish's recipe. [lines] maps ingredient id -> quantity per
  /// dish; quantities must be > 0.
  static Future<void> setRecipe(
      String menuItemId, Map<String, double> lines) async {
    for (final q in lines.values) {
      if (q <= 0 || q.isNaN || q.isInfinite) {
        throw ArgumentError('Recipe quantities must be more than 0');
      }
    }
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('recipe_items',
          where: 'menu_item_id = ?', whereArgs: [menuItemId]);
      for (final e in lines.entries) {
        await txn.insert('recipe_items', {
          'menu_item_id': menuItemId,
          'ingredient_id': e.key,
          'quantity': e.value,
        });
      }
    });
  }

  static Future<List<DealComponent>> dealComponents(String dealId) async {
    final rows = await (await _db)
        .query('deal_items', where: 'deal_id = ?', whereArgs: [dealId]);
    return rows.map(DealComponent.fromRow).toList();
  }

  static Future<Map<String, List<DealComponent>>> allDeals(
      [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? await _db).query('deal_items');
    final out = <String, List<DealComponent>>{};
    for (final c in rows.map(DealComponent.fromRow)) {
      out.putIfAbsent(c.dealId, () => []).add(c);
    }
    return out;
  }

  /// Replaces a deal's contents. A deal can't contain itself or another deal.
  static Future<void> setDealComponents(
      String dealId, Map<String, int> parts) async {
    final db = await _db;
    if (parts.containsKey(dealId)) {
      throw ArgumentError('A deal cannot contain itself');
    }
    for (final q in parts.values) {
      if (q <= 0) throw ArgumentError('Quantities must be at least 1');
    }
    if (parts.isNotEmpty) {
      final placeholders = List.filled(parts.length, '?').join(',');
      final nested = await db.query('menu_items',
          where: "id IN ($placeholders) AND item_type = 'deal'",
          whereArgs: parts.keys.toList());
      if (nested.isNotEmpty) {
        throw ArgumentError('A deal cannot contain another deal');
      }
    }
    await db.transaction((txn) async {
      await txn.delete('deal_items', where: 'deal_id = ?', whereArgs: [dealId]);
      for (final e in parts.entries) {
        await txn.insert('deal_items',
            {'deal_id': dealId, 'menu_item_id': e.key, 'quantity': e.value});
      }
    });
  }

  /// Turns a dish into a deal with no contents yet. Its recipe is removed,
  /// since a deal uses the recipes of what it contains. Throws
  /// [ArgumentError] if the dish is inside another deal.
  static Future<void> convertToDeal(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final inside = await txn.rawQuery('''
        SELECT d.name FROM deal_items di JOIN menu_items d ON d.id = di.deal_id
        WHERE di.menu_item_id = ? AND d.is_active = 1 LIMIT 1
      ''', [id]);
      if (inside.isNotEmpty) {
        throw ArgumentError('This is part of "${inside.first['name']}". '
            'Take it out of that deal first');
      }
      await txn.delete('recipe_items', where: 'menu_item_id = ?', whereArgs: [id]);
      await _setType(txn, id, MenuItemType.deal);
    });
  }

  /// Turns a deal back into a dish. Its contents are removed; the owner adds
  /// a recipe again if it needs one.
  static Future<void> convertToDish(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('deal_items', where: 'deal_id = ?', whereArgs: [id]);
      await _setType(txn, id, MenuItemType.dish);
    });
  }

  static Future<void> _setType(DatabaseExecutor ex, String id, String type) =>
      ex.update('menu_items',
          {'item_type': type, 'updated_at': DateTime.now().toIso8601String()},
          where: 'id = ?', whereArgs: [id]);

  // -------------------------------------------------------------------------
  // Cost
  // -------------------------------------------------------------------------

  /// Cost of one of each menu item, by id. Null = unknown.
  ///
  /// - Dish: the owner's manual `cost` if set, otherwise its recipe cost
  ///   (sum of quantity x cost per unit). Unknown if it has no recipe or any
  ///   recipe ingredient has no cost or was removed.
  /// - Deal: the sum of its components' costs. Unknown if any is unknown.
  static Future<Map<String, double?>> effectiveCosts(
      [DatabaseExecutor? ex]) async {
    final db = ex ?? await _db;
    final items = (await db.query('menu_items')).map(MenuItem.fromRow);
    final ingCost = {
      for (final r in await db.query('ingredients', where: 'is_active = 1'))
        r['id'] as String: (r['cost_per_unit'] as num?)?.toDouble(),
    };
    final recipes = await allRecipes(db);
    final deals = await allDeals(db);

    final dishCost = <String, double?>{};
    for (final m in items.where((m) => !m.isDeal)) {
      dishCost[m.id] = m.cost ?? recipeCost(recipes[m.id], ingCost);
    }
    final out = <String, double?>{...dishCost};
    for (final m in items.where((m) => m.isDeal)) {
      if (m.cost != null) {
        out[m.id] = m.cost;
        continue;
      }
      final parts = deals[m.id];
      if (parts == null || parts.isEmpty) {
        out[m.id] = null;
        continue;
      }
      double? total = 0;
      for (final p in parts) {
        final c = dishCost[p.menuItemId];
        if (c == null) {
          total = null;
          break;
        }
        total = total! + c * p.quantity;
      }
      out[m.id] = total;
    }
    return out;
  }

  /// Recipe cost, or null if there is no recipe or any line has no cost.
  static double? recipeCost(
      List<RecipeLine>? lines, Map<String, double?> costPerUnit) {
    if (lines == null || lines.isEmpty) return null;
    var total = 0.0;
    for (final l in lines) {
      final c = costPerUnit[l.ingredientId];
      if (c == null) return null;
      total += c * l.quantity;
    }
    return total;
  }

  // -------------------------------------------------------------------------

  /// Records [amount] thrown away. Subtracts from the stock as it is in the
  /// database right now, so a sale saved meanwhile isn't overwritten.
  static Future<void> recordWaste(String id, double amount,
      {String note = ''}) async {
    if (amount <= 0 || !amount.isFinite) throw ArgumentError('Amount must be more than 0');
    final db = await _db;
    await db.transaction((txn) async {
      final ing = await _get(txn, id);
      final now = DateTime.now().toIso8601String();
      final newStock = ing.currentStock - amount;
      await txn.update('ingredients',
          {'current_stock': newStock, 'updated_at': now},
          where: 'id = ?', whereArgs: [id]);
      await _ledger(txn, id, 'waste', -amount, ing.currentStock, newStock,
          note.isNotEmpty ? note : 'Wasted ${_fmt(amount)} ${ing.unit}', now);
    });
  }

  static Future<Ingredient> _get(DatabaseExecutor ex, String id) async {
    final rows = await ex.query('ingredients', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw ArgumentError('Unknown ingredient $id');
    return Ingredient.fromRow(rows.first);
  }

  static Future<void> _ledger(DatabaseExecutor ex, String ingredientId,
      String type, double qty, double prev, double next, String note,
      String now, {String? orderId}) {
    return ex.insert('stock_transactions', {
      'id': const Uuid().v4(),
      'inventoryId': ingredientId,
      'menuItemId': '',
      'type': type,
      'quantity': qty,
      'previousStock': prev,
      'newStock': next,
      'note': note,
      'createdAt': now,
      'item_kind': 'ingredient',
      'order_id': orderId,
    });
  }

  /// Ledger entry for an ingredient used by an order (used by OrderService).
  static Future<void> recordSaleUsage(DatabaseExecutor ex, String ingredientId,
          double used, double prev, double next, String orderId, String now) =>
      _ledger(ex, ingredientId, 'sale', -used, prev, next,
          'Used by order $orderId', now, orderId: orderId);

  static void _validateIngredient(String name, String unit, double stock,
      double low, double? cost) {
    if (name.isEmpty) throw ArgumentError('Name is required');
    if (!IngredientUnit.all.contains(unit)) {
      throw ArgumentError('Unknown unit "$unit"');
    }
    if (![stock, low, cost ?? 0].every((v) => v.isFinite && v >= 0)) {
      throw ArgumentError('Numbers must be 0 or more');
    }
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}
