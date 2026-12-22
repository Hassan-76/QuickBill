import 'package:flutter/foundation.dart';
import '../ai/restaurant_tools.dart';

enum ReportLanguage { english, romanUrdu, urdu }

/// The day's closing summary for the owner, built entirely by code from the
/// same tools the assistant uses (so the numbers always agree). Works
/// offline; no AI involved. Contains no customer details, so it is safe to
/// share on WhatsApp.
class ClosingReport {
  ClosingReport._(this.day, this.isToday, this.summary, this.lastWeek, this.mix, this.top, this.low);

  final DateTime day;
  final bool isToday;
  final Map<String, Object?> summary;
  final Map<String, Object?> lastWeek;
  final Map<String, Object?> mix;
  final Map<String, Object?> top;
  final Map<String, Object?> low;

  /// Stock is a live count, so a report for an earlier day labels it
  /// "now" rather than pretending it was the count on that day.
  static Future<ClosingReport> build(DateTime day, {RestaurantTools? tools, DateTime? today}) async {
    final t = tools ?? RestaurantTools(now: () => DateTime(day.year, day.month, day.day, 23, 59));
    final d = DateTime(day.year, day.month, day.day);
    final r = DateRange(d, d);
    final prev = DateTime(d.year, d.month, d.day - 7);
    final now = today ?? DateTime.now();
    return ClosingReport._(
      d,
      d == DateTime(now.year, now.month, now.day),
      await t.salesSummary(r),
      await t.salesSummary(DateRange(prev, prev)),
      await t.orderMix(r),
      await t.topItems(r, metric: 'quantity', lowest: false, limit: 5),
      await t.stockStatus(onlyLow: true),
    );
  }

  int get orders => summary['orders'] as int;

  /// Renders the report as plain text for WhatsApp (*bold* markers).
  String render(ReportLanguage lang, {required String currency, String? restaurant}) {
    final text = _render(lang, currency: currency, restaurant: restaurant);
    return lang == ReportLanguage.urdu ? markLtrLines(text) : text;
  }

  /// In right-to-left Urdu text, a line with no Urdu letters (the date,
  /// "- Cash: Rs. 530 (1)", "1. Chicken Biryani x1") gets its parts
  /// reordered ("Dec 2026 17"). An invisible left-to-right mark at the
  /// start keeps such a line in reading order, in the app and in WhatsApp.
  @visibleForTesting
  static String markLtrLines(String text) {
    // Arabic, Arabic Supplement, and the Arabic presentation forms that
    // some keyboards and fonts produce for Urdu.
    final urduLetter =
        RegExp(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFC]');
    return text
        .split('\n')
        .map((line) => line.trim().isEmpty || urduLetter.hasMatch(line) ? line : '\u200E$line')
        .join('\n');
  }

