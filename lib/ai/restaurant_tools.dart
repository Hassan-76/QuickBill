import 'dart:math' as math;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/menu_item.dart';
import '../services/database_helper.dart';
import '../services/kitchen_repository.dart';
import 'pairings.dart';
import 'suggestions.dart';

/// A tool input the model got wrong (bad date, unknown item...). Sent back
/// as an error tool_result so the model can correct itself.
class ToolInputError implements Exception {
  ToolInputError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The read-only tools the assistant can call (ADR-007, ADR-008).
///
/// Every number the assistant states is computed here, never by the model.
/// Results are plain JSON maps with money rounded to 2 decimals and the
/// period they cover.
///
/// PRIVACY: these queries must never read the customer columns of `orders`
/// or the saved item JSON (docs/06-security-privacy.md). A test scans this file
/// for those names.
///
/// The names and inputs must match server/src/agent-config.ts (also tested).
class RestaurantTools {
  RestaurantTools({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  static const List<String> names = [
    'sales_summary',
    'top_items',
    'sales_by_time',
    'compare_periods',
    'find_menu_items',
    'item_details',
    'stock_status',
    'order_mix',
    'deal_performance',
    'ordered_together',
    'prep_forecast',
    'menu_analysis',
    'reorder_list',
    'propose_deal',
    'propose_price_change',
  ];

  Future<Database> get _db => DatabaseHelper.instance.database;

  /// Runs [name] with [input]. Throws [ToolInputError] for bad input.
  Future<Map<String, Object?>> run(String name, Map<String, dynamic> input) async {
    switch (name) {
      case 'sales_summary':
        return salesSummary(_range(input));
      case 'top_items':
        return topItems(
          _range(input),
          metric: _enum(input, 'metric', const ['quantity', 'revenue', 'profit']),
          lowest: _enum(input, 'order', const ['highest', 'lowest']) == 'lowest',
          category: input['category'] as String?,
          limit: ((input['limit'] as num?)?.toInt() ?? 10).clamp(1, 30),
        );
      case 'sales_by_time':
        return salesByTime(_range(input),
            _enum(input, 'group_by', const ['hour', 'weekday', 'date']));
      case 'compare_periods':
        return comparePeriods(
          _range(input, start: 'a_start_date', end: 'a_end_date'),
          _range(input, start: 'b_start_date', end: 'b_end_date'),
        );
      case 'find_menu_items':
        return findMenuItems(_string(input, 'query'));
      case 'item_details':
        return itemDetails(_string(input, 'item_id'), _range(input));
      case 'stock_status':
        return stockStatus(onlyLow: input['only_low'] == true);
      case 'order_mix':
        return orderMix(_range(input));
      case 'deal_performance':
        return dealPerformance(_range(input));
      case 'ordered_together':
        return orderedTogether(_range(input), limit: ((input['limit'] as num?)?.toInt() ?? 10).clamp(1, 20));
      case 'prep_forecast':
        return prepForecast(_date(input, 'date'));
      case 'menu_analysis':
        return menuAnalysis(_range(input));
      case 'reorder_list':
        return reorderList(((input['days_to_cover'] as num?)?.toInt() ?? 3).clamp(1, 14));
      case 'propose_deal':
        return proposeDeal(input);
      case 'propose_price_change':
        return proposePriceChange(input);
      default:
        throw ToolInputError('Unknown tool $name');
    }
  }

  // -------------------------------------------------------------------------
  // Tools
  // -------------------------------------------------------------------------

  Future<Map<String, Object?>> salesSummary(DateRange r) async {
    final db = await _db;
    final o = (await db.rawQuery('''
      SELECT COUNT(*) AS orders, COALESCE(SUM(grandTotal), 0) AS revenue,
             COALESCE(SUM(discountAmount), 0) AS discounts,
             COALESCE(SUM(taxAmount), 0) AS tax,
             COALESCE(SUM(serviceChargeAmount), 0) AS service
      FROM orders WHERE dateTime >= ? AND dateTime < ?
    ''', r.args)).first;
    final i = (await db.rawQuery('''
      SELECT COALESCE(SUM(oi.quantity), 0) AS items_sold,
             COALESCE(SUM(oi.line_total), 0) AS item_sales,
             COALESCE(SUM(CASE WHEN oi.unit_cost IS NOT NULL THEN oi.line_total END), 0) AS costed_sales,
             -- Each order's discount is shared across its lines in proportion
             -- to their value, so profit is after discounts like revenue.
             COALESCE(SUM(CASE WHEN oi.unit_cost IS NOT NULL THEN oi.line_total *
                   (1 - MIN(1, MAX(0, CASE WHEN o.subtotal > 0
                                          THEN o.discountAmount / o.subtotal
                                          ELSE 0 END))) END), 0) AS costed_net_sales,
             COALESCE(SUM(oi.unit_cost * oi.quantity), 0) AS item_cost
      FROM order_items oi JOIN orders o ON o.id = oi.order_id
      WHERE o.dateTime >= ? AND o.dateTime < ?
    ''', r.args)).first;
    final orders = _int(o['orders']);
    final revenue = _num(o['revenue']);
    final itemSales = _num(i['item_sales']);
    final costedSales = _num(i['costed_sales']);
    final costedNetSales = _num(i['costed_net_sales']);
    final itemCost = _num(i['item_cost']);
    return {
      'period': r.label,
      'orders': orders,
      'revenue': _money(revenue),
      'average_order_value': orders == 0 ? 0 : _money(revenue / orders),
      'discounts_given': _money(_num(o['discounts'])),
      'tax_collected': _money(_num(o['tax'])),
      'service_charge_collected': _money(_num(o['service'])),
      'items_sold': _int(i['items_sold']),
      'item_sales_before_discounts': _money(itemSales),
      'gross_profit_on_costed_items':
          costedNetSales <= 0 ? null : _money(costedNetSales - itemCost),
      'gross_margin_pct_on_costed_items': costedNetSales <= 0
          ? null
          : _pct((costedNetSales - itemCost) / costedNetSales),
      'share_of_item_sales_with_known_cost_pct':
          itemSales == 0 ? null : _pct(costedSales / itemSales),
      'note': 'Revenue is what customers paid (after discounts, with tax and service). '
          'Gross profit is after discounts (each order\'s discount is shared across its items) '
          'and covers only items whose cost was known at the time of sale.',
    };
  }

  Future<Map<String, Object?>> topItems(DateRange r,
      {required String metric,
      required bool lowest,
      String? category,
      int limit = 10}) async {
    final db = await _db;
    final sold = await db.rawQuery('''
      SELECT oi.menu_item_id AS id, oi.name AS name, oi.category AS category,
             MAX(o.dateTime) AS last_sold, -- so name is the latest sale's
             SUM(oi.quantity) AS quantity, SUM(oi.line_total) AS revenue,
             SUM(CASE WHEN oi.unit_cost IS NOT NULL
                      THEN oi.line_total - oi.unit_cost * oi.quantity END) AS profit,
             SUM(CASE WHEN oi.unit_cost IS NULL THEN oi.quantity ELSE 0 END) AS uncosted_qty
      FROM order_items oi JOIN orders o ON o.id = oi.order_id
      WHERE o.dateTime >= ? AND o.dateTime < ?
      GROUP BY oi.menu_item_id
    ''', r.args);
    final menu = {for (final m in await db.query('menu_items')) m['id'] as String: m};
    final rows = <String, Map<String, Object?>>{};
    for (final s in sold) {
      final uncosted = _int(s['uncosted_qty']);
      rows[s['id'] as String] = {
        'item_id': s['id'],
        // What it's called now; the name at sale time if it's not in the menu.
        'name': menu[s['id']]?['name'] ?? s['name'],
        'category': menu[s['id']]?['category'] ?? s['category'],
        'quantity': _int(s['quantity']),
        'revenue': _money(_num(s['revenue'])),
        'gross_profit': uncosted == _int(s['quantity']) ? null : _money(_num(s['profit'])),
        if (uncosted > 0) 'units_without_known_cost': uncosted,
      };
    }
    // Active items with no sales count as zero (so "slowest sellers" finds them).
    for (final m in menu.values.where((m) => m['is_active'] == 1)) {
      final id = m['id'] as String;
      rows.putIfAbsent(id, () => {
            'item_id': id,
            'name': m['name'],
            'category': m['category'],
            'quantity': 0,
            'revenue': 0,
            'gross_profit': 0,
          });
    }
    var list = rows.values.toList();
    if (category != null && category.trim().isNotEmpty) {
      final c = category.trim().toLowerCase();
      list = list.where((e) => (e['category'] as String).toLowerCase() == c).toList();
    }
    final key = metric == 'profit' ? 'gross_profit' : metric;
    if (metric == 'profit') list = list.where((e) => e[key] != null).toList();
    list.sort((a, b) {
      final c = (_num(a[key])).compareTo(_num(b[key]));
      return lowest ? c : -c;
    });
    return {
      'period': r.label,
      'metric': metric,
      'order': lowest ? 'lowest' : 'highest',
      'category': ?category,
      'items': list.take(limit).toList(),
      'note': 'Revenue and profit are item sales before order discounts, tax and service charge.',
    };
  }

  Future<Map<String, Object?>> salesByTime(DateRange r, String groupBy) async {
    final db = await _db;
    final expr = switch (groupBy) {
      'hour' => 'CAST(substr(dateTime, 12, 2) AS INTEGER)',
      'weekday' => "CAST(strftime('%w', substr(dateTime, 1, 19)) AS INTEGER)",
      _ => 'substr(dateTime, 1, 10)',
    };
    final rows = await db.rawQuery('''
      SELECT $expr AS bucket, COUNT(*) AS orders, SUM(grandTotal) AS revenue
      FROM orders WHERE dateTime >= ? AND dateTime < ?
      GROUP BY bucket ORDER BY bucket
    ''', r.args);
    const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    final weekdayCounts = List<int>.filled(7, 0);
    for (var d = r.start; d.isBefore(r.endExclusive); d = DateTime(d.year, d.month, d.day + 1)) {
      weekdayCounts[d.weekday % 7]++;
    }
    final buckets = rows.map((row) {
      final orders = _int(row['orders']);
      final revenue = _num(row['revenue']);
      return switch (groupBy) {
        'hour' => {
            'hour': '${row['bucket'].toString().padLeft(2, '0')}:00-${row['bucket'].toString().padLeft(2, '0')}:59',
            'orders': orders,
            'revenue': _money(revenue),
          },
        'weekday' => {
            'weekday': days[_int(row['bucket'])],
            'orders': orders,
            'revenue': _money(revenue),
            'days_in_period': weekdayCounts[_int(row['bucket'])],
            'average_revenue_per_day': _money(revenue / math.max(1, weekdayCounts[_int(row['bucket'])])),
          },
        _ => {'date': row['bucket'], 'orders': orders, 'revenue': _money(revenue)},
      };
    }).toList();
    return {'period': r.label, 'group_by': groupBy, 'rows': buckets};
  }

  Future<Map<String, Object?>> comparePeriods(DateRange a, DateRange b) async {
    final db = await _db;
    Future<Map<String, num>> totals(DateRange r) async {
      final row = (await db.rawQuery(
          'SELECT COUNT(*) AS n, COALESCE(SUM(grandTotal), 0) AS rev FROM orders WHERE dateTime >= ? AND dateTime < ?',
          r.args)).first;
      final n = _int(row['n']);
      final rev = _num(row['rev']);
      return {'orders': n, 'revenue': _money(rev), 'average_order_value': n == 0 ? 0 : _money(rev / n)};
    }

    Future<Map<String, (String, int)>> qty(DateRange r) async {
      final rows = await db.rawQuery('''
        SELECT oi.menu_item_id AS id, COALESCE(m.name, oi.name) AS name,
               MAX(o.dateTime) AS last_sold, SUM(oi.quantity) AS q
        FROM order_items oi JOIN orders o ON o.id = oi.order_id
        LEFT JOIN menu_items m ON m.id = oi.menu_item_id
        WHERE o.dateTime >= ? AND o.dateTime < ? GROUP BY oi.menu_item_id
      ''', r.args);
      return {for (final x in rows) x['id'] as String: (x['name'] as String, _int(x['q']))};
    }

    final ta = await totals(a), tb = await totals(b);
    final qa = await qty(a), qb = await qty(b);
    final changes = <Map<String, Object?>>[];
    for (final id in {...qa.keys, ...qb.keys}) {
      final na = qa[id]?.$2 ?? 0, nb = qb[id]?.$2 ?? 0;
      if (na == nb) continue;
      changes.add({
        'name': qa[id]?.$1 ?? qb[id]!.$1,
        'quantity_a': na,
        'quantity_b': nb,
        'change': nb - na,
      });
    }
    changes.sort((x, y) => (y['change'] as int).compareTo(x['change'] as int));
    Map<String, Object?> diff(String k) {
      final va = ta[k]!, vb = tb[k]!;
      return {
        'a': va,
        'b': vb,
        'change': _money((vb - va).toDouble()),
        'change_pct': va == 0 ? null : _pct((vb - va) / va),
      };
    }

    return {
      'period_a': a.label,
      'period_b': b.label,
      'orders': diff('orders'),
      'revenue': diff('revenue'),
      'average_order_value': diff('average_order_value'),
      'biggest_increases_b_vs_a': changes.where((c) => (c['change'] as int) > 0).take(5).toList(),
      'biggest_decreases_b_vs_a':
          changes.reversed.where((c) => (c['change'] as int) < 0).take(5).toList(),
      'note': 'change = period B minus period A.',
    };
  }

  Future<Map<String, Object?>> findMenuItems(String query) async {
    final q = _norm(query);
    if (q.isEmpty) throw ToolInputError('query is empty');
    final items = (await (await _db).query('menu_items', where: 'is_active = 1'))
        .map(MenuItem.fromRow)
        .toList();
    final scored = <(int, MenuItem)>[];
    for (final m in items) {
      final name = _norm(m.name);
      int? score;
      if (name == q) {
        score = 0;
      } else if (name.contains(q)) {
        score = 1;
      } else {
        final qWords = q.split(' ');
        final nWords = name.split(' ');
        final allMatch = qWords.every((w) => nWords.any((n) =>
            n.startsWith(w) || (w.length >= 4 && _editDistance(w, n) <= (w.length >= 7 ? 2 : 1))));
        if (allMatch) score = 2;
      }
      if (score != null) scored.add((score, m));
    }
    scored.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.name.length.compareTo(b.$2.name.length));
    return {
      'query': query,
      'matches': [
        for (final (_, m) in scored.take(10))
          {'item_id': m.id, 'name': m.name, 'category': m.category, 'type': m.itemType, 'price': m.price},
      ],
      if (scored.isEmpty) 'note': 'No menu item matches. Ask the owner which item they mean.',
    };
  }

  Future<Map<String, Object?>> itemDetails(String id, DateRange r) async {
    final db = await _db;
    final rows = await db.query('menu_items', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw ToolInputError('No menu item with id $id. Use find_menu_items first.');
    final m = MenuItem.fromRow(rows.first);
    final costs = await KitchenRepository.effectiveCosts();
    final cost = costs[m.id];
    final sales = (await db.rawQuery('''
      SELECT COALESCE(SUM(oi.quantity), 0) AS q, COALESCE(SUM(oi.line_total), 0) AS rev,
             COUNT(DISTINCT oi.order_id) AS orders
      FROM order_items oi JOIN orders o ON o.id = oi.order_id
      WHERE oi.menu_item_id = ? AND o.dateTime >= ? AND o.dateTime < ?
    ''', [id, ...r.args])).first;
    final last = (await db.rawQuery('''
      SELECT MAX(o.dateTime) AS last FROM order_items oi JOIN orders o ON o.id = oi.order_id
      WHERE oi.menu_item_id = ?
    ''', [id])).first['last'] as String?;

    final ingredients = {
      for (final i in await KitchenRepository.ingredients(activeOnly: false)) i.id: i,
    };
    final activeIngredients = {for (final i in await KitchenRepository.ingredients()) i.id};
    final recipe = [
      for (final l in await KitchenRepository.recipe(id))
        {
          'ingredient': ingredients[l.ingredientId]?.name ?? l.ingredientId,
          'quantity': l.quantity,
          'unit': ingredients[l.ingredientId]?.unit,
          if (!activeIngredients.contains(l.ingredientId)) 'removed_from_kitchen': true,
        },
    ];
    final names = {for (final x in await db.query('menu_items')) x['id'] as String: x['name']};
    final deal = [
      for (final c in await KitchenRepository.dealComponents(id))
        {'item': names[c.menuItemId] ?? c.menuItemId, 'quantity': c.quantity},
    ];
    return {
      'item_id': m.id,
      'name': m.name,
      'category': m.category,
      'type': m.itemType,
      'on_menu': rows.first['is_active'] == 1,
      'price': m.price,
      'cost': cost == null ? null : _money(cost),
      'cost_source': m.cost != null
          ? 'typed in by owner'
          : cost != null
              ? (m.isDeal ? 'sum of deal contents' : 'recipe')
              : 'unknown',
      'margin_pct': cost == null || m.price <= 0 ? null : _pct((m.price - cost) / m.price),
      if (recipe.isNotEmpty) 'recipe_per_one': recipe,
      if (deal.isNotEmpty) 'deal_contains': deal,
      'sales': {
        'period': r.label,
        'quantity': _int(sales['q']),
        'revenue': _money(_num(sales['rev'])),
        'orders': _int(sales['orders']),
      },
      'last_sold': last?.substring(0, 10),
    };
  }

  Future<Map<String, Object?>> stockStatus({required bool onlyLow}) async {
    final today = _now();
    final use = await _dailyUse();
    final list = <Map<String, Object?>>[];
    for (final i in await KitchenRepository.ingredients()) {
      if (onlyLow && !i.isLow) continue;
      final perDay = use[i.id] ?? 0;
      list.add({
        'ingredient': i.name,
        'stock': _round(i.currentStock, 3),
        'unit': i.unit,
        'low_level': i.lowStockThreshold,
        'status': i.currentStock < 0
            ? 'negative (usage or deliveries not recorded)'
            : i.isOut
                ? 'out'
                : i.isLow
                    ? 'low'
                    : 'ok',
        'price_per_unit': i.costPerUnit == null ? null : _money(i.costPerUnit!),
        'average_daily_use_last_14_days': _round(perDay, 3),
        'estimated_days_left': perDay <= 0 || i.currentStock <= 0
            ? null
            : _round(i.currentStock / perDay, 1),
      });
    }
    list.sort((a, b) => _num(a['estimated_days_left'] ?? 1e9).compareTo(_num(b['estimated_days_left'] ?? 1e9)));
    return {
      'as_of': today.toIso8601String().substring(0, 16),
      'only_low': onlyLow,
      'ingredients': list,
      if (list.isEmpty) 'note': onlyLow ? 'Nothing is low.' : 'No ingredients are set up yet.',
    };
  }

  Future<Map<String, Object?>> orderMix(DateRange r) async {
    final db = await _db;
    Future<List<Map<String, Object?>>> split(String column) async {
      final rows = await db.rawQuery('''
        SELECT $column AS k, COUNT(*) AS n, COALESCE(SUM(grandTotal), 0) AS rev
        FROM orders WHERE dateTime >= ? AND dateTime < ? GROUP BY $column ORDER BY n DESC
      ''', r.args);
      final total = rows.fold<int>(0, (s, x) => s + _int(x['n']));
      return [
        for (final x in rows)
          {
            'name': x['k'],
            'orders': _int(x['n']),
            'revenue': _money(_num(x['rev'])),
            'share_of_orders_pct': total == 0 ? 0 : _pct(_int(x['n']) / total),
          },
      ];
    }

    return {
      'period': r.label,
      'by_order_type': await split('orderType'),
      'by_payment_method': await split('paymentMethod'),
    };
  }

  Future<Map<String, Object?>> dealPerformance(DateRange r) async {
    final db = await _db;
    final menu = {for (final m in (await db.query('menu_items')).map(MenuItem.fromRow)) m.id: m};
    final costs = await KitchenRepository.effectiveCosts();
    final deals = await KitchenRepository.allDeals();
    final sold = {
      for (final x in await db.rawQuery('''
        SELECT oi.menu_item_id AS id, SUM(oi.quantity) AS q, SUM(oi.line_total) AS rev
        FROM order_items oi JOIN orders o ON o.id = oi.order_id
        WHERE oi.item_type = 'deal' AND o.dateTime >= ? AND o.dateTime < ?
        GROUP BY oi.menu_item_id
      ''', r.args))
        x['id'] as String: (_int(x['q']), _num(x['rev'])),
    };
    final ids = {...menu.values.where((m) => m.isDeal).map((m) => m.id), ...sold.keys};
    final out = <Map<String, Object?>>[];
    for (final id in ids) {
      final m = menu[id];
      final (q, rev) = sold[id] ?? (0, 0.0);
      final parts = deals[id] ?? const [];
      final partsPrice = parts.fold<double>(0, (s, p) => s + (menu[p.menuItemId]?.price ?? 0) * p.quantity);
      final cost = costs[id];
      out.add({
        'deal_id': id,
        'name': m?.name ?? id,
        'price': m?.price,
        'contains': [for (final p in parts) '${p.quantity} x ${menu[p.menuItemId]?.name ?? p.menuItemId}'],
        'price_if_bought_separately': parts.isEmpty ? null : _money(partsPrice),
        'customer_saves': parts.isEmpty || m == null ? null : _money(partsPrice - m.price),
        'cost_now': cost == null ? null : _money(cost),
        'margin_pct_now': cost == null || m == null || m.price <= 0 ? null : _pct((m.price - cost) / m.price),
        'sold': q,
        'revenue': _money(rev),
      });
    }
    out.sort((a, b) => (b['sold'] as int).compareTo(a['sold'] as int));
    return {'period': r.label, 'deals': out};
  }

  /// Average daily use of each ingredient over the last 14 days (sales only).
  /// A newer install divides by the days it has actually been selling, so a
  /// few days of data doesn't look like a quiet fortnight.
  Future<Map<String, double>> _dailyUse() async {
    final db = await _db;
    final today = _now();
    final start = DateTime(today.year, today.month, today.day - 13);
    final since = start.toIso8601String();
    final until = DateTime(today.year, today.month, today.day + 1).toIso8601String();
    final first = (await db.rawQuery('SELECT MIN(dateTime) AS d FROM orders WHERE dateTime < ?', [until]))
        .first['d'] as String?;
    var days = 14;
    if (first != null) {
      final f = DateTime.parse(first);
      final firstDay = DateTime(f.year, f.month, f.day);
      if (firstDay.isAfter(start)) {
        days = DateTime(today.year, today.month, today.day).difference(firstDay).inDays + 1;
      }
    }
    // Dated by the order's own time where known (the ledger row's time is
    // when it was written, which differs for back-dated or imported orders).
    return {
      for (final r in await db.rawQuery('''
        SELECT id, -SUM(quantity) AS used FROM (
          -- CROSS JOIN makes SQLite start from the period's orders, and the
          -- "+" makes it find their rows by order_id. Without them it reads
          -- every sale row again for each order.
          SELECT st.inventoryId AS id, st.quantity
          FROM orders o CROSS JOIN stock_transactions st ON st.order_id = o.id
          WHERE o.dateTime >= ?1 AND o.dateTime < ?2
            AND +st.item_kind = 'ingredient' AND +st.type = 'sale'
          UNION ALL
          SELECT st.inventoryId, st.quantity FROM stock_transactions st
          WHERE st.item_kind = 'ingredient' AND st.type = 'sale'
            AND st.createdAt >= ?1 AND st.createdAt < ?2
            AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = st.order_id)
        ) GROUP BY id
      ''', [since, until]))
        r['id'] as String: _num(r['used']) / days.clamp(1, 14),
    };
  }

  Future<Map<String, Object?>> orderedTogether(DateRange r, {int limit = 10}) async {
    final model = await PairingModel.loadBetween(r.args[0] as String, r.args[1] as String);
    final db = await _db;
    final menu = {for (final m in (await db.query('menu_items')).map(MenuItem.fromRow)) m.id: m};
    final deals = await KitchenRepository.allDeals();
    // Only deals still on the menu count; a removed deal shouldn't hide a
    // good pairing.
    final activeIds = {
      for (final r in await db.query('menu_items',
          columns: ['id'], where: 'is_active = 1'))
        r['id'] as String,
    };
    final activeDeals = deals.entries.where((e) => activeIds.contains(e.key));
    bool inADeal(String a, String b) => activeDeals.any((e) {
          final ids = e.value.map((c) => c.menuItemId).toSet();
          return ids.contains(a) && ids.contains(b);
        });
    final costs = await KitchenRepository.effectiveCosts();
    final pairs = [
      for (final p in model.topPairs(limit: limit))
        {
          'first': {'item_id': p.a, 'name': menu[p.a]?.name ?? p.a, 'price': menu[p.a]?.price, 'cost': costs[p.a] == null ? null : _money(costs[p.a]!)},
          'second': {'item_id': p.b, 'name': menu[p.b]?.name ?? p.b, 'price': menu[p.b]?.price, 'cost': costs[p.b] == null ? null : _money(costs[p.b]!)},
          'orders_with_both': p.together,
          'pct_of_first_orders_with_second': _pct(p.confidenceAtoB),
          'pct_of_second_orders_with_first': _pct(p.confidenceBtoA),
          'lift': _round(p.lift, 2),
          'already_in_a_deal': inADeal(p.a, p.b),
        },
    ];
    return {
      'period': r.label,
      'orders_in_period': model.totalOrders,
      'pairs': pairs,
      'rules': 'Pairs seen together in at least ${PairingModel.minTogether} orders with lift of at least ${PairingModel.minLift}.',
      if (pairs.isEmpty) 'note': 'Not enough orders in this period to find reliable pairs.',
    };
  }

  /// Dish quantities per day for the given days: direct sales plus deal
  /// contents (using today's deal contents).
  Future<Map<String, Map<String, int>>> _dishQtyByDay(List<DateTime> days) async {
    final db = await _db;
    final deals = await KitchenRepository.allDeals();
    final out = <String, Map<String, int>>{};
    for (final d in days) {
      final r = DateRange(d, d);
      final rows = await db.rawQuery('''
        SELECT oi.menu_item_id AS id, SUM(oi.quantity) AS q
        FROM order_items oi JOIN orders o ON o.id = oi.order_id
        WHERE o.dateTime >= ? AND o.dateTime < ? GROUP BY oi.menu_item_id
      ''', r.args);
      final day = <String, int>{};
      for (final x in rows) {
        final id = x['id'] as String;
        final q = _int(x['q']);
        final parts = deals[id];
        if (parts != null && parts.isNotEmpty) {
          for (final p in parts) {
            day[p.menuItemId] = (day[p.menuItemId] ?? 0) + q * p.quantity;
          }
        } else {
          day[id] = (day[id] ?? 0) + q;
        }
      }
      out[r.label] = day;
    }
    return out;
  }

  Future<Map<String, Object?>> prepForecast(DateTime date) async {
    final db = await _db;
    // The last 4 finished days with this weekday. Today is still being sold,
    // so counting it would pull the average down.
    final n = _now();
    final today = DateTime(n.year, n.month, n.day);
    if (date.isAfter(DateTime(n.year, n.month, n.day + 60))) {
      throw ToolInputError('date must be within the next 60 days');
    }
    final past = <DateTime>[];
    for (var w = 1; past.length < 4; w++) {
      final d = DateTime(date.year, date.month, date.day - 7 * w);
      if (d.isBefore(today)) past.add(d);
    }
    final byDay = await _dishQtyByDay(past);
    final openDays = <String>[];
    for (final d in past) {
      final r = DateRange(d, d);
      final n = _int((await db.rawQuery('SELECT COUNT(*) AS n FROM orders WHERE dateTime >= ? AND dateTime < ?', r.args)).first['n']);
      if (n > 0) openDays.add(r.label);
    }
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    if (openDays.isEmpty) {
      return {
        'date': DateRange(date, date).label,
        'weekday': days[date.weekday - 1],
        'weeks_used': 0,
        'dishes': const [],
        'note': 'No sales on this weekday in the last 4 weeks, so there is nothing to base a forecast on.',
      };
    }
    final menu = {for (final m in (await db.query('menu_items', where: 'is_active = 1')).map(MenuItem.fromRow)) m.id: m};
    final ids = {for (final d in openDays) ...byDay[d]!.keys}.where(menu.containsKey);
    final recipes = await KitchenRepository.allRecipes();
    final need = <String, double>{};
    final dishes = <Map<String, Object?>>[];
    for (final id in ids) {
      final qs = [for (final d in openDays) byDay[d]![id] ?? 0];
      final avg = qs.reduce((a, b) => a + b) / qs.length;
      if (avg <= 0) continue;
      final prep = avg.ceil();
      for (final l in recipes[id] ?? const []) {
        need[l.ingredientId] = (need[l.ingredientId] ?? 0) + l.quantity * prep;
      }
      dishes.add({
        'item_id': id,
        'name': menu[id]!.name,
        'average': _round(avg, 1),
        'lowest': qs.reduce(math.min),
        'highest': qs.reduce(math.max),
        'suggested_prep': prep,
      });
    }
    dishes.sort((a, b) => _num(b['average']).compareTo(_num(a['average'])));
    final ingredients = {for (final i in await KitchenRepository.ingredients()) i.id: i};
    final needs = [
      for (final e in need.entries)
        if (ingredients[e.key] case final i?)
          {
            'ingredient': i.name,
            'needed': _round(e.value, 3),
            'unit': i.unit,
            'in_stock': _round(i.currentStock, 3),
            'short_by': e.value > i.currentStock ? _round(e.value - i.currentStock, 3) : 0,
          },
    ]..sort((a, b) => _num(b['short_by']).compareTo(_num(a['short_by'])));
    return {
      'date': DateRange(date, date).label,
      'weekday': days[date.weekday - 1],
      'based_on_days': openDays,
      'weeks_used': openDays.length,
      'dishes': dishes,
      'ingredients_for_suggested_prep': needs,
      'note': 'Average of the same weekday in past weeks; deals counted as their contents. suggested_prep rounds the average up.',
    };
  }

  Future<Map<String, Object?>> menuAnalysis(DateRange r) async {
    final db = await _db;
    final menu = (await db.query('menu_items', where: 'is_active = 1')).map(MenuItem.fromRow).toList();
    final costs = await KitchenRepository.effectiveCosts();
    final sold = {
      for (final x in await db.rawQuery('''
        SELECT oi.menu_item_id AS id, SUM(oi.quantity) AS q, SUM(oi.line_total) AS rev
        FROM order_items oi JOIN orders o ON o.id = oi.order_id
        WHERE o.dateTime >= ? AND o.dateTime < ? GROUP BY oi.menu_item_id
      ''', r.args))
        x['id'] as String: (_int(x['q']), _num(x['rev']).toDouble()),
    };
    final rows = <Map<String, Object?>>[];
    final notSold = <String>[];
    final unknownCost = <Map<String, Object?>>[];
    for (final m in menu) {
      final (q, rev) = sold[m.id] ?? (0, 0.0);
      if (q == 0) {
        notSold.add(m.name);
        continue;
      }
      final c = costs[m.id];
      final row = {
        'item_id': m.id,
        'name': m.name,
        'category': m.category,
        'quantity': q,
        'revenue': _money(rev),
        'price': m.price,
        'cost_now': c == null ? null : _money(c),
        'margin_per_unit': c == null ? null : _money(m.price - c),
        'margin_pct': c == null || m.price <= 0 ? null : _pct((m.price - c) / m.price),
      };
      (c == null ? unknownCost : rows).add(row);
    }
    if (rows.isEmpty) {
      return {
        'period': r.label,
        'groups': const {},
        'not_sold': notSold,
        'unknown_cost': unknownCost,
        'note': 'No sold items with a known cost in this period.',
      };
    }
    final totalQty = rows.fold<int>(0, (s, x) => s + (x['quantity'] as int));
    final popularAt = 0.7 * totalQty / rows.length;
    final avgMargin = rows.fold<double>(0, (s, x) => s + _num(x['margin_per_unit']) * (x['quantity'] as int)) / totalQty;
    final groups = <String, List<Map<String, Object?>>>{'stars': [], 'workhorses': [], 'puzzles': [], 'dogs': []};
    for (final x in rows) {
      final popular = (x['quantity'] as int) >= popularAt;
      final profitable = _num(x['margin_per_unit']) >= avgMargin;
      groups[popular ? (profitable ? 'stars' : 'workhorses') : (profitable ? 'puzzles' : 'dogs')]!.add(x);
    }
    for (final g in groups.values) {
      g.sort((a, b) => (b['quantity'] as int).compareTo(a['quantity'] as int));
    }
    return {
      'period': r.label,
      'popular_if_sold_at_least': _round(popularAt, 1),
      'high_margin_if_margin_per_unit_at_least': _money(avgMargin),
      'groups': groups,
      'not_sold': notSold,
      'unknown_cost': unknownCost,
      'note': 'Margins use today\'s costs. Popular = at least 70% of the average quantity per item; '
          'high margin = at least the sales-weighted average margin per unit.',
    };
  }

  Future<Map<String, Object?>> reorderList(int daysToCover) async {
    final use = await _dailyUse();
    final items = <Map<String, Object?>>[];
    double total = 0;
    var unknownPrice = false;
    for (final i in await KitchenRepository.ingredients()) {
      final perDay = use[i.id] ?? 0;
      final daysLeft = perDay > 0 ? i.currentStock / perDay : null;
      final runsOut = daysLeft != null && daysLeft < daysToCover;
      if (!i.isLow && !runsOut) continue;
      var qty = perDay * daysToCover + i.lowStockThreshold - i.currentStock;
      if (qty <= 0) continue;
      qty = i.unit == 'pcs' ? qty.ceilToDouble() : (qty * 2).ceil() / 2;
      final cost = i.costPerUnit == null ? null : qty * i.costPerUnit!;
      if (cost == null) {
        unknownPrice = true;
      } else {
        total += cost;
      }
      items.add({
        'ingredient': i.name,
        'in_stock': _round(i.currentStock, 3),
        'unit': i.unit,
        'average_daily_use': _round(perDay, 3),
        'days_left': daysLeft == null ? null : _round(math.max(0, daysLeft), 1),
        'buy': qty,
        'estimated_cost': cost == null ? null : _money(cost),
      });
    }
    items.sort((a, b) => _num(a['days_left'] ?? 1e9).compareTo(_num(b['days_left'] ?? 1e9)));
    return {
      'days_to_cover': daysToCover,
      'items': items,
      'estimated_total': _money(total),
      if (unknownPrice) 'note': 'Some items have no purchase price yet, so the total leaves them out.',
      if (items.isEmpty) 'note': 'Nothing needs buying for the next $daysToCover days at the current rate.',
      'method': 'buy = daily use x days + low level - stock, rounded up. Daily use = last 14 days of sales.',
    };
  }

  Future<Map<String, Object?>> proposeDeal(Map<String, dynamic> input) async {
    final name = _string(input, 'name');
    final price = (input['price'] as num?)?.toDouble();
    if (price == null) throw ToolInputError('price is required');
    final lines = input['items'];
    if (lines is! List) throw ToolInputError('items must be a list');
    final items = <String, int>{};
    for (final l in lines) {
      if (l is! Map || l['item_id'] is! String || l['quantity'] is! num) {
        throw ToolInputError('each item needs item_id and quantity');
      }
      items[l['item_id'] as String] = (items[l['item_id']] ?? 0) + (l['quantity'] as num).toInt();
    }
    try {
      final (s, check) = await SuggestionRepository.proposeDeal(
          name: name, price: price, items: items, reason: (input['reason'] as String?) ?? '');
      return _filed(s, check);
    } on SuggestionRejected catch (e) {
      throw ToolInputError('Not filed. ${e.problems.join(' ')}');
    }
  }

  Future<Map<String, Object?>> proposePriceChange(Map<String, dynamic> input) async {
    final id = _string(input, 'item_id');
    final price = (input['new_price'] as num?)?.toDouble();
    if (price == null) throw ToolInputError('new_price is required');
    try {
      final (s, check) = await SuggestionRepository.proposePriceChange(
          itemId: id, newPrice: price, reason: (input['reason'] as String?) ?? '');
      return _filed(s, check);
    } on SuggestionRejected catch (e) {
      throw ToolInputError('Not filed. ${e.problems.join(' ')}');
    }
  }

  Map<String, Object?> _filed(Suggestion s, SuggestionCheck check) => {
        'status': 'waiting_for_owner_approval',
        'suggestion_id': s.id,
        'title': s.title,
        'checked_by_app': check.facts,
        if (check.notes.isNotEmpty) 'warnings': check.notes,
        'note': 'Nothing has changed yet. The owner approves or rejects it under Ask > Suggestions with the admin PIN.',
      };

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  DateRange _range(Map<String, dynamic> input,
      {String start = 'start_date', String end = 'end_date'}) {
    final s = _date(input, start), e = _date(input, end);
    if (e.isBefore(s)) throw ToolInputError('$end is before $start');
    if (e.difference(s).inDays > 731) throw ToolInputError('Date range is longer than 2 years');
    return DateRange(s, e);
  }

  static DateTime _date(Map<String, dynamic> input, String key) {
    final v = input[key];
    final m = v is String ? RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v) : null;
    if (m == null) throw ToolInputError('$key must be a date like 2026-12-31');
    final d = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    if (d.month != int.parse(m[2]!) || d.day != int.parse(m[3]!)) {
      throw ToolInputError('$key is not a real date: $v');
    }
    return d;
  }

  static String _enum(Map<String, dynamic> input, String key, List<String> allowed) {
    final v = input[key];
    if (v is! String || !allowed.contains(v)) {
      throw ToolInputError('$key must be one of ${allowed.join(', ')}');
    }
    return v;
  }

  static String _string(Map<String, dynamic> input, String key) {
    final v = input[key];
    if (v is! String || v.trim().isEmpty) throw ToolInputError('$key is required');
    return v.trim();
  }

  /// Lowercases and keeps letters and digits of any script, so a search in
  /// Urdu script works as well as one in Roman Urdu or English.
  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} ]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static int _editDistance(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        cur[j] = [
          prev[j] + 1,
          cur[j - 1] + 1,
          prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        ].reduce(math.min);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  static num _num(Object? v) => v is num ? v : 0;
  static int _int(Object? v) => v is num ? v.toInt() : 0;
  static double _round(num v, int places) {
    final f = math.pow(10, places);
    return (v * f).round() / f;
  }

  static double _money(num v) => _round(v, 2);
  static double _pct(num ratio) => _round(ratio * 100, 1);
}

/// An inclusive date range, queried as `>= start AND < day after end`.
class DateRange {
  DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  DateTime get endExclusive => DateTime(end.year, end.month, end.day + 1);
  List<Object?> get args => [start.toIso8601String(), endExclusive.toIso8601String()];

  String get label {
    String f(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return start == end ? f(start) : '${f(start)} to ${f(end)}';
  }
}
