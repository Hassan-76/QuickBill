import 'dart:convert';
import 'dart:math' as math;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/menu_item.dart';
import '../models/receipt.dart';
import 'database_helper.dart';
import 'kitchen_repository.dart';

/// Saves a finished order (ADR-006).
///
/// Everything happens in **one database transaction**: the order row, one
/// `order_items` row per line (with price and cost at the time of sale), the
/// dish-level stock deduction and the ingredient deduction from recipes. If
/// anything fails, nothing is saved, so stock and sales never disagree.
class OrderService {
  OrderService._();

  /// A new receipt ID: 10 hex characters (40 bits). Collisions are rare, and
  /// [placeOrder] retries with a fresh ID if one ever happens, so an existing
  /// order is never overwritten.
  static String newReceiptId() =>
      const Uuid().v4().replaceAll('-', '').substring(0, 10).toUpperCase();

  /// Saves [receipt] and returns it, possibly with a new ID if its ID was
  /// already taken.
  static Future<Receipt> placeOrder(Receipt receipt, {int maxAttempts = 5}) async {
    final db = await DatabaseHelper.instance.database;
    var r = receipt;
    for (var attempt = 1;; attempt++) {
      try {
        await db.transaction((txn) async {
          final now = DateTime.now().toIso8601String();
          await insertOrderRows(txn, r);
          await deductStock(txn, r, now);
        });
        return r;
      } on DatabaseException catch (e) {
        if (!e.isUniqueConstraintError() || attempt >= maxAttempts) rethrow;
        r = r.withId(newReceiptId());
      }
    }
  }

  /// Inserts the `orders` row and its `order_items`. Fails (instead of
  /// replacing) if the order ID already exists.
  static Future<void> insertOrderRows(DatabaseExecutor txn, Receipt r) async {
    // Every report adds these up, so each must be a real number.
    if (![
      r.subtotal, r.taxRate, r.taxAmount, r.serviceChargeRate,
      r.serviceChargeAmount, r.discountAmount, r.grandTotal,
      for (final i in r.items) i.lineTotal,
    ].every((v) => v.isFinite)) {
      throw ArgumentError('The bill has an amount that is not a number');
    }
    final costs = await KitchenRepository.effectiveCosts(txn);
    final map = r.toJson();
    map['items_json'] = jsonEncode(map.remove('items'));
    await txn.insert('orders', map, conflictAlgorithm: ConflictAlgorithm.abort);

    for (final line in r.items) {
      final m = line.menuItem;
      await txn.insert('order_items', {
        'order_id': r.id,
        'menu_item_id': m.id,
        'name': m.name,
        'category': m.category,
        'item_type': m.itemType,
        'quantity': line.quantity,
        'unit_price': m.price,
        'unit_cost': costs[m.id],
        'line_total': line.lineTotal,
      });
    }
  }

  /// What the kitchen actually made for [r]: deals are expanded into their
  /// components. Returns menu item id -> quantity.
  static Future<Map<String, int>> madeItems(
      DatabaseExecutor txn, Receipt r) async {
    final deals = await KitchenRepository.allDeals(txn);
    final types = {
      for (final row in await txn.query('menu_items', columns: ['id', 'item_type']))
        row['id'] as String: row['item_type'] as String,
    };
    final made = <String, int>{};
    for (final line in r.items) {
      final id = line.menuItem.id;
      final isDeal = (types[id] ?? line.menuItem.itemType) == MenuItemType.deal;
      final parts = deals[id];
      if (isDeal && parts != null && parts.isNotEmpty) {
        for (final p in parts) {
          made[p.menuItemId] = (made[p.menuItemId] ?? 0) + p.quantity * line.quantity;
        }
      } else {
        made[id] = (made[id] ?? 0) + line.quantity;
      }
    }
    return made;
  }

  /// Deducts dish-level stock (tracked items only, never below 0) and
  /// ingredient stock from recipes (may go below 0: a sale is never blocked,
  /// ADR-002, and a negative count shows a gap to fix).
  static Future<void> deductStock(
      DatabaseExecutor txn, Receipt r, String now) async {
    final made = await madeItems(txn, r);

    // Dish-level stock (e.g. items the owner counts as units)
    for (final e in made.entries) {
      final rows = await txn.query('inventory',
          where: 'menuItemId = ?', whereArgs: [e.key], limit: 1);
      if (rows.isEmpty || rows.first['trackStock'] != 1) continue;
      final inv = rows.first;
      final current = (inv['currentStock'] as num).toInt();
      final next = math.max(0, current - e.value);
      await txn.update('inventory', {'currentStock': next},
          where: 'id = ?', whereArgs: [inv['id']]);
      await txn.insert('stock_transactions', {
        'id': const Uuid().v4(),
        'inventoryId': inv['id'],
        'menuItemId': e.key,
        'type': 'sale',
        'quantity': -(current - next),
        'previousStock': current,
        'newStock': next,
        'note': 'Order ${r.id} (${e.value} qty)',
        'createdAt': now,
        'item_kind': 'menu_item',
        'order_id': r.id,
      });
    }

    // Ingredients from recipes
    final recipes = await KitchenRepository.allRecipes(txn);
    final used = <String, double>{};
    for (final e in made.entries) {
      for (final line in recipes[e.key] ?? const []) {
        used[line.ingredientId] =
            (used[line.ingredientId] ?? 0) + line.quantity * e.value;
      }
    }
    for (final e in used.entries) {
      final rows = await txn.query('ingredients',
          columns: ['current_stock'], where: 'id = ? AND is_active = 1', whereArgs: [e.key]);
      if (rows.isEmpty) continue;
      final prev = (rows.first['current_stock'] as num).toDouble();
      final next = prev - e.value;
      await txn.update('ingredients', {'current_stock': next, 'updated_at': now},
          where: 'id = ?', whereArgs: [e.key]);
      await KitchenRepository.recordSaleUsage(txn, e.key, e.value, prev, next, r.id, now);
    }
  }
}
