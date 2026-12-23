import 'dart:convert';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/menu_item.dart';
import '../services/database_helper.dart';
import '../services/kitchen_repository.dart';

/// Changes the AI may propose (ADR-010). The AI only files them; nothing
/// changes until the owner approves with the admin PIN, and every proposal
/// is checked by code twice: when filed and again at approval.
class SuggestionType {
  static const newDeal = 'new_deal';
  static const priceChange = 'price_change';
}

class SuggestionStatus {
  static const pending = 'pending';
  static const approved = 'approved';
  static const rejected = 'rejected';

  /// Approved by the owner but refused by the code check (data changed).
  static const failed = 'failed';
}

class Suggestion {
  Suggestion({
    required this.id,
    required this.type,
    required this.title,
    required this.details,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.decidedAt,
    this.resultNote,
  });

  final String id;
  final String type;
  final String title;
  final Map<String, dynamic> details;
  final String reason;
  final String status;
  final DateTime createdAt;
  final DateTime? decidedAt;
  final String? resultNote;

  bool get isPending => status == SuggestionStatus.pending;

  factory Suggestion.fromRow(Map<String, Object?> r) => Suggestion(
        id: r['id'] as String,
        type: r['type'] as String,
        title: r['title'] as String,
        details: jsonDecode(r['details_json'] as String) as Map<String, dynamic>,
        reason: r['reason'] as String,
        status: r['status'] as String,
        createdAt: DateTime.parse(r['created_at'] as String),
        decidedAt: r['decided_at'] == null ? null : DateTime.parse(r['decided_at'] as String),
        resultNote: r['result_note'] as String?,
      );
}

/// Result of the code check. [problems] block the change; [notes] are shown
/// to the owner but don't block it (e.g. unknown cost, thin margin).
class SuggestionCheck {
  SuggestionCheck(this.problems, this.notes, this.facts);
  final List<String> problems;
  final List<String> notes;

  /// Figures computed by code for the approval card (parts price, cost...).
  final Map<String, Object?> facts;

  bool get ok => problems.isEmpty;
}

/// Thrown when a proposal fails the code check at filing time; the message
/// goes back to the AI as an error tool result.
class SuggestionRejected implements Exception {
  SuggestionRejected(this.problems);
  final List<String> problems;
  @override
  String toString() => problems.join(' ');
}

class SuggestionRepository {
  static const double maxDealDiscount = 0.40;
  static const double maxPriceChange = 0.30;
  static const double thinMargin = 0.20;
  static const int maxPending = 20;

  static Future<Database> get _db => DatabaseHelper.instance.database;

  // ---------------------------------------------------------------------------
  // Filing (called by the AI's propose_* tools)
  // ---------------------------------------------------------------------------

  static Future<(Suggestion, SuggestionCheck)> proposeDeal({
    required String name,
    required double price,
    required Map<String, int> items,
    required String reason,
  }) async {
    price = _paisa(price);
    final details = {'name': name.trim(), 'price': price, 'items': items};
    final check = await _checkDeal(details);
    if (!check.ok) throw SuggestionRejected(check.problems);
    final s = await _insert(SuggestionType.newDeal,
        'New deal: ${name.trim()} at ${_fmt(price)}', {...details, 'facts_at_proposal': check.facts}, reason);
    return (s, check);
  }

  static Future<(Suggestion, SuggestionCheck)> proposePriceChange({
    required String itemId,
    required double newPrice,
    required String reason,
  }) async {
    newPrice = _paisa(newPrice);
    final item = await _menuItem(itemId);
    if (item == null) throw SuggestionRejected(['No menu item with id $itemId.']);
    final details = {'item_id': itemId, 'old_price': item.price, 'new_price': newPrice};
    final waiting = (await list(status: SuggestionStatus.pending)).any((s) =>
        s.type == SuggestionType.priceChange && s.details['item_id'] == itemId);
    if (waiting) {
      throw SuggestionRejected(['A price change for ${item.name} is already '
          'waiting. The owner must approve or reject it first.']);
    }
    final check = await _checkPrice(details);
    if (!check.ok) throw SuggestionRejected(check.problems);
    final s = await _insert(SuggestionType.priceChange,
        'Price: ${item.name} ${_fmt(item.price)} -> ${_fmt(newPrice)}', details, reason);
    return (s, check);
  }

