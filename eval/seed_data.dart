// Eval code runs only under flutter test, like test/.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:math';
import 'package:quickbill/data/starter_kitchen.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';

/// One generated order, kept in memory so expected answers can be computed
/// independently of the app's SQL (eval/expected.dart).
class EvalOrder {
  EvalOrder(this.id, this.at, this.lines, this.type, this.pay, this.discount, this.customer, this.phone);
  final String id;
  final DateTime at;
  final Map<String, int> lines;
  final String type;
  final String pay;
  final double discount;
  final String customer;
  final String phone;
}

class SeedResult {
  SeedResult(this.orders, this.end, this.menu, this.pulaoStoppedOn, this.ingredientStock);
  final List<EvalOrder> orders;

  /// The last day with data; the eval's "today".
  final DateTime end;
  final Map<String, MenuItem> menu;

  /// Planted: Beef Pulao (id 7) has no sales from this day on.
  final DateTime pulaoStoppedOn;

  /// Final ingredient stock set by the generator, by ingredient id.
  final Map<String, double> ingredientStock;
}

/// Planted patterns (docs/05-evaluation.md):
/// - biryani + raita, burger + fries + drink, karahi + naan
/// - weekend and evening rushes
/// - Beef Pulao stops selling 45 days before the end
/// - Seekh Kebab: a bestseller with a 10% margin (cost typed in as 540)
/// - Basmati rice: about 2 days of stock left at the end
const evalEnd = (2026, 12, 15); // a Tuesday
const pulaoStopDaysBeforeEnd = 45;
const seekhCost = 540.0;
const riceDaysLeft = 1.8;
const comfortableDays = 20.0;

Future<SeedResult> seedEvalData({int days = 182, int seed = 42}) async {
  await DatabaseHelper.instance.resetForTesting();
  final rnd = Random(seed);
  final end = DateTime(evalEnd.$1, evalEnd.$2, evalEnd.$3);
  final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
  await MenuRepository.setCost('12', seekhCost);
  final pulaoStop = DateTime(end.year, end.month, end.day - pulaoStopDaysBeforeEnd + 1);

  T pick<T>(Map<T, num> weights) {
    final total = weights.values.fold<num>(0, (a, b) => a + b);
    var r = rnd.nextDouble() * total;
    for (final e in weights.entries) {
      r -= e.value;
      if (r <= 0) return e.key;
    }
    return weights.keys.last;
  }

  const hours = {12: 2, 13: 4, 14: 3, 15: 1, 16: 1, 17: 2, 18: 3, 19: 6, 20: 8, 21: 7, 22: 4, 23: 1};
  const names = ['Ahmed Raza', 'Sana Malik', 'Bilal Khan', 'Ayesha Iqbal', 'Usman Tariq', 'Hira Shah'];
  final orders = <EvalOrder>[];
  var n = 0;
  for (var i = days - 1; i >= 0; i--) {
    final day = DateTime(end.year, end.month, end.day - i);
    final base = switch (day.weekday) {
      DateTime.friday => 36,
      DateTime.saturday || DateTime.sunday => 48,
      _ => 28,
    };
    final count = (base * (0.8 + rnd.nextDouble() * 0.4)).round();
    final times = [
      for (var k = 0; k < count; k++) DateTime(day.year, day.month, day.day, pick(hours), rnd.nextInt(60), rnd.nextInt(60)),
    ]..sort();
    for (final at in times) {
      final mains = <String, num>{
        '5': 18, '6': 6, '1': 14, '2': 6, '3': 4, '9': 5, '10': 3, '11': 5, '12': 12, '14': 8,
        if (day.isBefore(pulaoStop)) '7': 6,
        '24': 6, '25': 5, '26': 2,
      };
      final lines = <String, int>{};
      void add(String id, [int q = 1]) => lines[id] = (lines[id] ?? 0) + q;
      final mainCount = rnd.nextDouble() < 0.7 ? 1 : 2;
      for (var k = 0; k < mainCount; k++) {
        final m = pick(mains);
        add(m);
        if ((m == '5' || m == '6') && rnd.nextDouble() < 0.65) add('8');
        if (['1', '2', '3', '4'].contains(m)) {
          if (rnd.nextDouble() < 0.55) add('15');
          if (rnd.nextDouble() < 0.6) add('18');
        }
        if (m == '9' || m == '10') {
          if (rnd.nextDouble() < 0.9) add('13', 2 + rnd.nextInt(4));
          if (rnd.nextDouble() < 0.4) add('19');
        }
        if ((m == '11' || m == '12') && rnd.nextDouble() < 0.7) add('13', 1 + rnd.nextInt(3));
      }
      if (rnd.nextDouble() < 0.12) add('23');
      if (rnd.nextDouble() < 0.05) add('21');
      final type = pick({'Takeaway': 45, 'Dine-in': 35, 'Delivery': 20});
      final pay = pick({'Cash': 60, 'Card': 25, 'Online transfer': 15});
      final subtotal = lines.entries.fold<double>(0, (s, e) => s + menu[e.key]!.price * e.value);
      final discount = rnd.nextDouble() < 0.05 ? (subtotal * 0.10).roundToDouble() : 0.0;
      final who = type == 'Delivery' ? names[rnd.nextInt(names.length)] : '';
      final phone = type == 'Delivery' ? '0300${(1000000 + rnd.nextInt(8999999))}' : '';
      orders.add(EvalOrder('E${(n++).toString().padLeft(6, '0')}', at, lines, type, pay, discount, who, phone));
    }
  }

  for (final o in orders) {
    final items = [for (final e in o.lines.entries) CartItem(menuItem: menu[e.key]!, quantity: e.value)];
    final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
    await OrderService.placeOrder(Receipt(
      id: o.id, dateTime: o.at, tableNumber: o.type == 'Dine-in' ? 'T1' : 'N/A', items: items,
      subtotal: subtotal, taxRate: 0, taxAmount: 0, serviceChargeRate: 0, serviceChargeAmount: 0,
      discountAmount: o.discount, grandTotal: subtotal - o.discount, paymentMethod: o.pay, orderType: o.type,
      customerName: o.customer, customerContact: o.phone,
    ));
  }

  // Set closing stock: ~20 days of use, except rice at ~1.8 days.
  final use = ingredientUse(orders, DateTime(end.year, end.month, end.day - 13), end);
  final stock = <String, double>{};
  for (final i in await KitchenRepository.ingredients()) {
    final perDay = (use[i.id] ?? 0) / 14;
    final target = perDay <= 0
        ? i.lowStockThreshold * 3
        : perDay * (i.id == 'ing-rice' ? riceDaysLeft : comfortableDays);
    final rounded = (target * 1000).round() / 1000;
    await KitchenRepository.adjust(i.id, rounded);
    stock[i.id] = rounded;
  }
  return SeedResult(orders, end, menu, pulaoStop, stock);
}

/// Ingredient use from the starter recipes, with deals expanded, for orders
/// on days `from..to` (inclusive). Independent of the app's ledger.
Map<String, double> ingredientUse(List<EvalOrder> orders, DateTime from, DateTime to) {
  final last = DateTime(to.year, to.month, to.day + 1);
  final out = <String, double>{};
  for (final o in orders) {
    if (o.at.isBefore(from) || !o.at.isBefore(last)) continue;
    o.lines.forEach((id, q) {
      final parts = kStarterDeals[id] ?? {id: 1};
      parts.forEach((dish, dq) {
        (kStarterRecipes[dish] ?? const <String, double>{}).forEach((ing, amount) {
          out[ing] = (out[ing] ?? 0) + amount * q * dq;
        });
      });
    });
  }
  return out;
}
