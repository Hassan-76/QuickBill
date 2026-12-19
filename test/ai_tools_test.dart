import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

/// Places an order at [at] using real menu prices from the starter menu.
Future<void> _order(String id, DateTime at, List<(String, int)> lines,
    {String type = 'Takeaway', String pay = 'Cash', double discount = 0}) async {
  final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
  final items = [for (final (mid, q) in lines) CartItem(menuItem: menu[mid]!, quantity: q)];
  final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
  await OrderService.placeOrder(Receipt(
    id: id,
    dateTime: at,
    tableNumber: 'N/A',
    items: items,
    subtotal: subtotal,
    taxRate: 0,
    taxAmount: 0,
    serviceChargeRate: 0,
    serviceChargeAmount: 0,
    discountAmount: discount,
    grandTotal: subtotal - discount,
    paymentMethod: pay,
    orderType: type,
    customerName: 'Secret Customer',
    customerContact: '03001234567',
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  final tools = RestaurantTools(now: () => DateTime(2026, 12, 10, 22));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
    // Week A: Mon 30 Nov - Sun 6 Dec. Week B: Mon 7 - Sun 13 Dec.
    // Prices: Zinger(1) 650, Biryani single(5) 450, Raita(8) 80, Drink(18) 120, Burger Deal(24) 899.
    await _order('A1', DateTime(2026, 12, 1, 13, 10), [('5', 2), ('8', 2)]); // 1060
    await _order('A2', DateTime(2026, 12, 5, 20, 30), [('1', 1), ('18', 1)], type: 'Dine-in', pay: 'Card'); // 770
    await _order('B1', DateTime(2026, 12, 7, 13, 45), [('5', 1)]); // 450
    await _order('B2', DateTime(2026, 12, 9, 20, 5), [('24', 2)], type: 'Delivery', pay: 'Online transfer'); // 1798
    await _order('B3', DateTime(2026, 12, 9, 21, 15), [('1', 3), ('18', 2)], discount: 100); // 2190 - 100
  });

  test('sales_summary totals a range, end date inclusive', () async {
    final r = await tools.run('sales_summary', {'start_date': '2026-12-07', 'end_date': '2026-12-09'});
    expect(r['orders'], 3);
    expect(r['revenue'], 450 + 1798 + 2090);
    expect(r['average_order_value'], closeTo((450 + 1798 + 2090) / 3, 0.01));
    expect(r['discounts_given'], 100);
    expect(r['items_sold'], 1 + 2 + 5);
    expect(r['item_sales_before_discounts'], 450 + 1798 + 2190);
    expect(r['share_of_item_sales_with_known_cost_pct'], 100);
    expect(r['period'], '2026-12-07 to 2026-12-09');
  });

  test('a day with no orders returns zeros, not an error', () async {
    final r = await tools.run('sales_summary', {'start_date': '2026-12-02', 'end_date': '2026-12-02'});
    expect(r['orders'], 0);
    expect(r['revenue'], 0);
    expect(r['gross_profit_on_costed_items'], isNull);
  });

  test('top_items ranks by quantity, revenue and profit; lowest includes unsold items', () async {
    final range = {'start_date': '2026-11-30', 'end_date': '2026-12-13', 'category': null, 'limit': 3};
    final byQty = await tools.run('top_items', {...range, 'metric': 'quantity', 'order': 'highest'});
    final first = (byQty['items'] as List).first as Map;
    expect(first['name'], 'Zinger Burger');
    expect(first['quantity'], 4);

    final byRev = await tools.run('top_items', {...range, 'metric': 'revenue', 'order': 'highest'});
    expect(((byRev['items'] as List).first as Map)['revenue'], 2600); // 4 x 650

    final lowest = await tools.run('top_items', {...range, 'metric': 'quantity', 'order': 'lowest'});
    expect(((lowest['items'] as List).first as Map)['quantity'], 0);

    final burgers = await tools.run('top_items',
        {...range, 'category': 'burgers', 'metric': 'quantity', 'order': 'highest', 'limit': 30});
    expect((burgers['items'] as List).every((e) => (e as Map)['category'] == 'Burgers'), isTrue);
  });

  test('sales_by_time groups by hour, weekday and date', () async {
    final range = {'start_date': '2026-11-30', 'end_date': '2026-12-13'};
    final hours = await tools.run('sales_by_time', {...range, 'group_by': 'hour'});
    final rows = (hours['rows'] as List).cast<Map>();
    expect(rows.firstWhere((h) => h['hour'] == '20:00-20:59')['orders'], 2);

    final days = await tools.run('sales_by_time', {...range, 'group_by': 'weekday'});
    final wed = (days['rows'] as List).cast<Map>().firstWhere((d) => d['weekday'] == 'Wednesday');
    expect(wed['orders'], 2); // B2, B3 on Wed 9 Dec
    expect(wed['days_in_period'], 2);
    expect(wed['average_revenue_per_day'], closeTo((1798 + 2090) / 2, 0.01));

    final dates = await tools.run('sales_by_time', {...range, 'group_by': 'date'});
    expect((dates['rows'] as List).length, 4);
  });

  test('compare_periods gives both sides, the change and item movers', () async {
    final r = await tools.run('compare_periods', {
      'a_start_date': '2026-11-30', 'a_end_date': '2026-12-06',
      'b_start_date': '2026-12-07', 'b_end_date': '2026-12-13',
    });
    final rev = r['revenue'] as Map;
    expect(rev['a'], 1830);
    expect(rev['b'], 4338);
    expect(rev['change'], 2508);
    expect(rev['change_pct'], closeTo(137.0, 0.1));
    final up = (r['biggest_increases_b_vs_a'] as List).cast<Map>();
    expect(up.first['name'], 'Zinger Burger'); // 1 -> 3
    final down = (r['biggest_decreases_b_vs_a'] as List).cast<Map>();
    expect(down.map((d) => d['name']), contains('Raita'));
  });

  test('find_menu_items matches partial, case-insensitive and misspelled names', () async {
    Future<List<String>> names(String q) async => [
          for (final m in ((await tools.run('find_menu_items', {'query': q}))['matches'] as List).cast<Map>())
            m['name'] as String,
        ];
    expect(await names('biryani'), contains('Chicken Biryani (Single)'));
    expect(await names('ZINGER'), contains('Zinger Burger'));
    expect(await names('biryni'), contains('Chicken Biryani (Single)'));
    expect(await names('karahi'), isNotEmpty);
    expect(await names('pizza'), isEmpty);
  });

  test('item_details shows price, recipe cost, margin, recipe and sales', () async {
    final r = await tools.run('item_details',
        {'item_id': '13', 'start_date': '2026-11-30', 'end_date': '2026-12-13'});
    expect(r['name'], 'Naan');
    expect(r['cost'], 18);
    expect(r['cost_source'], 'recipe');
    expect(r['margin_pct'], 64);
    expect((r['recipe_per_one'] as List).single, {'ingredient': 'Flour (atta/maida)', 'quantity': 0.12, 'unit': 'kg'});

    final deal = await tools.run('item_details',
        {'item_id': '24', 'start_date': '2026-11-30', 'end_date': '2026-12-13'});
    expect(deal['cost_source'], 'sum of deal contents');
    expect((deal['sales'] as Map)['quantity'], 2);
    expect(deal['deal_contains'], hasLength(3));
  });

  test('stock_status reports use per day and days left; only_low filters', () async {
    final all = await tools.run('stock_status', {'only_low': false});
    final buns = (all['ingredients'] as List).cast<Map>().firstWhere((i) => i['ingredient'] == 'Burger bun');
    // Buns used: A2 1, B2 2 (deal), B3 3 = 6. Selling started 1 Dec, so the
    // average is over the 10 days 1-10 Dec, not a full 14.
    expect(buns['stock'], 60 - 6);
    expect(buns['average_daily_use_last_14_days'], closeTo(6 / 10, 0.001));
    expect(buns['estimated_days_left'], closeTo(54 / (6 / 10), 0.1));

    await KitchenRepository.adjust('ing-bun', 5);
    final low = await tools.run('stock_status', {'only_low': true});
    expect((low['ingredients'] as List).cast<Map>().map((i) => i['ingredient']), ['Burger bun']);
  });

  test('order_mix splits by order type and payment', () async {
    final r = await tools.run('order_mix', {'start_date': '2026-11-30', 'end_date': '2026-12-13'});
    final types = (r['by_order_type'] as List).cast<Map>();
    expect(types.firstWhere((t) => t['name'] == 'Takeaway')['orders'], 3);
    expect(types.firstWhere((t) => t['name'] == 'Takeaway')['share_of_orders_pct'], 60);
    final pays = (r['by_payment_method'] as List).cast<Map>();
    expect(pays.firstWhere((p) => p['name'] == 'Online transfer')['revenue'], 1798);
  });

  test('deal_performance lists every deal with sales and saving', () async {
    final r = await tools.run('deal_performance', {'start_date': '2026-11-30', 'end_date': '2026-12-13'});
    final deals = (r['deals'] as List).cast<Map>();
    expect(deals, hasLength(3));
    final burger = deals.first;
    expect(burger['name'], startsWith('Burger Deal'));
    expect(burger['sold'], 2);
    expect(burger['price_if_bought_separately'], 650 + 250 + 120);
    expect(burger['customer_saves'], 1020 - 899);
  });

  group('bad input is reported, not guessed', () {
    for (final (name, input) in [
      ('sales_summary', {'start_date': '2026-13-01', 'end_date': '2026-12-01'}),
      ('sales_summary', {'start_date': '2026-02-30', 'end_date': '2026-03-01'}),
      ('sales_summary', {'start_date': '2026-12-09', 'end_date': '2026-12-01'}),
      ('top_items', {'start_date': '2026-12-01', 'end_date': '2026-12-02', 'metric': 'likes', 'order': 'highest', 'category': null, 'limit': 5}),
      ('item_details', {'item_id': 'nope', 'start_date': '2026-12-01', 'end_date': '2026-12-02'}),
      ('drop_tables', <String, dynamic>{}),
    ]) {
      test('$name $input', () async {
        await expectLater(tools.run(name, input), throwsA(isA<ToolInputError>()));
      });
    }
  });

  test('no tool result contains customer details', () async {
    final range = {'start_date': '2026-11-30', 'end_date': '2026-12-13'};
    final results = [
      await tools.run('sales_summary', range),
      await tools.run('top_items', {...range, 'metric': 'quantity', 'order': 'highest', 'category': null, 'limit': 30}),
      await tools.run('order_mix', range),
      await tools.run('compare_periods', {
        'a_start_date': '2026-11-30', 'a_end_date': '2026-12-06',
        'b_start_date': '2026-12-07', 'b_end_date': '2026-12-13',
      }),
      await tools.run('item_details', {...range, 'item_id': '1'}),
    ];
    final text = results.toString();
    expect(text, isNot(contains('Secret Customer')));
    expect(text, isNot(contains('03001234567')));
  });

  test('AI and report code never reads customer columns or the saved item JSON', () {
    final files = [
      ...Directory('lib/ai').listSync().whereType<File>(),
      ...Directory('lib/reports').listSync().whereType<File>(),
    ].where((f) => f.path.endsWith('.dart')).toList();
    expect(files.length, greaterThanOrEqualTo(5));
    for (final f in files) {
      final source = f.readAsStringSync();
      for (final forbidden in ['customerName', 'customerContact', 'customerAddress', 'items_json']) {
        expect(source.contains(forbidden), isFalse, reason: '${f.path} mentions $forbidden');
      }
    }
  });

  test('tool names match the server definitions (server/src/agent-config.ts)', () {
    final ts = File('server/src/agent-config.ts').readAsStringSync();
    final serverNames = RegExp(r'^\s{4}name: "(\w+)"', multiLine: true)
        .allMatches(ts)
        .map((m) => m[1])
        .toList();
    expect(serverNames, RestaurantTools.names);
  });

  test('ingredient sale history is tagged with the order, so stock use is traceable', () async {
    final h = await KitchenRepository.history('ing-bun');
    expect(h.where((t) => t.type == 'sale').map((t) => t.orderId).toSet(), {'A2', 'B2', 'B3'});
  });

  test('menu item parsing used by tools accepts deals', () {
    expect(MenuItem.fromRow({'id': 'x', 'name': 'n', 'price': 1, 'category': 'c', 'item_type': 'deal'}).isDeal, isTrue);
  });
}
