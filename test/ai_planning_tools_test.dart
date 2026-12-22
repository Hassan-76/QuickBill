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

late Map<String, MenuItem> _menu;
var _n = 0;

Future<void> _order(DateTime at, Map<String, int> lines) async {
  final items = [for (final e in lines.entries) CartItem(menuItem: _menu[e.key]!, quantity: e.value)];
  final total = items.fold<double>(0, (s, i) => s + i.lineTotal);
  await OrderService.placeOrder(Receipt(
    id: 'T${_n++}', dateTime: at, tableNumber: 'N/A', items: items, subtotal: total,
    taxRate: 0, taxAmount: 0, serviceChargeRate: 0, serviceChargeAmount: 0,
    discountAmount: 0, grandTotal: total, paymentMethod: 'Cash',
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  // "Today" is Thursday 17 Dec 2026. Past Thursdays: 10, 3 Dec, 26, 19 Nov.
  final today = DateTime(2026, 12, 17, 18);
  final tools = RestaurantTools(now: () => today);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
    _menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
    // Thursdays: biryani 10, 12, 8, 14 (one via the Biryani Deal each week); zinger 4 each.
    final biryani = [10, 12, 8, 14];
    for (var w = 1; w <= 4; w++) {
      final d = DateTime(2026, 12, 17 - 7 * w, 13);
      await _order(d, {'5': biryani[w - 1] - 1, '8': 3});
      await _order(d.add(const Duration(hours: 1)), {'25': 1});
      await _order(d.add(const Duration(hours: 2)), {'1': 4});
    }
    // Pairs: zinger + fries together 4 times in the last week.
    for (var i = 0; i < 4; i++) {
      await _order(DateTime(2026, 12, 14, 20, i), {'1': 1, '15': 1});
    }
  });

  test('prep_forecast averages the same weekday and expands deals', () async {
    final r = await tools.run('prep_forecast', {'date': '2026-12-17'});
    expect(r['weekday'], 'Thursday');
    expect(r['weeks_used'], 4);
    final dishes = (r['dishes'] as List).cast<Map>();
    final b = dishes.firstWhere((d) => d['item_id'] == '5');
    expect(b['average'], 11.0);
    expect(b['lowest'], 8);
    expect(b['highest'], 14);
    expect(b['suggested_prep'], 11);
    final raita = dishes.firstWhere((d) => d['item_id'] == '8');
    expect(raita['average'], 4.0, reason: '3 direct + 1 inside the deal');
    final rice = (r['ingredients_for_suggested_prep'] as List).cast<Map>().firstWhere((i) => i['ingredient'] == 'Basmati rice');
    expect(rice['needed'], closeTo(11 * 0.15, 1e-9));
  });

  test('prep_forecast leaves out today, which is still being sold', () async {
    await _order(DateTime(2026, 12, 17, 12), {'5': 1});
    final r = await tools.run('prep_forecast', {'date': '2026-12-24'});
    expect(r['based_on_days'], isNot(contains('2026-12-17')));
    expect(r['weeks_used'], 4);
    final b = (r['dishes'] as List).cast<Map>().firstWhere((d) => d['item_id'] == '5');
    expect(b['average'], 11.0);
  });

  test('prep_forecast with no history says so', () async {
    final r = await tools.run('prep_forecast', {'date': '2026-12-19'});
    expect(r['weeks_used'], 0);
    expect(r['note'], contains('nothing to base'));
  });

  test('ordered_together finds pairs and flags ones already in a deal', () async {
    final r = await tools.run('ordered_together', {'start_date': '2026-11-01', 'end_date': '2026-12-17', 'limit': 10});
    final pairs = (r['pairs'] as List).cast<Map>();
    final zf = pairs.firstWhere((p) => {(p['first'] as Map)['item_id'], (p['second'] as Map)['item_id']}.containsAll({'1', '15'}));
    expect(zf['orders_with_both'], 4);
    expect(zf['already_in_a_deal'], isTrue, reason: 'Burger Deal has zinger + fries');
    final br = pairs.where((p) => {(p['first'] as Map)['item_id'], (p['second'] as Map)['item_id']}.containsAll({'5', '8'}));
    expect(br.single['orders_with_both'], 4);
  });

  test('menu_analysis sorts sold items into four groups and lists unsold ones', () async {
    final r = await tools.run('menu_analysis', {'start_date': '2026-11-01', 'end_date': '2026-12-17'});
    final groups = (r['groups'] as Map).cast<String, List>();
    final all = groups.values.expand((g) => g).cast<Map>().map((x) => x['item_id']).toSet();
    expect(all, containsAll(['1', '5', '8', '15', '25']));
    expect(groups.keys, ['stars', 'workhorses', 'puzzles', 'dogs']);
    expect((r['not_sold'] as List), contains('Beef Pulao'));
    final biryaniGroup = groups.entries.firstWhere((e) => e.value.any((x) => (x as Map)['item_id'] == '5')).key;
    expect(['stars', 'workhorses'], contains(biryaniGroup), reason: 'biryani is the most sold');
  });

  test('reorder_list suggests enough to cover the days plus the low level', () async {
    // Burger buns: 60 at start, 4 used on 14 Dec (zinger+fries) and 4 on 10 Dec = 8 in 14 days.
    await KitchenRepository.adjust('ing-bun', 2);
    final r = await tools.run('reorder_list', {'days_to_cover': 7});
    final bun = (r['items'] as List).cast<Map>().firstWhere((i) => i['ingredient'] == 'Burger bun');
    final perDay = 8 / 14;
    expect(bun['average_daily_use'], closeTo(perDay, 0.001));
    final low = (await KitchenRepository.ingredients()).firstWhere((i) => i.id == 'ing-bun').lowStockThreshold;
    expect(bun['buy'], (perDay * 7 + low - 2).ceilToDouble());
    expect(bun['estimated_cost'], isNotNull);
    expect(r['estimated_total'], greaterThan(0));
  });

  test('daily use on a new install divides by the days it has been selling', () async {
    await DatabaseHelper.instance.resetForTesting();
    _menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
    // First ever orders two days ago: 6 zinger burgers (6 buns) over 3 days of trading.
    await _order(DateTime(2026, 12, 15, 13), {'1': 6});
    final r = await tools.run('stock_status', {'only_low': false});
    final bun = (r['ingredients'] as List).cast<Map>().firstWhere((i) => i['ingredient'] == 'Burger bun');
    expect(bun['average_daily_use_last_14_days'], closeTo(6 / 3, 0.001));
  });
}
