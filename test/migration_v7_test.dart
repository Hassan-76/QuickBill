import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers/test_db.dart';

// One upgrade per file (DatabaseHelper caches its database): a v6 database
// from the Phase 1 restaurant build, with its menu in SharedPreferences and
// two existing orders, opened by the v7 app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await useFreshTestDatabase();
    SharedPreferences.setMockInitialValues({
      'catalog_version': 3,
      'custom_menu_items': jsonEncode([
        {'id': '5', 'name': 'Chicken Biryani (Single)', 'price': 449.0, 'category': 'Biryani & Rice'},
        {'id': '777', 'name': 'Gulab Jamun', 'price': 150.0, 'category': 'Desserts'},
        // Unreadable: left out, and the rest is still imported.
        {'id': '778', 'name': 'Kheer', 'price': null, 'category': 'Desserts'},
      ]),
      'custom_categories': ['Biryani & Rice', 'Desserts', 'Soups'],
    });

    final path = join(await getDatabasesPath(), 'quickbill.db');
    final db = await databaseFactory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 6,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE orders (
                id TEXT PRIMARY KEY, dateTime TEXT NOT NULL,
                tableNumber TEXT NOT NULL, items_json TEXT NOT NULL,
                subtotal REAL NOT NULL, taxRate REAL NOT NULL,
                taxAmount REAL NOT NULL, serviceChargeRate REAL NOT NULL,
                serviceChargeAmount REAL NOT NULL, discountAmount REAL NOT NULL,
                grandTotal REAL NOT NULL, paymentMethod TEXT NOT NULL,
                customerName TEXT NOT NULL, customerContact TEXT NOT NULL,
                customerAddress TEXT NOT NULL, orderType TEXT NOT NULL)
            ''');
            await db.execute('''
              CREATE TABLE inventory (
                id TEXT PRIMARY KEY, menuItemId TEXT NOT NULL,
                currentStock INTEGER NOT NULL DEFAULT 0,
                lowStockThreshold INTEGER NOT NULL DEFAULT 5,
                lastRestockedAt TEXT, trackStock INTEGER NOT NULL DEFAULT 1)
            ''');
            await db.execute('''
              CREATE TABLE stock_transactions (
                id TEXT PRIMARY KEY, inventoryId TEXT NOT NULL,
                menuItemId TEXT NOT NULL, type TEXT NOT NULL,
                quantity INTEGER NOT NULL, previousStock INTEGER NOT NULL,
                newStock INTEGER NOT NULL, note TEXT DEFAULT '',
                createdAt TEXT NOT NULL)
            ''');
            Future<void> order(String id, List<Map<String, Object>> items, double total) =>
                db.insert('orders', {
                  'id': id, 'dateTime': '2026-11-01T13:00:00.000',
                  'tableNumber': 'N/A', 'items_json': jsonEncode(items),
                  'subtotal': total, 'taxRate': 0, 'taxAmount': 0,
                  'serviceChargeRate': 0, 'serviceChargeAmount': 0,
                  'discountAmount': 0, 'grandTotal': total,
                  'paymentMethod': 'Cash', 'customerName': '',
                  'customerContact': '', 'customerAddress': '',
                  'orderType': 'Takeaway',
                });
            await order('OLD00001', [
              {'id': '5', 'name': 'Chicken Biryani (Single)', 'price': 449.0, 'category': 'Biryani & Rice', 'quantity': 2},
              {'id': '777', 'name': 'Gulab Jamun', 'price': 150.0, 'category': 'Desserts', 'quantity': 1},
            ], 1048);
            await order('OLD00002', [
              {'id': '777', 'name': 'Gulab Jamun', 'price': 150.0, 'category': 'Desserts', 'quantity': 3},
            ], 450);
            await db.insert('inventory', {'id': 'inv-5', 'menuItemId': '5', 'currentStock': 12});
            await db.insert('stock_transactions', {
              'id': 'tx-1', 'inventoryId': 'inv-5', 'menuItemId': '5',
              'type': 'restock', 'quantity': 12, 'previousStock': 0,
              'newStock': 12, 'createdAt': '2026-10-01T09:00:00.000',
            });
          },
        ));
    await db.close();
  });

  test('v6 -> v7 imports the saved menu and backfills order lines', () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);

    // Menu imported exactly (no starter items, no starter kitchen)
    final items = await MenuRepository.activeItems();
    expect(items.map((i) => i.name), ['Chicken Biryani (Single)', 'Gulab Jamun']);
    expect(await MenuRepository.categories(),
        ['Biryani & Rice', 'Desserts', 'Soups']);
    expect(await KitchenRepository.ingredients(), isEmpty);

    // order_items backfilled from items_json, cost unknown for old orders
    final lines = await db.query('order_items', orderBy: 'order_id, menu_item_id');
    expect(lines, hasLength(3));
    expect(lines.first['order_id'], 'OLD00001');
    expect(lines.first['quantity'], 2);
    expect(lines.first['line_total'], 898);
    expect(lines.first['unit_cost'], isNull);

    // Existing ledger rows kept, tagged as dish-level movements
    final tx = await db.query('stock_transactions');
    expect(tx.single['item_kind'], 'menu_item');
    expect(tx.single['order_id'], isNull);

    // Dish stock untouched
    final inv = await DatabaseHelper.instance.getInventory('5');
    expect(inv!['currentStock'], 12);

    // The same upgrade continues to v8 and adds the AI tables, empty.
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);
    expect(await db.query('ai_log'), isEmpty);
    expect(await db.query('ai_suggestions'), isEmpty);
  });
}