  String _render(ReportLanguage lang, {required String currency, String? restaurant}) {
    final l = _labels[lang]!;
    final cur = currency.trim().isEmpty ? 'Rs.' : currency.trim();
    String money(Object? v) => '$cur ${_group((v as num? ?? 0).round())}';
    final b = StringBuffer();
    final date = '${day.day} ${_months[day.month - 1]} ${day.year}';
    b.writeln('*${restaurant == null || restaurant.isEmpty ? '' : '$restaurant - '}${l[isToday ? 'title' : 'titlePast']}*');
    b.writeln(date);
    b.writeln();
    if (orders == 0) {
      b.writeln(l['none']);
      return b.toString().trimRight();
    }
    b.writeln('${l['revenue']}: *${money(summary['revenue'])}*');
    b.writeln('${l['orders']}: $orders  |  ${l['avg']}: ${money(summary['average_order_value'])}');
    final prevRev = (lastWeek['revenue'] as num?) ?? 0;
    if (prevRev > 0) {
      final change = ((summary['revenue'] as num) - prevRev) / prevRev * 100;
      final sign = change >= 0 ? '+' : '';
      b.writeln('${l['vsLastWeek']}: $sign${change.toStringAsFixed(1)}% (${money(prevRev)})');
    }
    if (((summary['discounts_given'] as num?) ?? 0) > 0) {
      b.writeln('${l['discounts']}: ${money(summary['discounts_given'])}');
    }
    if (summary['gross_profit_on_costed_items'] != null) {
      b.writeln('${l['profit']}: ${money(summary['gross_profit_on_costed_items'])} '
          '(${summary['gross_margin_pct_on_costed_items']}%)');
    }
    b.writeln();
    b.writeln('*${l['payments']}*');
    for (final p in (mix['by_payment_method'] as List).cast<Map>()) {
      b.writeln('- ${p['name']}: ${money(p['revenue'])} (${p['orders']})');
    }
    b.writeln('*${l['types']}*');
    for (final p in (mix['by_order_type'] as List).cast<Map>()) {
      b.writeln('- ${p['name']}: ${p['orders']} (${money(p['revenue'])})');
    }
    final items = (top['items'] as List).cast<Map>().where((i) => (i['quantity'] as int) > 0).toList();
    if (items.isNotEmpty) {
      b.writeln();
      b.writeln('*${l['top']}*');
      for (var i = 0; i < items.length; i++) {
        b.writeln('${i + 1}. ${items[i]['name']} x${items[i]['quantity']}');
      }
    }
    final lowItems = (low['ingredients'] as List).cast<Map>();
    if (lowItems.isNotEmpty) {
      b.writeln();
      b.writeln('*${l[isToday ? 'low' : 'lowNow']}*');
      for (final i in lowItems.take(8)) {
        final stock = i['stock'] as num;
        b.writeln('- ${i['ingredient']}: ${stock == stock.roundToDouble() ? stock.toInt() : stock} ${i['unit']}');
      }
    }
    return b.toString().trimRight();
  }

  static String _group(int v) {
    final s = v.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return v < 0 ? '-$s' : s;
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static const _labels = {
    ReportLanguage.english: {
      'title': 'Daily closing',
      'titlePast': 'Daily closing',
      'none': 'No orders on this day.',
      'revenue': 'Sales',
      'orders': 'Orders',
      'avg': 'Average bill',
      'vsLastWeek': 'vs same day last week',
      'discounts': 'Discounts',
      'profit': 'Gross profit (items with known cost)',
      'payments': 'Payments',
      'types': 'Order types',
      'top': 'Top items',
      'low': 'Running low',
      'lowNow': 'Running low now',
    },
    ReportLanguage.romanUrdu: {
      'title': 'Aaj ka hisaab',
      'titlePast': 'Is din ka hisaab',
      'none': 'Is din koi order nahi hua.',
      'revenue': 'Kul sale',
      'orders': 'Orders',
      'avg': 'Average bill',
      'vsLastWeek': 'Pichle hafte isi din se',
      'discounts': 'Discount diya',
      'profit': 'Munafa (jin items ki cost maloom hai)',
      'payments': 'Payment',
      'types': 'Order ki qisam',
      'top': 'Sab se zyada bikne wale',
      'low': 'Kam stock',
      'lowNow': 'Abhi kam stock',
    },
    ReportLanguage.urdu: {
      'title': 'آج کا حساب',
      'titlePast': 'اس دن کا حساب',
      'none': 'اس دن کوئی آرڈر نہیں ہوا۔',
      'revenue': 'کل سیل',
      'orders': 'آرڈرز',
      'avg': 'اوسط بل',
      'vsLastWeek': 'پچھلے ہفتے اسی دن سے',
      'discounts': 'ڈسکاؤنٹ',
      'profit': 'منافع (جن آئٹمز کی لاگت معلوم ہے)',
      'payments': 'ادائیگی',
      'types': 'آرڈر کی قسم',
      'top': 'سب سے زیادہ بکنے والے',
      'low': 'کم اسٹاک',
      'lowNow': 'اس وقت کم اسٹاک',
    },
  };
}
