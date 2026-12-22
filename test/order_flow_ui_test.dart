import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/order_options.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/providers/kitchen_provider.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/providers/receipt_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/bill_screen.dart';
import 'package:quickbill/screens/history_screen.dart';
import 'package:quickbill/screens/kitchen_screen.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

Receipt _order(String id, DateTime at, {String contact = '', String address = ''}) => Receipt(
      id: id, dateTime: at, tableNumber: 'N/A',
      items: [CartItem(menuItem: MenuItem(id: '1', name: 'Zinger', price: 100, category: 'B'))],
      subtotal: 100, taxRate: 0, taxAmount: 0, serviceChargeRate: 0, serviceChargeAmount: 0,
      discountAmount: 0, grandTotal: 100, paymentMethod: 'Cash', customerName: '',
      customerContact: contact, customerAddress: address, orderType: OrderType.delivery,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  void bigWindow(WidgetTester tester) {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Pumps while real database work finishes, until [done].
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done(), isTrue);
  }

  group('bill screen', () {
    Future<CartProvider> open(WidgetTester tester) async {
      bigWindow(tester);
      final cart = CartProvider()
        ..addItem(MenuItem(id: '1', name: 'Zinger', price: 100, category: 'B'))
        ..setOrderType(OrderType.delivery);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: cart),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: const MaterialApp(home: Scaffold(body: BillScreen(restaurantName: 'Cafe'))),
      ));
      await tester.pump();
      return cart;
    }

    Finder field(String label) => find.widgetWithText(TextField, label);
    String shown(WidgetTester t, String label) => t.widget<TextField>(field(label)).controller!.text;

    testWidgets('the address on screen is the address on the order', (tester) async {
      final cart = await open(tester);
      await tester.enterText(field('Delivery Address'), 'House 12 DHA');
      await tester.tap(find.text(OrderType.takeaway));
      await tester.pump();
      expect(cart.generateReceipt().customerAddress, isEmpty);
      await tester.tap(find.text(OrderType.delivery));
      await tester.pump();
      expect(shown(tester, 'Delivery Address'), 'House 12 DHA');
      expect(cart.generateReceipt().customerAddress, 'House 12 DHA');
    });

    testWidgets('clearing the cart empties the fields too', (tester) async {
      final cart = await open(tester);
      await tester.enterText(field('Customer Name'), 'Ali');
      await tester.enterText(field('Delivery Address'), 'House 12');
      await tester.enterText(find.byType(TextField).at(2), '50');
      expect(cart.enteredDiscount, 50);
      cart.clearCart();
      cart.setOrderType(OrderType.delivery);
      await tester.pump();
      expect(shown(tester, 'Customer Name'), isEmpty);
      expect(shown(tester, 'Delivery Address'), isEmpty);
      expect(tester.widget<TextField>(find.byType(TextField).at(2)).controller!.text, isEmpty);
    });

    testWidgets('autofill follows the phone number but keeps a typed address', (tester) async {
      await tester.runAsync(() async {
        await DatabaseHelper.instance.addReceipt(
            _order('A1', DateTime(2026, 12, 1), contact: '0300', address: 'Old House'));
      });
      final cart = await open(tester);
      final contact = field('Contact (Phone / Email)');
      await tester.enterText(contact, '0300');
      await until(tester, () => cart.customerAddress == 'Old House');
      expect(shown(tester, 'Delivery Address'), 'Old House');
      // Another number: the first customer's address must not stay.
      await tester.enterText(contact, '0301');
      await until(tester, () => cart.customerAddress.isEmpty);

      await tester.enterText(field('Delivery Address'), 'New House');
      await tester.enterText(contact, '0300');
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(cart.customerAddress, 'New House');
    });
  });

  group('History', () {
    test('"today" moves on after midnight, a chosen day does not', () async {
      var now = DateTime(2026, 12, 17, 23);
      final p = ReceiptProvider(now: () => now);
      await p.openHistory();
      now = DateTime(2026, 12, 18, 1);
      await p.openHistory();
      expect(p.viewingDate.day, 18);
      await p.viewDate(DateTime(2026, 12, 10));
      now = DateTime(2026, 12, 19, 1);
      await p.openHistory();
      expect(p.viewingDate.day, 10);
    });

    testWidgets('reopening the tab or changing the day ends the search', (tester) async {
      bigWindow(tester);
      late ReceiptProvider p;
      await tester.runAsync(() async {
        await DatabaseHelper.instance.addReceipt(_order('FIND1', DateTime(2026, 12, 1)));
        p = ReceiptProvider(now: () => DateTime(2026, 12, 17));
        await p.search('FIND1');
      });
      expect(p.isSearching, isTrue);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: p),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: const MaterialApp(home: Scaffold(body: HistoryScreen())),
      ));
      await until(tester, () => !p.isSearching);

      await tester.enterText(find.byType(TextField), 'FIND1');
      await until(tester, () => p.isSearching);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await until(tester, () => !p.isSearching && p.viewingDate.day == 16);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });
  });

  group('kitchen', () {
    test('a removed ingredient frees its name for a rename', () async {
      final beef = (await KitchenRepository.ingredients()).firstWhere((i) => i.name == 'Beef mince');
      await KitchenRepository.removeIngredient(beef.id);
      final own = await KitchenRepository.addIngredient(name: 'Mince', unit: 'kg');
      await KitchenRepository.updateIngredient(
          id: own.id, name: 'beef mince', unit: 'kg', lowStockThreshold: 0);
      final names = (await KitchenRepository.ingredients()).map((i) => i.name);
      expect(names, contains('beef mince'));
    });

    test('Reset to Defaults works after a starter name was reused and removed', () async {
      final starter = (await KitchenRepository.ingredients()).firstWhere((i) => i.name == 'Chicken (boneless)');
      await KitchenRepository.removeIngredient(starter.id);
      final own = await KitchenRepository.addIngredient(name: 'Chicken (boneless)', unit: 'kg');
      await KitchenRepository.removeIngredient(own.id);
      await MenuRepository.resetToDefaults();
      final back = (await KitchenRepository.ingredients()).where((i) => i.name == 'Chicken (boneless)');
      expect(back.single.id, starter.id);
    });

    test('a dish becomes a deal and back; one inside a deal is refused', () async {
      final deals = await KitchenRepository.allDeals();
      final inside = deals.values.first.first.menuItemId;
      final free = (await KitchenRepository.allRecipes())
          .keys
          .firstWhere((id) => !deals.values.expand((d) => d).any((c) => c.menuItemId == id));
      final before = await KitchenRepository.recipe(inside);
      await expectLater(KitchenRepository.convertToDeal(inside), throwsArgumentError);
      expect(await KitchenRepository.recipe(inside), hasLength(before.length));

      Future<MenuItem> item() async => (await MenuRepository.activeItems()).firstWhere((m) => m.id == free);
      await KitchenRepository.convertToDeal(free);
      expect((await item()).isDeal, isTrue);
      expect(await KitchenRepository.recipe(free), isEmpty);
      await KitchenRepository.convertToDish(free);
      expect((await item()).isDeal, isFalse);
    });

    testWidgets('"Make this a deal" asks first', (tester) async {
      bigWindow(tester);
      late MenuProvider menu;
      late KitchenProvider kitchen;
      await tester.runAsync(() async {
        menu = MenuProvider();
        kitchen = KitchenProvider();
        await menu.ready;
        await kitchen.ready;
      });
      final dish = menu.items.firstWhere((m) => kitchen.recipeFor(m.id).isNotEmpty);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: menu),
          ChangeNotifierProvider.value(value: kitchen),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: MaterialApp(home: Scaffold(body: RecipeEditorDialog(item: dish))),
      ));
      await tester.tap(find.text('Make this a deal'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirmConvert')), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(kitchen.recipeFor(dish.id), isNotEmpty);
      expect(menu.byId(dish.id)!.isDeal, isFalse);
    });
  });
}