  static Future<Suggestion> _insert(
      String type, String title, Map<String, dynamic> details, String reason) async {
    final db = await _db;
    if (await pendingCount() >= maxPending) {
      throw SuggestionRejected(['$maxPending suggestions are already waiting. Ask the owner to review them first.']);
    }
    final now = DateTime.now();
    final r = reason.trim();
    final s = Suggestion(
      id: 'sg-${now.microsecondsSinceEpoch}',
      type: type,
      title: title,
      details: details,
      reason: r.length > 500 ? '${r.substring(0, 500)}…' : r,
      status: SuggestionStatus.pending,
      createdAt: now,
    );
    await db.insert('ai_suggestions', {
      'id': s.id,
      'type': type,
      'title': title,
      'details_json': jsonEncode(details),
      'reason': s.reason,
      'status': s.status,
      'created_at': now.toIso8601String(),
    });
    return s;
  }

  // ---------------------------------------------------------------------------
  // Reading and deciding (the owner)
  // ---------------------------------------------------------------------------

  static Future<List<Suggestion>> list({String? status}) async {
    final db = await _db;
    final rows = await db.query('ai_suggestions',
        where: status == null ? null : 'status = ?',
        whereArgs: status == null ? null : [status],
        orderBy: 'created_at DESC');
    return rows.map(Suggestion.fromRow).toList();
  }

  static Future<int> pendingCount() async {
    final db = await _db;
    final r = await db.rawQuery(
        "SELECT COUNT(*) AS n FROM ai_suggestions WHERE status = 'pending'");
    return (r.first['n'] as int?) ?? 0;
  }

  /// Re-checks [s] against today's data (for the approval card).
  static Future<SuggestionCheck> check(Suggestion s) => switch (s.type) {
        SuggestionType.newDeal => _checkDeal(s.details, selfId: s.id),
        SuggestionType.priceChange => _checkPrice(s.details),
        _ => Future.value(SuggestionCheck(['Unknown suggestion type ${s.type}.'], const [], const {})),
      };

  /// Applies [id]. Call only after the owner entered the admin PIN.
  /// Re-checks first; if the check fails the suggestion is marked failed and
  /// nothing changes.
  static Future<SuggestionCheck> approve(String id, {DateTime? now}) async {
    final db = await _db;
    final s = await _get(id);
    if (s == null) return SuggestionCheck(['Suggestion not found.'], const [], const {});
    if (!s.isPending) return SuggestionCheck(['This suggestion was already ${s.status}.'], const [], const {});
    final check = await SuggestionRepository.check(s);
    final at = (now ?? DateTime.now()).toIso8601String();
    if (!check.ok) {
      await db.update('ai_suggestions',
          {'status': SuggestionStatus.failed, 'decided_at': at, 'result_note': check.problems.join(' ')},
          where: 'id = ? AND status = ?', whereArgs: [id, SuggestionStatus.pending]);
      return check;
    }
    await db.transaction((txn) async {
      final claimed = await txn.update('ai_suggestions', {'status': SuggestionStatus.approved, 'decided_at': at},
          where: 'id = ? AND status = ?', whereArgs: [id, SuggestionStatus.pending]);
      if (claimed != 1) throw StateError('Suggestion $id is no longer pending');
      final note = switch (s.type) {
        SuggestionType.newDeal => await _applyDeal(txn, s.details, at),
        _ => await _applyPrice(txn, s.details, at),
      };
      await txn.update('ai_suggestions', {'result_note': note}, where: 'id = ?', whereArgs: [id]);
    });
    return check;
  }

  static Future<void> reject(String id, {DateTime? now}) async {
    final db = await _db;
    await db.update(
        'ai_suggestions',
        {'status': SuggestionStatus.rejected, 'decided_at': (now ?? DateTime.now()).toIso8601String()},
        where: 'id = ? AND status = ?',
        whereArgs: [id, SuggestionStatus.pending]);
  }

  // ---------------------------------------------------------------------------
  // Code checks
  // ---------------------------------------------------------------------------

