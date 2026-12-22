import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/reports/closing_report.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
    final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
    var n = 0;
    Future<void> order(DateTime at, Map<String, int> lines, String pay, {String type = 'Takeaway'}) async {
      final items = [for (final e in lines.entries) CartItem(menuItem: menu[e.key]!, quantity: e.value)];
      final total = items.fold<double>(0, (s, i) => s + i.lineTotal);
      await OrderService.placeOrder(Receipt(
        id: 'C${n++}', dateTime: at, tableNumber: 'N/A', items: items, subtotal: total,
        taxRate: 0, taxAmount: 0, serviceChargeRate: 0, serviceChargeAmount: 0,
        discountAmount: 0, grandTotal: total, paymentMethod: pay, orderType: type,
        customerName: 'Private Person', customerContact: '03009999999',
      ));
    }

    await order(DateTime(2026, 12, 17, 13), {'5': 2, '8': 2}, 'Cash'); // 1060
    await order(DateTime(2026, 12, 17, 20), {'10': 1, '13': 4}, 'Card', type: 'Dine-in'); // 2800
    await order(DateTime(2026, 12, 10, 20), {'1': 3}, 'Cash'); // 1950 last week
    await KitchenRepository.adjust('ing-bun', 3);
  });

  test('English report: totals, change vs last week, payments, top items, low stock', () async {
    final r = await ClosingReport.build(DateTime(2026, 12, 17));
    final text = r.render(ReportLanguage.english, currency: 'Rs. ', restaurant: 'Karachi Grill');
    expect(text, startsWith('*Karachi Grill - Daily closing*\n17 Dec 2026'));
    expect(text, contains('Sales: *Rs. 3,860*'));
    expect(text, contains('Orders: 2  |  Average bill: Rs. 1,930'));
    expect(text, contains('vs same day last week: +97.9% (Rs. 1,950)'));
    expect(text, contains('- Cash: Rs. 1,060 (1)'));
    expect(text, contains('- Card: Rs. 2,800 (1)'));
    expect(text, contains('1. Naan x4'));
    expect(text, contains('- Burger bun: 3 pcs'));
  });

  test('Roman Urdu and Urdu use their own labels, same numbers', () async {
    final r = await ClosingReport.build(DateTime(2026, 12, 17), today: DateTime(2026, 12, 17));
    final roman = r.render(ReportLanguage.romanUrdu, currency: 'Rs.');
    expect(roman, contains('Aaj ka hisaab'));
    expect(roman, contains('Kul sale: *Rs. 3,860*'));
    final urdu = r.render(ReportLanguage.urdu, currency: 'Rs.');
    expect(urdu, contains('آج کا حساب'));
    expect(urdu, contains('Rs. 3,860'));
    // Lines with no Urdu letters start with a left-to-right mark so they
    // read in order inside the right-to-left report; Urdu lines don't.
    final lines = urdu.split('\n');
    expect(lines[1], startsWith('\u200E'), reason: 'date line');
    expect(lines.first, isNot(startsWith('\u200E')), reason: 'title has Urdu');
    expect(roman, isNot(contains('\u200E')));
  });

  test('never contains customer details', () async {
    final r = await ClosingReport.build(DateTime(2026, 12, 17));
    for (final l in ReportLanguage.values) {
      final t = r.render(l, currency: 'Rs.');
      expect(t, isNot(contains('Private Person')));
      expect(t, isNot(contains('03009999999')));
    }
  });

  test('a day with no orders says so', () async {
    final r = await ClosingReport.build(DateTime(2026, 12, 16));
    expect(r.render(ReportLanguage.english, currency: 'Rs.'), endsWith('No orders on this day.'));
  });

  test('stock is labelled as the current count on an earlier day\'s report', () async {
    final sameDay = await ClosingReport.build(DateTime(2026, 12, 17), today: DateTime(2026, 12, 17, 22));
    expect(sameDay.render(ReportLanguage.english, currency: 'Rs.'), contains('*Running low*'));
    final later = await ClosingReport.build(DateTime(2026, 12, 17), today: DateTime(2026, 12, 19));
    final text = later.render(ReportLanguage.english, currency: 'Rs.');
    expect(text, contains('*Running low now*'));
    expect(sameDay.render(ReportLanguage.romanUrdu, currency: 'Rs.'), startsWith('*Aaj ka hisaab*'));
    expect(later.render(ReportLanguage.romanUrdu, currency: 'Rs.'), startsWith('*Is din ka hisaab*'));
    expect(later.render(ReportLanguage.urdu, currency: 'Rs.'), startsWith('*اس دن کا حساب*'));
    expect(text, contains('- Burger bun: 3 pcs'));
  });
}
