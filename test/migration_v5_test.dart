import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers/test_db.dart';

// DatabaseHelper caches its open database per process, so this file covers
// exactly one upgrade: an existing v5 database opened by the current app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await useFreshTestDatabase();
    SharedPreferences.setMockInitialValues({});

    final path = join(await getDatabasesPath(), 'quickbill.db');
    final db = await databaseFactory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 5,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE orders (id TEXT PRIMARY KEY, dateTime TEXT)
            ''');
            await db.execute('''
              CREATE TABLE inventory (
                id TEXT PRIMARY KEY,
                menuItemId TEXT NOT NULL,
                currentStock INTEGER NOT NULL DEFAULT 0,
                lowStockThreshold INTEGER NOT NULL DEFAULT 5,
                lastRestockedAt TEXT,
                trackStock INTEGER NOT NULL DEFAULT 1
              )
            ''');
            await db.execute('''
              CREATE TABLE stock_transactions (
                id TEXT PRIMARY KEY,
                inventoryId TEXT NOT NULL,
                menuItemId TEXT NOT NULL,
                type TEXT NOT NULL,
                quantity INTEGER NOT NULL,
                previousStock INTEGER NOT NULL,
                newStock INTEGER NOT NULL,
                note TEXT DEFAULT '',
                createdAt TEXT NOT NULL
              )
            ''');
          },
        ));

    Future<void> inv(String menuId, {required int stock, required int track}) =>
        db.insert('inventory', {
          'id': 'inv-$menuId',
          'menuItemId': menuId,
          'currentStock': stock,
          'trackStock': track,
        });

    // Left behind by the v5 seed: untracked, empty, no history.
    await inv('seeded', stock: 0, track: 0);
    // Deliberately untracked by the user while holding stock.
    await inv('untracked-with-stock', stock: 4, track: 0);
    // Untracked after being sold out (has history).
    await inv('untracked-sold-out', stock: 0, track: 0);
    await db.insert('stock_transactions', {
      'id': 'tx-1',
      'inventoryId': 'inv-untracked-sold-out',
      'menuItemId': 'untracked-sold-out',
      'type': 'sale',
      'quantity': -3,
      'previousStock': 3,
      'newStock': 0,
      'createdAt': DateTime(2025).toIso8601String(),
    });
    // Already tracked.
    await inv('tracked', stock: 9, track: 1);
    await db.close();
  });

  Future<int?> trackOf(String menuId) async =>
      (await DatabaseHelper.instance.getInventory(menuId))?['trackStock']
          as int?;

  test('v6 upgrade enables tracking only for rows left by the v5 seed',
      () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);

    expect(await trackOf('seeded'), 1);
    expect(await trackOf('untracked-with-stock'), 0);
    expect(await trackOf('untracked-sold-out'), 0);
    expect(await trackOf('tracked'), 1);
  });
}