  static Future<SuggestionCheck> _checkDeal(Map<String, dynamic> d, {String? selfId}) async {
    final problems = <String>[];
    final notes = <String>[];
    final name = (d['name'] as String? ?? '').trim();
    final price = (d['price'] as num?)?.toDouble() ?? double.nan;
    final items = (d['items'] as Map?)?.map((k, v) => MapEntry(k as String, (v as num).toInt())) ?? {};

    if (name.length < 3 || name.length > 60) problems.add('The deal name must be 3 to 60 characters.');
    if (!price.isFinite || price <= 0 || price > 1000000) problems.add('The deal price must be a positive amount.');
    if (items.length < 2) problems.add('A deal needs at least 2 different menu items.');
    if (items.length > 8) problems.add('A deal can have at most 8 different items.');

    final db = await _db;
    final active = {
      for (final m in (await db.query('menu_items', where: 'is_active = 1')).map(MenuItem.fromRow)) m.id: m,
    };
    if (active.values.any((m) => m.name.toLowerCase() == name.toLowerCase())) {
      problems.add('A menu item called "$name" already exists.');
    }
    final pendingSame = await db.query('ai_suggestions',
        where: "status = 'pending' AND type = ? AND id != ?", whereArgs: [SuggestionType.newDeal, selfId ?? '']);
    if (pendingSame.any((r) =>
        ((jsonDecode(r['details_json'] as String) as Map)['name'] as String).toLowerCase() == name.toLowerCase())) {
      problems.add('A deal called "$name" is already waiting for approval.');
    }

    final costs = await KitchenRepository.effectiveCosts();
    double parts = 0;
    double cost = 0;
    final unknownCost = <String>[];
    final contents = <String>[];
    items.forEach((id, qty) {
      final m = active[id];
      if (m == null) {
        problems.add('Item $id is not on the menu.');
        return;
      }
      if (m.isDeal) problems.add('${m.name} is itself a deal; deals can\'t contain deals.');
      if (qty < 1 || qty > 20) problems.add('Quantity for ${m.name} must be 1 to 20.');
      parts += m.price * qty;
      contents.add('$qty x ${m.name}');
      final c = costs[id];
      if (c == null) {
        unknownCost.add(m.name);
      } else {
        cost += c * qty;
      }
    });

    final facts = <String, Object?>{
      'contents': contents,
      'price_if_bought_separately': _round(parts),
      'customer_saves': _round(parts - price),
      'cost': unknownCost.isEmpty ? _round(cost) : null,
      'margin_pct': unknownCost.isEmpty && price > 0 ? _round((price - cost) / price * 100) : null,
    };
    if (problems.isEmpty) {
      if (price >= parts) {
        problems.add('The deal (${_fmt(price)}) must cost less than its contents bought separately (${_fmt(parts)}).');
      } else if (price < parts * (1 - maxDealDiscount)) {
        problems.add('The deal is more than ${(maxDealDiscount * 100).round()}% below its contents (${_fmt(parts)}); set a deal that deep yourself in Manage Menu.');
      }
      if (unknownCost.isEmpty && price <= cost) {
        problems.add('The deal price ${_fmt(price)} is at or below its cost ${_fmt(cost)}.');
      } else if (unknownCost.isEmpty && (price - cost) / price < thinMargin) {
        notes.add('Thin margin: ${facts['margin_pct']}% after ingredient cost.');
      }
      if (unknownCost.isNotEmpty) notes.add('Cost unknown for ${unknownCost.join(', ')}, so the margin can\'t be checked.');
    }
    return SuggestionCheck(problems, notes, facts);
  }

