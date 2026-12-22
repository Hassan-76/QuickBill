import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';
import 'package:uuid/uuid.dart';

MenuItem _item(String id, double price) =>
    MenuItem(id: id, name: 'Item $id', price: price, category: 'Test');

Receipt _receipt({
  required DateTime at,
  String? id,
  String customerName = '',
  String customerContact = '',
  String customerAddress = '',
  double grandTotal = 100.0,
}) =>
    Receipt(
      id: id ?? const Uuid().v4(),
      dateTime: at,
      tableNumber: 'T1',
      items: [CartItem(menuItem: _item('r1', grandTotal))],
      subtotal: grandTotal,
      taxRate: 0,
      taxAmount: 0,
      serviceChargeRate: 0,
      serviceChargeAmount: 0,
      discountAmount: 0,
      grandTotal: grandTotal,
      paymentMethod: 'Cash',
      customerName: customerName,
      customerContact: customerContact,
      customerAddress: customerAddress,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('CartProvider totals edge cases', () {
    test('grand total never goes below zero when discount exceeds total', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 100));
      cart.setDiscountAmount(500);
      expect(cart.grandTotal, 0);
    });

    test('negative discount is ignored instead of inflating the bill', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 100));
      cart.setDiscountAmount(-50);
      expect(cart.discountAmount, 0);
      expect(cart.grandTotal, 100);
    });

    test('negative tax and service rates are treated as zero', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 100));
      cart.setTaxRate(-10);
      cart.setServiceChargeRate(-5);
      expect(cart.taxAmount, 0);
      expect(cart.serviceChargeAmount, 0);
      expect(cart.grandTotal, 100);
    });

    test('tax and service charge are computed on subtotal, before discount',
        () {
      final cart = CartProvider();
      cart.addItem(_item('a', 200));
      cart.addItem(_item('a', 200));
      cart.setTaxRate(10);
      cart.setServiceChargeRate(5);
      cart.setDiscountAmount(20);
      expect(cart.subtotal, 400);
      expect(cart.taxAmount, closeTo(40, 1e-9));
      expect(cart.serviceChargeAmount, closeTo(20, 1e-9));
      expect(cart.grandTotal, closeTo(440, 1e-9));
    });

    test('empty cart has zero totals', () {
      final cart = CartProvider();
      expect(cart.subtotal, 0);
      expect(cart.totalItemCount, 0);
      expect(cart.grandTotal, 0);
    });
  });

  group('CartProvider item edge cases', () {
    test('decrementing a quantity-1 item removes it from the cart', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 10));
      cart.decrementItem('a');
      expect(cart.items, isEmpty);
    });

    test('decrement/increment/remove on an unknown id are no-ops', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 10));
      cart.decrementItem('missing');
      cart.removeItem('missing');
      expect(cart.incrementItem('missing'), isFalse);
      expect(cart.items.single.quantity, 1);
    });

    test('repeated adds of the same item increase its quantity', () {
      final cart = CartProvider();
      final m = _item('a', 10);
      cart.addItem(m);
      cart.addItem(m);
      cart.addItem(m);
      expect(cart.items.single.quantity, 3);
    });

    test('only delivery orders carry the address; it survives a switch', () {
      final cart = CartProvider();
      cart.setOrderType('Delivery');
      cart.setCustomerAddress('House 1, Street 2');
      cart.setOrderType('Takeaway');
      expect(cart.generateReceipt().customerAddress, isEmpty);
      cart.setOrderType('Delivery');
      expect(cart.generateReceipt().customerAddress, 'House 1, Street 2');
    });

    test('the discount given never exceeds the bill', () {
      final cart = CartProvider()..addItem(_item('a', 1000));
      cart.setDiscountAmount(5000);
      expect(cart.grandTotal, 0);
      expect(cart.generateReceipt().discountAmount, 1000);
      cart.addItem(_item('b', 9000));
      expect(cart.generateReceipt().discountAmount, 5000, reason: 'as typed');
    });

    test('clearCart resets order data but keeps tax and service rates', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 10));
      cart.setTaxRate(16);
      cart.setServiceChargeRate(5);
      cart.setDiscountAmount(3);
      cart.setPaymentMethod('Card');
      cart.setTableNumber('7');
      cart.clearCart();
      expect(cart.items, isEmpty);
      expect(cart.discountAmount, 0);
      expect(cart.paymentMethod, 'Cash');
      expect(cart.tableNumber, isEmpty);
      expect(cart.taxRate, 16);
      expect(cart.serviceChargeRate, 5);
    });
  });

  group('Receipt generation edge cases', () {
    test('empty table number is recorded as N/A', () {
      final cart = CartProvider();
      cart.addItem(_item('a', 10));
      expect(cart.generateReceipt().tableNumber, 'N/A');
    });

    test('receipt is a snapshot: later cart or menu edits do not change it',
        () {
      final cart = CartProvider();
      final m = _item('a', 10);
      cart.addItem(m);
      final receipt = cart.generateReceipt();

      cart.incrementItem('a');
      m.price = 999; // MenuProvider.updateItem mutates MenuItem in place
      cart.clearCart();

      expect(receipt.items.single.quantity, 1);
      expect(receipt.items.single.menuItem.price, 10);
      expect(receipt.items.single.lineTotal, receipt.subtotal);
    });

    test('toJson/fromJson round-trips every field', () {
      final r = _receipt(
        at: DateTime(2024, 5, 6, 7, 8, 9),
        customerName: 'Ali',
        customerContact: '0300',
        customerAddress: 'Lahore',
      );
      final back = Receipt.fromJson(r.toJson());
      expect(back.id, r.id);
      expect(back.dateTime, r.dateTime);
      expect(back.customerAddress, 'Lahore');
      expect(back.items.single.quantity, 1);
      expect(back.grandTotal, r.grandTotal);
    });

    test('fromJson tolerates legacy rows without customer/order fields', () {
      final json = _receipt(at: DateTime(2024)).toJson()
        ..remove('customerName')
        ..remove('customerContact')
        ..remove('customerAddress')
        ..remove('orderType');
      final back = Receipt.fromJson(json);
      expect(back.customerName, '');
      expect(back.orderType, 'Takeaway');
    });
  });

  group('DatabaseHelper order queries edge cases', () {
    test('an order in the last millisecond of the day belongs to that day',
        () async {
      final day = DateTime(2001, 1, 15);
      final late = _receipt(at: DateTime(2001, 1, 15, 23, 59, 59, 999, 500));
      final early = _receipt(at: DateTime(2001, 1, 15));
      final nextDay = _receipt(at: DateTime(2001, 1, 16));
      for (final r in [late, early, nextDay]) {
        await DatabaseHelper.instance.addReceipt(r);
      }

      final ids = (await DatabaseHelper.instance.getReceiptsForDate(day))
          .map((r) => r.id)
          .toSet();
      expect(ids, containsAll([late.id, early.id]));
      expect(ids, isNot(contains(nextDay.id)));

      final summary = await DatabaseHelper.instance.getDailySummary(day);
      expect(summary['count'], 2);
    });

    test('daily summary for a day with no orders is zero', () async {
      final summary =
          await DatabaseHelper.instance.getDailySummary(DateTime(1999, 1, 1));
      expect(summary['count'], 0);
      expect(summary['revenue'], 0.0);
    });

    test('search treats % and _ literally', () async {
      final tagged = _receipt(
          at: DateTime(2001, 2, 1), customerName: 'Promo 100%_off');
      await DatabaseHelper.instance.addReceipt(tagged);
      await DatabaseHelper.instance
          .addReceipt(_receipt(at: DateTime(2001, 2, 1), customerName: 'Plain'));

      final pct = await DatabaseHelper.instance.searchReceipts('%');
      expect(pct.map((r) => r.id), contains(tagged.id));
      for (final r in pct) {
        expect(
            '${r.id}${r.customerName}${r.customerContact}'.contains('%'),
            isTrue);
      }
      final under = await DatabaseHelper.instance.searchReceipts('_');
      for (final r in under) {
        expect(
            '${r.id}${r.customerName}${r.customerContact}'.contains('_'),
            isTrue);
      }
    });

    test('blank contact never looks up an address', () async {
      expect(await DatabaseHelper.instance.getAddressForContact('   '), isNull);
    });

    test('address lookup returns the most recent non-empty address', () async {
      final contact = 'edge-${const Uuid().v4()}';
      await DatabaseHelper.instance.addReceipt(_receipt(
          at: DateTime(2002, 1, 1),
          customerContact: contact,
          customerAddress: 'Old address'));
      await DatabaseHelper.instance.addReceipt(_receipt(
          at: DateTime(2002, 2, 1),
          customerContact: contact,
          customerAddress: 'New address'));
      await DatabaseHelper.instance.addReceipt(_receipt(
          at: DateTime(2002, 3, 1), customerContact: contact));
      expect(await DatabaseHelper.instance.getAddressForContact(contact),
          'New address');
    });
  });

  group('DatabaseHelper inventory edge cases', () {
    test('initInventoryForItem does not overwrite an existing row', () async {
      final id = 'init-${const Uuid().v4()}';
      await DatabaseHelper.instance.initInventoryForItem(id, initialStock: 4);
      await DatabaseHelper.instance.initInventoryForItem(id, initialStock: 50);
      final inv = await DatabaseHelper.instance.getInventory(id);
      expect(inv!['currentStock'], 4);
    });

    test('calls made at the same time create one row', () async {
      final id = 'par-${const Uuid().v4()}';
      await Future.wait([
        for (var i = 0; i < 5; i++)
          DatabaseHelper.instance.initInventoryForItem(id, initialStock: 3),
      ]);
      final rows = (await DatabaseHelper.instance.getAllInventory())
          .where((r) => r['menuItemId'] == id);
      expect(rows, hasLength(1));
      expect(await DatabaseHelper.instance.getStockTransactions(id), hasLength(1));
    });

    test('zero initial stock logs no restock transaction', () async {
      final id = 'zero-${const Uuid().v4()}';
      await DatabaseHelper.instance.initInventoryForItem(id, initialStock: 0);
      expect(await DatabaseHelper.instance.getStockTransactions(id), isEmpty);
    });
  });
}
