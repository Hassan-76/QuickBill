import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show join;
import 'package:provider/provider.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/ai/suggestions.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/kitchen.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/providers/inventory_provider.dart';
import 'package:quickbill/providers/kitchen_provider.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/providers/pairing_provider.dart';
import 'package:quickbill/providers/receipt_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/app_shell.dart';
import 'package:quickbill/screens/bill_screen.dart';
import 'package:quickbill/screens/history_screen.dart';
import 'package:quickbill/screens/kitchen_screen.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:quickbill/utils/number_input.dart';
import 'package:quickbill/widgets/closing_report_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers/test_db.dart';

MenuItem _item(String id, String name, double price) =>
    MenuItem(id: id, name: name, price: price, category: 'Burgers');

Receipt _order(String id, MenuItem item, int qty, {DateTime? at, double? total}) => Receipt(
      id: id, dateTime: at ?? DateTime.now(), tableNumber: 'N/A',
      items: [CartItem(menuItem: item, quantity: qty)],
      subtotal: item.price * qty, taxRate: 0, taxAmount: 0, serviceChargeRate: 0,
      serviceChargeAmount: 0, discountAmount: 0, grandTotal: total ?? item.price * qty,
      paymentMethod: 'Cash',
    );

Future<Ingredient> _ingredient(String id) async =>
    (await KitchenRepository.ingredients()).firstWhere((i) => i.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  Future<void> until(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 150 && !done(); i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(done(), isTrue);
  }

  /// Lets database work started by the widgets finish. A test must not end in
  /// the middle of it, or the next one waits for it forever.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  void bigWindow(WidgetTester t) {
    t.view.physicalSize = const Size(1600, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget app(Widget home, {CartProvider? cart, MenuProvider? menu}) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => cart ?? CartProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => menu ?? MenuProvider()),
          ChangeNotifierProvider(create: (_) => ReceiptProvider()),
          ChangeNotifierProvider(create: (_) => InventoryProvider()),
          ChangeNotifierProvider(create: (_) => KitchenProvider()),
          ChangeNotifierProvider(create: (_) => PairingProvider()),
        ],
        child: MaterialApp(home: home),
      );

  group('numbers', () {
    String type(NumberInputFormatter f, String text, {String before = '5'}) => f
        .formatEditUpdate(TextEditingValue(text: before),
            TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)))
        .text;

    test('percent and money fields hold only usable numbers', () {
      final pct = NumberInputFormatter.percent(), money = NumberInputFormatter.money();
      expect(type(pct, '16,5'), '16.5');
      expect(type(pct, '100'), '100');
      for (final bad in ['1e999', 'NaN', '1600', '-1', '1.2.3']) {
        expect(type(pct, bad), '5', reason: bad);
      }
      expect(type(money, '1,000'), '1000');
      expect(type(money, ''), '');
      expect(type(money, '1e999'), '5');
      final count = NumberInputFormatter.count();
      expect(type(count, '1,000'), '1000');
      expect(type(count, '5000000'), '5000000');
      for (final bad in ['8964000123456', '1.5', '-3']) {
        expect(type(count, bad), '5', reason: bad);
      }
      expect(parseAmount('1e999'), isNull);
      expect(parseAmount('NaN'), isNull);
      expect(parseAmount(' 250.5 '), 250.5);
    });

    test('the cart ignores impossible rates, typed or saved', () async {
      SharedPreferences.setMockInitialValues(
          {'cart_tax_rate': double.infinity, 'cart_service_charge_rate': 5.0});
      final cart = CartProvider()..addItem(_item('1', 'Zinger', 100));
      await pumpEventQueue();
      expect(cart.taxRate, 0);
      expect(cart.serviceChargeRate, 5);
      cart.setTaxRate(16);
      for (final bad in [double.nan, double.infinity, -1.0, 100.5]) {
        cart.setTaxRate(bad);
        expect(cart.taxRate, 16);
      }
      cart.setDiscountAmount(double.nan);
      expect(cart.grandTotal, 121);
    });

    test('an order or menu item with an impossible amount is never saved', () async {
      await expectLater(
          OrderService.placeOrder(_order('BAD', _item('1', 'Z', 100), 1, total: double.infinity)),
          throwsArgumentError);
      await expectLater(
          MenuRepository.insert(_item('x', 'X', double.infinity)), throwsArgumentError);
      expect(await (await DatabaseHelper.instance.database).query('orders'), isEmpty);
    });
  });

  group('checkout', () {
    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<CartProvider> open(WidgetTester t) async {
      bigWindow(t);
      await t.runAsync(() => DatabaseHelper.instance.database);
      final cart = CartProvider();
      await t.pumpWidget(app(
          const Scaffold(body: BillScreen(restaurantName: 'Cafe')),
          cart: cart));
      await settle(t);
      cart.addItem(_item('1', 'Zinger Burger', 650));
      await t.pump();
      return cart;
    }

    testWidgets('fields show what the bill uses', (t) async {
      final cart = await open(t);
      await t.enterText(field('Tax Rate (%)'), '16,5');
      await t.enterText(find.byType(TextField).at(2), '1,00');
      await t.pump();
      expect(cart.taxRate, 16.5);
      expect(cart.discountAmount, 100);
      await t.enterText(field('Tax Rate (%)'), '1600');
      await t.pump();
      expect(find.text('16.5'), findsOneWidget);
      expect(cart.taxRate, 16.5);
    });

    testWidgets('the order cannot change while it is being saved', (t) async {
      final cart = await open(t);
      await t.tap(find.text('Generate & Print Receipt'));
      await t.pump();
      expect(cart.isCheckingOut, isTrue);
      expect(cart.incrementItem('1'), isFalse);
      cart.addItem(_item('2', 'Fries', 200));
      expect(cart.totalItemCount, 1);
      await until(t, () => !cart.isCheckingOut);
      expect(cart.items, isEmpty);
      final rows = await t.runAsync(() async =>
          (await DatabaseHelper.instance.database).query('order_items'));
      expect(rows!.single['quantity'], 1);
      await settle(t);
      expect(t.takeException(), isNull);
      // Unlocked for the next customer.
      cart.addItem(_item('1', 'Zinger Burger', 650));
      expect(cart.totalItemCount, 1);
    });

    test('a bill that is not saved unlocks the same order', () {
      final cart = CartProvider()..addItem(_item('1', 'Z', 100));
      cart.beginCheckout();
      cart.clearCart();
      cart.endCheckout(saved: false);
      expect(cart.totalItemCount, 1);
      expect(cart.incrementItem('1'), isTrue);
    });
  });

  group('kitchen', () {
    test('changing the unit converts stock, recipes and history', () async {
      final before = (await KitchenRepository.effectiveCosts())['10']!;
      await KitchenRepository.updateIngredient(
          id: 'ing-chicken', name: 'Chicken (boneless)', unit: 'g',
          lowStockThreshold: 5000, costPerUnit: 0.9);
      expect((await _ingredient('ing-chicken')).currentStock, 20000);
      expect((await KitchenRepository.effectiveCosts())['10'], closeTo(before, 0.001));
      expect((await KitchenRepository.history('ing-chicken')).single.newStock, 20000);
    });

    test('a unit that cannot be converted is refused once used', () async {
      await expectLater(
          KitchenRepository.updateIngredient(
              id: 'ing-chicken', name: 'Chicken (boneless)', unit: 'pcs', lowStockThreshold: 5),
          throwsArgumentError);
      expect((await _ingredient('ing-chicken')).unit, 'kg');
      final fresh = await KitchenRepository.addIngredient(name: 'Eggs', unit: 'kg');
      await KitchenRepository.updateIngredient(
          id: fresh.id, name: 'Eggs', unit: 'pcs', lowStockThreshold: 0);
      expect((await _ingredient(fresh.id)).unit, 'pcs');
    });

    test('a dish with a removed ingredient has an unknown cost until updated', () async {
      await KitchenRepository.removeIngredient('ing-chicken');
      expect((await KitchenRepository.effectiveCosts())['10'], isNull);
      final db = await DatabaseHelper.instance.database;
      final stock = "SELECT current_stock AS s FROM ingredients WHERE id = 'ing-chicken'";
      await OrderService.placeOrder(_order('A', _item('10', 'Karahi', 2000), 1));
      expect((await db.rawQuery(stock)).single['s'], 20);
      await KitchenRepository.setRecipe('10', {'ing-tomato': 0.5});
      expect((await KitchenRepository.effectiveCosts())['10'], 100);
    });

    test('Reset to Defaults uses the owner\'s own ingredient', () async {
      await KitchenRepository.removeIngredient('ing-chicken');
      final own = await KitchenRepository.addIngredient(
          name: 'Chicken (boneless)', unit: 'g', openingStock: 50000, costPerUnit: 1);
      await MenuRepository.resetToDefaults();
      await OrderService.placeOrder(_order('A', _item('10', 'Karahi', 2000), 10));
      expect((await _ingredient(own.id)).currentStock, closeTo(40000, 0.01));
    });

    test('Reset to Defaults brings the starter back if units do not match', () async {
      await KitchenRepository.removeIngredient('ing-chicken');
      await KitchenRepository.addIngredient(name: 'Chicken (boneless)', unit: 'pcs');
      for (var i = 0; i < 2; i++) {
        await MenuRepository.resetToDefaults();
        expect((await _ingredient('ing-chicken')).name, 'Chicken (boneless) (starter)');
        expect((await KitchenRepository.effectiveCosts())['10'], isNotNull);
      }
    });

    test('Reset to Defaults respects a starter now counted in another unit', () async {
      await KitchenRepository.updateIngredient(
          id: 'ing-chicken', name: 'Chicken (boneless)', unit: 'g',
          lowStockThreshold: 5000, costPerUnit: 0.9);
      final before = (await KitchenRepository.effectiveCosts())['10']!;
      await MenuRepository.resetToDefaults();
      expect((await KitchenRepository.effectiveCosts())['10'], closeTo(before, 0.001));
    });

    test('small prices keep their decimals in edit fields', () {
      expect(fmtExact(0.0044), '0.0044');
      expect(fmtExact(900), '900');
      expect(fmtExact(10.5), '10.5');
      expect(fmtExact(0), '0');
    });

    testWidgets('editing: a unit change converts the fields, other prices stay exact', (t) async {
      bigWindow(t);
      const exact = 110 / 25007;
      late String id;
      await t.runAsync(() async {
        id = (await KitchenRepository.addIngredient(name: 'AA Salt', unit: 'g', costPerUnit: exact)).id;
      });
      await t.pumpWidget(app(const Scaffold(body: IngredientsTab())));
      await until(t, () => find.byKey(Key('ingredient_$id')).evaluate().isNotEmpty);
      await settle(t);
      final kitchen = t.element(find.byType(IngredientsTab)).read<KitchenProvider>();

      Future<void> edit() async {
        await t.tap(find.descendant(
            of: find.byKey(Key('ingredient_$id')), matching: find.byType(PopupMenuButton<String>)));
        await t.pumpAndSettle();
        await t.tap(find.text('Edit details'));
        await t.pumpAndSettle();
      }

      await edit();
      await t.enterText(find.byKey(const Key('ingredientName')), 'AA Salt 2');
      await t.tap(find.text('Save'));
      await until(t, () => kitchen.ingredient(id)?.name == 'AA Salt 2');
      expect(kitchen.ingredient(id)!.costPerUnit, exact);

      await t.pumpAndSettle();
      await edit();
      await t.tap(find.byType(DropdownButtonFormField<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('kg').last);
      await t.pumpAndSettle();
      expect(find.textContaining('will be converted from g to kg'), findsOneWidget);
      await t.tap(find.text('Save'));
      await until(t, () => kitchen.ingredient(id)?.unit == 'kg');
      expect(kitchen.ingredient(id)!.costPerUnit, closeTo(exact * 1000, 0.001));
      await settle(t);
    });

    test('large dish stock is not cut down by a sale', () async {
      await DatabaseHelper.instance.initInventoryForItem('18', initialStock: 5000000);
      await OrderService.placeOrder(_order('A', _item('18', 'Drink', 100), 1));
      final db = await DatabaseHelper.instance.database;
      expect((await db.query('inventory', where: "menuItemId = '18'")).single['currentStock'], 4999999);
    });

    test('every menu item gets one inventory row', () async {
      final inv = InventoryProvider();
      await Future.wait([inv.loadInventory(), inv.loadInventory()]);
      final db = await DatabaseHelper.instance.database;
      final r = (await db.rawQuery(
          'SELECT COUNT(*) AS n, COUNT(DISTINCT menuItemId) AS d FROM inventory')).single;
      expect(r['n'], 26);
      expect(r['d'], 26);
      expect(inv.items.every((i) => !i.trackStock), isTrue);
    });
  });

  group('database', () {
    Future<String> path() async => join(await getDatabasesPath(), 'quickbill.db');

    test('waits up to 5 seconds for a lock', () async {
      final r = await (await DatabaseHelper.instance.database).rawQuery('PRAGMA busy_timeout');
      expect(r.single.values.single, 5000);
    });

    test('data from a newer version is refused and left as it was', () async {
      await DatabaseHelper.instance.database;
      await DatabaseHelper.instance.closeForTesting();
      Future<Database> raw() async => databaseFactory.openDatabase(await path(),
          options: OpenDatabaseOptions(singleInstance: false));
      final db = await raw();
      await db.setVersion(99);
      await db.close();
      await expectLater(DatabaseHelper.instance.database, throwsStateError);
      final again = await raw();
      expect(await again.getVersion(), 99);
      await again.close();
    });

    testWidgets('a file that cannot be read is reported, not shown as an empty menu', (t) async {
      bigWindow(t);
      await t.runAsync(() async => File(await path()).writeAsString('not a database ' * 200));
      final menu = MenuProvider();
      await t.pumpWidget(app(const AppShell(restaurantName: 'Cafe'), menu: menu));
      await until(t, () => menu.loadError != null);
      await settle(t);
      await t.pump();
      expect(find.byKey(const Key('databaseError')), findsOneWidget);
      expect(await t.runAsync(() async => File(await path()).readAsString()), startsWith('not a database'));
      expect(find.text('Try again'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await settle(t);
      // Once the file is readable again, a retry loads the menu.
      await t.runAsync(() async {
        await File(await path()).delete();
        final again = MenuProvider();
        await again.reload();
        expect(again.loadError, isNull);
        expect(again.items, isNotEmpty);
      });
    });

    testWidgets('one unreadable order does not hide the rest of the day', (t) async {
      bigWindow(t);
      await t.runAsync(() async {
        await OrderService.placeOrder(_order('GOOD', _item('1', 'Z', 100), 1));
        await OrderService.placeOrder(_order('BAD', _item('1', 'Z', 100), 1));
        await (await DatabaseHelper.instance.database)
            .update('orders', {'items_json': '{'}, where: "id = 'BAD'");
      });
      await t.pumpWidget(app(const Scaffold(body: HistoryScreen(restaurantName: 'Cafe'))));
      await until(t, () => find.text('Receipt #GOOD').evaluate().isNotEmpty);
      expect(find.byKey(const Key('unreadableOrders')), findsOneWidget);
      await settle(t);
    });

    testWidgets('a closing report that cannot be made says so', (t) async {
      await t.runAsync(() async {
        await OrderService.placeOrder(_order('A', _item('1', 'Z', 100), 1));
        await (await DatabaseHelper.instance.database).update('orders', {'grandTotal': double.infinity});
      });
      await t.pumpWidget(app(Scaffold(
          body: ClosingReportDialog(day: DateTime.now(), restaurantName: 'Cafe'))));
      await until(t, () => find.byKey(const Key('closingReportFailed')).evaluate().isNotEmpty);
      await settle(t);
    });
  });

  group('assistant tools', () {
    final now = DateTime(2026, 12, 17, 21);

    test('a renamed item appears under its current name', () async {
      await OrderService.placeOrder(_order('A', _item('1', 'Zinger Burger', 650), 3, at: now));
      final db = await DatabaseHelper.instance.database;
      await db.update('menu_items', {'name': 'Crispy Chicken Burger'}, where: "id = '1'");
      final tools = RestaurantTools(now: () => now);
      final day = {'start_date': '2026-12-17', 'end_date': '2026-12-17'};
      final top = await tools.run('top_items',
          {...day, 'metric': 'quantity', 'order': 'highest', 'category': null, 'limit': 1});
      expect((top['items'] as List).single['name'], 'Crispy Chicken Burger');
      final cmp = await tools.run('compare_periods', {
        'a_start_date': '2026-12-16', 'a_end_date': '2026-12-16',
        'b_start_date': '2026-12-17', 'b_end_date': '2026-12-17',
      });
      expect(jsonEncode(cmp), contains('Crispy Chicken Burger'));
    });

    test('an item no longer in the database keeps its latest sale name', () async {
      for (final (i, name) in ['Zeta', 'Alpha'].indexed) {
        await OrderService.placeOrder(
            _order('A$i', _item('gone', name, 100), 1, at: now.subtract(Duration(hours: 5 - i))));
      }
      final top = await RestaurantTools(now: () => now).run('top_items', {
        'start_date': '2026-12-17', 'end_date': '2026-12-17',
        'metric': 'quantity', 'order': 'highest', 'category': null, 'limit': 1,
      });
      expect((top['items'] as List).single['name'], 'Alpha');
    });

    test('forecasts are limited to the next 60 days', () async {
      final tools = RestaurantTools(now: () => now);
      await tools.run('prep_forecast', {'date': '2027-02-15'});
      await expectLater(
          tools.run('prep_forecast', {'date': '9999-12-31'}), throwsA(isA<ToolInputError>()));
    });

    test('daily use goes by the order\'s date, and counts use without an order', () async {
      final tools = RestaurantTools(now: () => now);
      Future<Object?> use() async => ((await tools.run('stock_status', {'only_low': false}))['ingredients'] as List)
          .firstWhere((i) => i['ingredient'] == 'Chicken (boneless)')['average_daily_use_last_14_days'];
      final db = await DatabaseHelper.instance.database;
      await OrderService.placeOrder(_order('OLD', _item('10', 'K', 2000), 5, at: DateTime(2026, 10, 1)));
      await OrderService.placeOrder(_order('NEW', _item('10', 'K', 2000), 14, at: now));
      expect(await use(), 1);
      await KitchenRepository.recordSaleUsage(
          db, 'ing-chicken', 14, 0, -14, 'NO-SUCH-ORDER', now.toIso8601String());
      expect(await use(), 2);
    });

    test('stock reports stay quick with thousands of orders', () async {
      final db = await DatabaseHelper.instance.database;
      final at = now.toIso8601String();
      await db.execute('''
        WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 4000)
        INSERT INTO orders SELECT 'S' || i, ?, 'N/A', '[]', 1,0,0,0,0,0, 1, 'Cash', '', '', '', 'Takeaway' FROM n
      ''', [at]);
      await db.execute('''
        INSERT INTO stock_transactions
        SELECT o.id || k.id, k.id, '', 'sale', -0.014, 0, 0, '', ?, 'ingredient', o.id
        FROM orders o JOIN (SELECT id FROM ingredients LIMIT 4) k
      ''', [at]);
      final clock = Stopwatch()..start();
      await RestaurantTools(now: () => now).run('stock_status', {'only_low': false});
      // Tens of milliseconds; several seconds if an index isn't used.
      expect(clock.elapsedMilliseconds, lessThan(1000));
    });

    test('the approval shows the exact price that is applied, once per item', () async {
      final price = (await MenuRepository.activeItems()).firstWhere((m) => m.id == '13').price;
      final shown = double.parse((price * 1.1 + 0.4949).toStringAsFixed(2));
      final (s, _) = await SuggestionRepository.proposePriceChange(
          itemId: '13', newPrice: price * 1.1 + 0.4949, reason: 'r');
      expect(s.title, endsWith(SuggestionRepository.formatAmount(shown)));
      await expectLater(
          SuggestionRepository.proposePriceChange(itemId: '13', newPrice: price * 1.05, reason: 'r'),
          throwsA(isA<SuggestionRejected>()));
      expect((await SuggestionRepository.approve(s.id)).ok, isTrue);
      expect((await MenuRepository.activeItems()).firstWhere((m) => m.id == '13').price, shown);
      expect(SuggestionRepository.formatAmount(12500), '12,500');
    });
  });
}