  static Future<SuggestionCheck> _checkPrice(Map<String, dynamic> d) async {
    final problems = <String>[];
    final notes = <String>[];
    final id = d['item_id'] as String? ?? '';
    final oldPrice = (d['old_price'] as num?)?.toDouble();
    final newPrice = (d['new_price'] as num?)?.toDouble() ?? double.nan;
    final item = await _menuItem(id);
    if (item == null) {
      return SuggestionCheck(['Menu item $id is no longer on the menu.'], notes, const {});
    }
    if (!newPrice.isFinite || newPrice <= 0 || newPrice > 1000000) problems.add('The new price must be a positive amount.');
    if (oldPrice != null && (item.price - oldPrice).abs() > 0.001) {
      problems.add('${item.name} now costs ${_fmt(item.price)}, not ${_fmt(oldPrice)} as when this was suggested.');
    }
    if (newPrice.isFinite && (newPrice - item.price).abs() < 0.005) problems.add('That is already the price.');
    final change = item.price > 0 ? (newPrice - item.price) / item.price : 0.0;
    if (change.abs() > maxPriceChange) {
      problems.add('A change of more than ${(maxPriceChange * 100).round()}% must be made by the owner in Manage Menu.');
    }
    final cost = (await KitchenRepository.effectiveCosts())[id];
    if (cost != null && newPrice <= cost) {
      problems.add('The new price ${_fmt(newPrice)} is at or below the cost ${_fmt(cost)}.');
    } else if (cost != null && newPrice.isFinite && (newPrice - cost) / newPrice < thinMargin) {
      notes.add('Thin margin at the new price: ${_round((newPrice - cost) / newPrice * 100)}%.');
    }
    if (cost == null) notes.add('Cost unknown, so the margin can\'t be checked.');
    return SuggestionCheck(problems, notes, {
      'item': item.name,
      'current_price': item.price,
      'new_price': newPrice,
      'change_pct': _round(change * 100),
      'cost': cost == null ? null : _round(cost),
      'margin_pct_now': cost == null || item.price <= 0 ? null : _round((item.price - cost) / item.price * 100),
      'margin_pct_new': cost == null || !newPrice.isFinite || newPrice <= 0 ? null : _round((newPrice - cost) / newPrice * 100),
    });
  }

  // ---------------------------------------------------------------------------
  // Applying (inside one transaction)
  // ---------------------------------------------------------------------------

  static Future<String> _applyDeal(Transaction txn, Map<String, dynamic> d, String at) async {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final maxOrder = (await txn.rawQuery('SELECT COALESCE(MAX(sort_order), 0) AS n FROM menu_items')).first['n'] as int;
    await txn.insert('categories', {'name': 'Deals', 'sort_order': 999}, conflictAlgorithm: ConflictAlgorithm.ignore);
    await txn.insert('menu_items', {
      'id': id,
      'name': (d['name'] as String).trim(),
      'price': (d['price'] as num).toDouble(),
      'cost': null,
      'category': 'Deals',
      'item_type': MenuItemType.deal,
      'is_active': 1,
      'sort_order': maxOrder + 1,
      'created_at': at,
      'updated_at': at,
    });
    for (final e in (d['items'] as Map).entries) {
      await txn.insert('deal_items', {'deal_id': id, 'menu_item_id': e.key as String, 'quantity': (e.value as num).toInt()});
    }
    return 'Added to the menu under Deals (item $id).';
  }

  static Future<String> _applyPrice(Transaction txn, Map<String, dynamic> d, String at) async {
    final n = await txn.update('menu_items', {'price': (d['new_price'] as num).toDouble(), 'updated_at': at},
        where: 'id = ? AND is_active = 1', whereArgs: [d['item_id']]);
    if (n != 1) throw StateError('Menu item ${d['item_id']} not found');
    return 'Price updated.';
  }

  // ---------------------------------------------------------------------------

  static Future<Suggestion?> _get(String id) async {
    final rows = await (await _db).query('ai_suggestions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Suggestion.fromRow(rows.first);
  }

  static Future<MenuItem?> _menuItem(String id) async {
    final rows = await (await _db).query('menu_items', where: 'id = ? AND is_active = 1', whereArgs: [id]);
    return rows.isEmpty ? null : MenuItem.fromRow(rows.first);
  }

  static double _round(num v) => (v * 100).round() / 100;

  /// A proposed price to 2 decimals, so the amount shown is the one applied.
  static double _paisa(double v) => v.isFinite ? _round(v) : v;

  static String _fmt(num v) => formatAmount(v);

  /// Thousands separators, and decimals only when there are any. No currency
  /// symbol, because that is a display setting
  /// (SettingsProvider.currencySymbol).
  static String formatAmount(num v) {
    if (!v.isFinite) return 'an invalid amount';
    final parts = v.toStringAsFixed(2).split('.');
    final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return parts[1] == '00' ? whole : '$whole.${parts[1]}';
  }
}
