import '../services/database_helper.dart';

/// "Often ordered with" — plain counting, no AI (ADR-011).
///
/// For every two items A and B sold in the same order we count:
/// - together: orders that had both
/// - confidence(A -> B) = together / orders with A
/// - lift = together * all orders / (orders with A * orders with B)
///
/// Lift above 1 means the two sell together more often than chance would
/// explain; that filters out items that are in every order anyway (naan,
/// drinks). Works offline, costs nothing, and is instant at the counter.
class PairStat {
  PairStat(this.a, this.b, this.together, this.ordersA, this.ordersB, this.totalOrders);

  final String a;
  final String b;
  final int together;
  final int ordersA;
  final int ordersB;
  final int totalOrders;

  double get confidenceAtoB => together / ordersA;
  double get confidenceBtoA => together / ordersB;
  double get lift => together * totalOrders / (ordersA * ordersB);
  double get support => together / totalOrders;
}

/// A counter suggestion: [itemId] because of [becauseOf] in the cart.
class PairSuggestion {
  PairSuggestion(this.itemId, this.becauseOf, this.confidence, this.lift);
  final String itemId;
  final String becauseOf;

  /// Share of orders with [becauseOf] that also had [itemId].
  final double confidence;
  final double lift;
}

class PairingModel {
  PairingModel._(this.totalOrders, this._counts, this._pairs);

  /// Minimum orders containing both items before a pair is trusted.
  static const int minTogether = 3;
  static const double minLift = 1.2;
  static const double minConfidence = 0.15;

  final int totalOrders;
  final Map<String, int> _counts;
  final Map<String, Map<String, int>> _pairs;

  static final empty = PairingModel._(0, const {}, const {});

  /// Builds the model from baskets (the set of item ids in each order).
  factory PairingModel.fromBaskets(Iterable<Set<String>> baskets) {
    final counts = <String, int>{};
    final pairs = <String, Map<String, int>>{};
    var total = 0;
    for (final basket in baskets) {
      if (basket.isEmpty) continue;
      total++;
      final ids = basket.toList()..sort();
      for (var i = 0; i < ids.length; i++) {
        counts[ids[i]] = (counts[ids[i]] ?? 0) + 1;
        for (var j = i + 1; j < ids.length; j++) {
          final row = pairs.putIfAbsent(ids[i], () => {});
          row[ids[j]] = (row[ids[j]] ?? 0) + 1;
        }
      }
    }
    return PairingModel._(total, counts, pairs);
  }

  /// Loads baskets from orders in the last [days] days (default 60).
  static Future<PairingModel> load({int days = 60, DateTime? now}) {
    final n = now ?? DateTime.now();
    return loadBetween(DateTime(n.year, n.month, n.day - days).toIso8601String(),
        DateTime(n.year, n.month, n.day + 1).toIso8601String());
  }

  /// Loads baskets from orders with `start <= dateTime < endExclusive`.
  static Future<PairingModel> loadBetween(String start, String endExclusive) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('''
      SELECT oi.order_id AS o, oi.menu_item_id AS m
      FROM order_items oi JOIN orders ord ON ord.id = oi.order_id
      WHERE ord.dateTime >= ? AND ord.dateTime < ?
    ''', [start, endExclusive]);
    final baskets = <String, Set<String>>{};
    for (final r in rows) {
      baskets.putIfAbsent(r['o'] as String, () => {}).add(r['m'] as String);
    }
    return PairingModel.fromBaskets(baskets.values);
  }

  int _together(String a, String b) {
    if (a == b) return 0;
    final (x, y) = a.compareTo(b) < 0 ? (a, b) : (b, a);
    return _pairs[x]?[y] ?? 0;
  }

  PairStat? stat(String a, String b) {
    final t = _together(a, b);
    if (t == 0) return null;
    return PairStat(a, b, t, _counts[a]!, _counts[b]!, totalOrders);
  }

  bool _trusted(PairStat s) => s.together >= minTogether && s.lift >= minLift;

  /// Items to offer for a cart holding [cartIds], best first. [isSellable]
  /// drops hidden or removed items.
  List<PairSuggestion> suggestFor(Set<String> cartIds,
      {int limit = 3, bool Function(String id)? isSellable}) {
    if (cartIds.isEmpty || totalOrders == 0) return const [];
    final best = <String, PairSuggestion>{};
    for (final a in cartIds) {
      if (!_counts.containsKey(a)) continue;
      for (final b in _counts.keys) {
        if (cartIds.contains(b)) continue;
        if (isSellable != null && !isSellable(b)) continue;
        final s = stat(a, b);
        if (s == null || !_trusted(s) || s.confidenceAtoB < minConfidence) continue;
        final current = best[b];
        if (current == null || s.confidenceAtoB > current.confidence) {
          best[b] = PairSuggestion(b, a, s.confidenceAtoB, s.lift);
        }
      }
    }
    final list = best.values.toList()
      ..sort((x, y) => y.confidence != x.confidence
          ? y.confidence.compareTo(x.confidence)
          : y.lift.compareTo(x.lift));
    return list.take(limit).toList();
  }

  /// The strongest trusted pairs, for deal ideas. Sorted by how many orders
  /// had both, then by lift.
  List<PairStat> topPairs({int limit = 10}) {
    final list = <PairStat>[];
    _pairs.forEach((a, row) {
      row.forEach((b, _) {
        final s = stat(a, b)!;
        if (_trusted(s)) list.add(s);
      });
    });
    list.sort((x, y) => y.together != x.together
        ? y.together.compareTo(x.together)
        : y.lift.compareTo(x.lift));
    return list.take(limit).toList();
  }
}
