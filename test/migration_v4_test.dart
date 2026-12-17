import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers/test_db.dart';

// DatabaseHelper caches its open database per process, so this file covers
// exactly one upgrade: a pre-inventory v4 database opened by the current app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await useFreshTestDatabase();
    SharedPreferences.setMockInitialValues({
      'custom_menu_items': jsonEncode([
        {'id': 'a', 'name': 'A', 'price': 10.0, 'category': 'X'},
        {'id': 'b', 'name': 'B', 'price': 20.0, 'category': 'X'},
      ]),
    });

    final path = join(await getDatabasesPath(), 'quickbill.db');
    final db = await databaseFactory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE orders (
              id TEXT PRIMARY KEY,
              dateTime TEXT NOT NULL,
              customerAddress TEXT DEFAULT '',
              orderType TEXT DEFAULT 'Dine-in'
            )
          '''),
        ));
    await db.close();
  });

  test('v4 -> v6 upgrade seeds existing menu items as tracked', () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);

    for (final id in ['a', 'b']) {
      final inv = await DatabaseHelper.instance.getInventory(id);
      expect(inv, isNotNull, reason: 'inventory row for $id');
      expect(inv!['trackStock'], 1);
      expect(inv['currentStock'], 0);
    }
  });
}
