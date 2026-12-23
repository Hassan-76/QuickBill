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

// One upgrade per file (DatabaseHelper caches its database): a v8 database
// with an order in it, opened by the v9 app, which adds the ledger indexes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await useFreshTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final helper = DatabaseHelper.instance;
    await helper.resetForTesting();

    // Build a current database with one order, then turn it back into v8:
    // no ledger indexes, user_version 8.
    final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
    final items = [CartItem(menuItem: menu['5']!, quantity: 2)];
    final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
    await OrderService.placeOrder(Receipt(
      id: 'V8ORDER1',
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
    await raw.execute('DROP INDEX idx_stock_tx_order');
    await raw.execute('DROP INDEX idx_stock_tx_kind_type_date');
    await raw.setVersion(8);
    await raw.close();
  });

  test('v8 -> v9 adds the ledger indexes and keeps the data', () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);
    final indexes = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'"))
        .map((r) => r['name'])
        .toSet();
    expect(indexes, containsAll(['idx_stock_tx_order', 'idx_stock_tx_kind_type_date']));
    expect((await db.query('orders')).single['id'], 'V8ORDER1');
    expect(await db.query('stock_transactions', where: "order_id = 'V8ORDER1'"), isNotEmpty);
  });
}
