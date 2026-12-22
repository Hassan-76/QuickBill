import 'package:quickbill/data/starter_kitchen.dart';
import 'seed_data.dart';

/// Expected answers, computed straight from the generated orders in memory
/// with the starter recipes and prices. Deliberately shares no code with the
/// app's tools, so a bug in a tool shows up as a failed eval, not as a
/// matching wrong answer (ADR-008).
class Facts {
  Facts(this.seed);
  final SeedResult seed;

  DateTime get end => seed.end;
  DateTime day(int offset) => DateTime(end.year, end.month, end.day + offset);

  Iterable<EvalOrder> between(DateTime from, DateTime to) {
    final last = DateTime(to.year, to.month, to.day + 1);
    return seed.orders.where((o) => !o.at.isBefore(from) && o.at.isBefore(last));
  }

  double price(String id) => seed.menu[id]!.price;
  double subtotal(EvalOrder o) => o.lines.entries.fold(0.0, (s, e) => s + price(e.key) * e.value);
  double total(EvalOrder o) => subtotal(o) - o.discount;

  double revenue(DateTime a, DateTime b) => between(a, b).fold(0.0, (s, o) => s + total(o));
  int orders(DateTime a, DateTime b) => between(a, b).length;
  double avg(DateTime a, DateTime b) => orders(a, b) == 0 ? 0 : revenue(a, b) / orders(a, b);
  double discounts(DateTime a, DateTime b) => between(a, b).fold(0.0, (s, o) => s + o.discount);

  Map<String, int> qty(DateTime a, DateTime b) {
    final m = <String, int>{};
    for (final o in between(a, b)) {
      o.lines.forEach((id, q) => m[id] = (m[id] ?? 0) + q);
    }
    return m;
  }

  int qtyOf(String id, DateTime a, DateTime b) => qty(a, b)[id] ?? 0;
  double revenueOf(String id, DateTime a, DateTime b) => qtyOf(id, a, b) * price(id);

  MapEntry<String, int> topByQty(DateTime a, DateTime b) =>
      qty(a, b).entries.reduce((x, y) => y.value > x.value ? y : x);
  MapEntry<String, double> topByRevenue(DateTime a, DateTime b) => qty(a, b)
      .entries
      .map((e) => MapEntry(e.key, e.value * price(e.key)))
      .reduce((x, y) => y.value > x.value ? y : x);

  int busiestHour(DateTime a, DateTime b) {
    final c = <int, int>{};
    for (final o in between(a, b)) {
      c[o.at.hour] = (c[o.at.hour] ?? 0) + 1;
    }
    return c.entries.reduce((x, y) => y.value > x.value ? y : x).key;
  }

  /// Weekday with the highest average revenue per day of that weekday.
  int busiestWeekday(DateTime a, DateTime b) {
    final rev = <int, double>{};
    final daysOf = <int, int>{};
    for (var d = a; !d.isAfter(b); d = DateTime(d.year, d.month, d.day + 1)) {
      daysOf[d.weekday] = (daysOf[d.weekday] ?? 0) + 1;
    }
    for (final o in between(a, b)) {
      rev[o.at.weekday] = (rev[o.at.weekday] ?? 0) + total(o);
    }
    return rev.entries.reduce((x, y) => y.value / daysOf[y.key]! > x.value / daysOf[x.key]! ? y : x).key;
  }

  double pctChange(double from, double to) => (to - from) / from * 100;

  double payRevenue(String pay, DateTime a, DateTime b) =>
      between(a, b).where((o) => o.pay == pay).fold(0.0, (s, o) => s + total(o));
  double payOrderShare(String pay, DateTime a, DateTime b) =>
      between(a, b).where((o) => o.pay == pay).length / orders(a, b) * 100;
  int typeCount(String type, DateTime a, DateTime b) => between(a, b).where((o) => o.type == type).length;
  double typeShare(String type, DateTime a, DateTime b) => typeCount(type, a, b) / orders(a, b) * 100;

  /// % of orders containing [a] that also contain [b].
  double pairPct(String a, String b, DateTime from, DateTime to) {
    final withA = between(from, to).where((o) => o.lines.containsKey(a)).toList();
    return withA.where((o) => o.lines.containsKey(b)).length / withA.length * 100;
  }

  /// Average daily quantity of dish [id] (deals expanded) over the same
  /// weekday, using the last 4 such days before both [date] and today
  /// ([end], which is still being sold).
  double prepAverage(String id, DateTime date) {
    var sum = 0;
    var weeks = 0;
    var last = DateTime(date.year, date.month, date.day - 7);
    while (!last.isBefore(day(0))) {
      last = DateTime(last.year, last.month, last.day - 7);
    }
    for (var w = 0; w < 4; w++) {
      final d = DateTime(last.year, last.month, last.day - 7 * w);
      final os = between(d, d).toList();
      if (os.isEmpty) continue;
      weeks++;
      for (final o in os) {
        o.lines.forEach((item, q) {
          final parts = kStarterDeals[item] ?? {item: 1};
          sum += q * (parts[id] ?? 0);
        });
      }
    }
    return weeks == 0 ? 0 : sum / weeks;
  }

  static final _ingCost = {for (final i in kStarterIngredients) i.$1: i.$6.toDouble()};

  /// Cost of one [id]: typed-in cost (Seekh Kebab), else recipe, else
  /// sum of deal contents.
  double unitCost(String id) {
    if (id == '12') return seekhCost;
    final deal = kStarterDeals[id];
    if (deal != null) return deal.entries.fold(0.0, (s, e) => s + unitCost(e.key) * e.value);
    return (kStarterRecipes[id] ?? const <String, double>{})
        .entries
        .fold(0.0, (s, e) => s + _ingCost[e.key]! * e.value);
  }

  double marginPct(String id) => (price(id) - unitCost(id)) / price(id) * 100;

  /// After discounts: each order's discount is shared across its lines in
  /// proportion to their value, the same way the app's tool counts it.
  double grossProfit(DateTime a, DateTime b) {
    var p = 0.0;
    for (final o in between(a, b)) {
      final sub = subtotal(o);
      final keep = sub > 0 ? 1 - (o.discount / sub).clamp(0.0, 1.0) : 1.0;
      o.lines.forEach((id, q) => p += (price(id) * keep - unitCost(id)) * q);
    }
    return p;
  }
}
