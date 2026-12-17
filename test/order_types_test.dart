import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/order_options.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/widgets/order_type_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

MenuItem _item(String id) =>
    MenuItem(id: id, name: 'Item $id', price: 100, category: 'Test');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('CartProvider order types', () {
    test('new cart is a cash takeaway order', () {
      final cart = CartProvider();
      expect(cart.orderType, OrderType.takeaway);
      expect(cart.paymentMethod, PaymentMethod.cash);
      expect(cart.needsTable, isFalse);
    });

    test('dine-in needs a table until one is picked', () {
      final cart = CartProvider()..setOrderType(OrderType.dineIn);
      expect(cart.needsTable, isTrue);
      cart.setTableNumber('4');
      expect(cart.needsTable, isFalse);
    });

    test('dine-in receipt records the table', () {
      final cart = CartProvider()
        ..addItem(_item('a'))
        ..setOrderType(OrderType.dineIn)
        ..setTableNumber('4');
      final r = cart.generateReceipt();
      expect(r.orderType, OrderType.dineIn);
      expect(r.tableNumber, '4');
      expect(tableLabel(r.orderType, r.tableNumber), 'Table 4');
    });

    test('leaving dine-in clears the table, and takeaway never stores one',
        () {
      final cart = CartProvider()
        ..addItem(_item('a'))
        ..setOrderType(OrderType.dineIn)
        ..setTableNumber('4')
        ..setOrderType(OrderType.takeaway);
      expect(cart.tableNumber, isEmpty);
      final r = cart.generateReceipt();
      expect(r.tableNumber, kNoTable);
      expect(tableLabel(r.orderType, r.tableNumber), isNull);
    });

    test('online transfer is a payment method', () {
      final cart = CartProvider()..setPaymentMethod(PaymentMethod.online);
      expect(cart.paymentMethod, 'Online transfer');
    });
  });

  group('SettingsProvider table count', () {
    test('defaults to 12 and is clamped to 1..kMaxTables', () async {
      final s = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));
      expect(s.tableCount, 12);
      await s.setTableCount(0);
      expect(s.tableCount, 1);
      await s.setTableCount(999);
      expect(s.tableCount, SettingsProvider.kMaxTables);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('table_count'), SettingsProvider.kMaxTables);
    });
  });

  testWidgets('OrderTypeSelector: dine-in shows tables and picks one',
      (tester) async {
    final cart = CartProvider();
    final settings = SettingsProvider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: cart),
        ChangeNotifierProvider.value(value: settings),
      ],
      child: const MaterialApp(home: Scaffold(body: OrderTypeSelector())),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('table_1')), findsNothing);
    await tester.tap(find.text(OrderType.dineIn));
    await tester.pumpAndSettle();
    expect(cart.orderType, OrderType.dineIn);
    expect(find.text('Pick a table'), findsOneWidget);
    expect(find.byKey(const Key('table_12')), findsOneWidget);

    await tester.tap(find.byKey(const Key('table_3')));
    await tester.pumpAndSettle();
    expect(cart.tableNumber, '3');
    expect(find.text('Table 3'), findsOneWidget);
  });
}
