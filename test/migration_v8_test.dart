import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers/test_db.dart';

// One upgrade per file (DatabaseHelper caches its database): a v7 database
// with an order in it, opened by the v8 app, which adds the AI tables.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await useFreshTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final helper = DatabaseHelper.instance;
    await helper.resetForTesting();

    // Build a current database with one order, then turn it back into v7:
    // no AI tables, user_version 7.
    final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
    final items = [CartItem(menuItem: menu['5']!, quantity: 2)];
    final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
    await OrderService.placeOrder(Receipt(
      id: 'V7ORDER1',
      dateTime: DateTime(2026, 11, 30, 13),
      tableNumber: 'N/A',
      items: items,
      subtotal: subtotal,
      taxRate: 0,
      taxAmount: 0,
      serviceChargeRate: 0,
      serviceChargeAmount: 0,
      discountAmount: 0,
      grandTotal: subtotal,
      paymentMethod: 'Cash',
      orderType: 'Takeaway',
      customerName: '',
      customerContact: '',
    ));
    await helper.closeForTesting();

    final path = join(await getDatabasesPath(), 'quickbill.db');
    final raw = await databaseFactory.openDatabase(path,
        options: OpenDatabaseOptions(singleInstance: false));
    await raw.execute('DROP TABLE ai_log');
    await raw.execute('DROP TABLE ai_suggestions');
    await raw.setVersion(7);
    await raw.close();
  });

  test('v7 -> v8 adds the AI tables and keeps orders', () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);

    final tables = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
        .map((r) => r['name'])
        .toSet();
    expect(tables, containsAll(['ai_log', 'ai_suggestions', 'orders', 'order_items']));

    final orders = await db.query('orders');
    expect(orders.map((o) => o['id']), ['V7ORDER1']);
    final lines = await db.query('order_items', where: 'order_id = ?', whereArgs: ['V7ORDER1']);
    expect(lines.single['quantity'], 2);

    // The new tables work.
    await db.insert('ai_suggestions', {
      'id': 's1',
      'type': 'deal',
      'title': 't',
      'details_json': '{}',
      'reason': 'r',
      'created_at': DateTime(2026, 12, 1).toIso8601String(),
    });
    expect((await db.query('ai_suggestions')).single['status'], 'pending');
  });
}
