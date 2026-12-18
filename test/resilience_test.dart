// Checkout, stock, PIN, receipt QR, profit and assistant behaviour.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quickbill/ai/assistant.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/inventory_item.dart';
import 'package:quickbill/models/kitchen.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/receipt_provider.dart';
import 'package:quickbill/reports/closing_report.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:quickbill/services/pin_service.dart';
import 'package:quickbill/services/stock_policy.dart';
import 'package:quickbill/widgets/receipt_pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Receipt _receipt(String id, DateTime at, List<CartItem> items, {double discount = 0}) {
  final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
  return Receipt(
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
    paymentMethod: 'Cash',
    orderType: 'Takeaway',
    customerName: '',
    customerContact: '',
  );
}

InventoryItem _inv(String id, String name, int stock, {bool tracked = true}) => InventoryItem(
      id: 'inv-$id',
      menuItemId: id,
      itemName: name,
      category: 'X',
      price: 100,
      currentStock: stock,
      trackStock: tracked,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  group('PIN', () {
    test('PBKDF2-HMAC-SHA256 matches the published test vectors', () {
      final p = utf8.encode('password'), s = utf8.encode('salt');
      expect(_hex(PinService.pbkdf2Sha256(p, s, 1)),
          '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
      expect(_hex(PinService.pbkdf2Sha256(p, s, 2)),
          'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    });

    test('a new PIN is stored salted, never as a bare SHA-256', () async {
      await PinService().setPin('1234');
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString('admin_pin_hash')!;
      expect(stored, startsWith('pbkdf2:'));
      expect(stored, isNot(contains(sha256.convert(utf8.encode('1234')).toString())));
      // Same PIN, new salt: a different hash.
      await PinService().setPin('1234');
      expect(prefs.getString('admin_pin_hash'), isNot(stored));
    });

    test('an old SHA-256 PIN still works and is upgraded on first use', () async {
      SharedPreferences.setMockInitialValues({
        'admin_pin_hash': sha256.convert(utf8.encode('1234')).toString(),
        'admin_pin_length': 4,
      });
      final pin = PinService();
      expect(await pin.verifyPin('9999'), isFalse);
      expect(await pin.verifyPin('1234'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('admin_pin_hash'), startsWith('pbkdf2:'));
      expect(await pin.verifyPin('1234'), isTrue);
      expect(await pin.verifyPin('4321'), isFalse);
    });

    test('lockout doubles with each wrong try after the fifth, up to an hour', () {
      expect(PinService.lockoutFor(4), Duration.zero);
      expect(PinService.lockoutFor(5), const Duration(seconds: 30));
      expect(PinService.lockoutFor(6), const Duration(seconds: 60));
      expect(PinService.lockoutFor(7), const Duration(seconds: 120));
      expect(PinService.lockoutFor(12), const Duration(hours: 1));
      expect(PinService.lockoutFor(50), const Duration(hours: 1));
    });

    test('a wrong try after a lockout ends locks for longer', () async {
      final pin = PinService();
      await pin.setPin('4321');
      for (var i = 0; i < 5; i++) {
        await pin.verifyPin('0000');
      }
      final prefs = await SharedPreferences.getInstance();
      // Pretend the 30 s lockout has passed.
      await prefs.setString('pin_lockout_time',
          DateTime.now().subtract(const Duration(seconds: 1)).toIso8601String());
      expect(await pin.verifyPin('0000'), isFalse);
      expect(await pin.getRemainingLockoutSeconds(), greaterThan(30));
    });
  });

  group('stock warnings', () {
    final zinger = MenuItem(id: 'z', name: 'Zinger Burger', price: 650, category: 'Burgers');
    final drink = MenuItem(id: 'd', name: 'Drink', price: 120, category: 'Drinks');
    final deal = MenuItem(
        id: 'deal', name: 'Burger Deal', price: 899, category: 'Deals', itemType: MenuItemType.deal);
    List<DealComponent> parts(String id) => id == 'deal'
        ? const [
            DealComponent(dealId: 'deal', menuItemId: 'z', quantity: 1),
            DealComponent(dealId: 'deal', menuItemId: 'd', quantity: 1),
          ]
        : const [];

    test('a deal is checked through its contents, added to loose items', () {
      final stock = {'z': _inv('z', 'Zinger Burger', 2), 'd': _inv('d', 'Drink', 10)};
      final items = [CartItem(menuItem: deal, quantity: 2), CartItem(menuItem: zinger, quantity: 1)];
      // 2 deals + 1 loose = 3 Zingers needed, only 2 in stock.
      expect(stockShortfalls(items, (id) => stock[id], dealParts: parts),
          ['Zinger Burger (2 in stock)']);
      // Without deal contents the old behaviour holds (the loose line alone fits).
      expect(stockShortfalls(items, (id) => stock[id]), isEmpty);
    });

    test('an untracked deal component never warns', () {
      final stock = {'z': _inv('z', 'Zinger Burger', 0, tracked: false), 'd': _inv('d', 'Drink', 0)};
      expect(
          stockShortfalls([CartItem(menuItem: deal, quantity: 1), CartItem(menuItem: drink, quantity: 1)],
              (id) => stock[id],
              dealParts: parts),
          ['Drink (0 in stock)']);
    });
  });

  group('receipt QR code', () {
    test('a short receipt keeps the full text', () {
      final r = _receipt('ab12cd34', DateTime(2026, 12, 17, 13),
          [CartItem(menuItem: MenuItem(id: '1', name: 'Tea', price: 100, category: 'D'), quantity: 1)]);
      expect(receiptQrPayload(r, 'Rs. '), generateReceiptQrData(r, 'Rs. '));
    });

    test('a long receipt falls back to a short summary that fits', () {
      final items = [
        for (var i = 0; i < 60; i++)
          CartItem(
              menuItem: MenuItem(
                  id: '$i', name: 'Very long special dish name number $i', price: 999, category: 'D'),
              quantity: 2),
      ];
      final r = _receipt('ff00ee11', DateTime(2026, 12, 17, 13), items);
      expect(utf8.encode(generateReceiptQrData(r, 'Rs. ')).length, greaterThan(kMaxReceiptQrBytes));
      final qr = receiptQrPayload(r, 'Rs. ');
      expect(utf8.encode(qr).length, lessThanOrEqualTo(kMaxReceiptQrBytes));
      expect(qr, contains('ff00ee11'));
      expect(qr, contains('GRAND TOTAL: Rs. ${r.grandTotal.toStringAsFixed(2)}'));
      expect(qr, contains('Items: 120'));
    });

    test('the PDF builds for a very long receipt with the QR code on', () async {
      final items = [
        for (var i = 0; i < 80; i++)
          CartItem(
              menuItem: MenuItem(id: '$i', name: 'Dish $i with a long name', price: 500, category: 'D'),
              quantity: 1),
      ];
      final doc = await buildReceiptPdf(_receipt('aa11bb22', DateTime(2026, 12, 17), items), 80, 'Rs. ');
      expect((await doc.save()).length, greaterThan(0));
    });
  });

  group('closing report', () {
    test('lines in other Arabic-script blocks count as Urdu', () {
      final out = ClosingReport.markLtrLines('\uFEFB\nTotal: 100\n\u0750');
      expect(out.split('\n'), ['\uFEFB', '\u200ETotal: 100', '\u0750']);
    });
  });

  group('database', () {
    Future<CartItem> line(String id, int q) async {
      final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
      return CartItem(menuItem: menu[id]!, quantity: q);
    }

    test('gross profit is after discounts', () async {
      // Same order twice on different days; the second has Rs 100 off.
      await OrderService.placeOrder(
          _receipt('P1', DateTime(2026, 12, 1, 13), [await line('1', 3), await line('18', 2)]));
      await OrderService.placeOrder(_receipt(
          'P2', DateTime(2026, 12, 2, 13), [await line('1', 3), await line('18', 2)],
          discount: 100));
      final tools = RestaurantTools(now: () => DateTime(2026, 12, 10));
      final full = await tools.run('sales_summary', {'start_date': '2026-12-01', 'end_date': '2026-12-01'});
      final disc = await tools.run('sales_summary', {'start_date': '2026-12-02', 'end_date': '2026-12-02'});
      final p1 = full['gross_profit_on_costed_items'] as num;
      final p2 = disc['gross_profit_on_costed_items'] as num;
      expect(p2, closeTo(p1 - 100, 0.01));
      // Profit never exceeds what customers paid.
      expect(p2, lessThan(disc['revenue'] as num));
    });

    test('waste subtracts from the stock as it is now, not as the screen saw it', () async {
      final ing = (await KitchenRepository.ingredients()).first;
      final seen = ing.currentStock; // what the Kitchen screen loaded
      await KitchenRepository.restock(ing.id, 5); // changes behind the screen
      await KitchenRepository.recordWaste(ing.id, 2);
      final now = (await KitchenRepository.ingredients()).firstWhere((i) => i.id == ing.id);
      expect(now.currentStock, closeTo(seen + 5 - 2, 1e-9));
      final last = (await KitchenRepository.history(ing.id)).first;
      expect(last.type, 'waste');
      expect(last.quantity, closeTo(-2, 1e-9));
      expect(() => KitchenRepository.recordWaste(ing.id, 0), throwsArgumentError);
    });

    test('addStock adds to the stored count and logs the change', () async {
      final db = DatabaseHelper.instance;
      await db.initInventoryForItem('1', initialStock: 10);
      await db.updateStock('1', 7, 'sale', 'sold 3'); // a sale the screen hasn't seen
      await db.addStock('1', 4, 'restock', 'Restocked +4');
      final inv = await db.getInventory('1');
      expect(inv!['currentStock'], 11);
      final rows = await (await db.database).query('stock_transactions',
          where: 'menuItemId = ? AND type = ?', whereArgs: ['1', 'restock'], orderBy: 'createdAt DESC');
      expect(rows.first['quantity'], 4);
      expect(rows.first['previousStock'], 7);
      expect(rows.first['newStock'], 11);
    });

    test('a removed deal no longer hides a pairing', () async {
      // Zinger (1) and Drink (18) are both in the starter Burger Deal (24).
      for (var i = 0; i < 6; i++) {
        await OrderService.placeOrder(_receipt('Z$i', DateTime(2026, 12, 1 + i, 13),
            [await line('1', 1), await line('18', 1)]));
        await OrderService.placeOrder(
            _receipt('B$i', DateTime(2026, 12, 1 + i, 14), [await line('5', 1)]));
      }
      final tools = RestaurantTools(now: () => DateTime(2026, 12, 10));
      Future<Map> pair() async {
        final r = await tools.run('ordered_together', {'start_date': '2026-12-01', 'end_date': '2026-12-09'});
        return (r['pairs'] as List).cast<Map>().firstWhere((p) =>
            {(p['first'] as Map)['item_id'], (p['second'] as Map)['item_id']}.containsAll(['1', '18']));
      }

      expect((await pair())['already_in_a_deal'], isTrue);
      await MenuRepository.hide('24');
      expect((await pair())['already_in_a_deal'], isFalse);
    });

    test('a menu search in Urdu script is not rejected as empty', () async {
      final tools = RestaurantTools(now: () => DateTime(2026, 12, 10));
      final r = await tools.run('find_menu_items', {'query': 'بریانی'});
      expect(r, isA<Map>());
    });

    test('a saved order is reported as saved even if the history refresh fails', () async {
      final now = DateTime.now();
      // An unreadable row from earlier today makes loading today's history throw.
      await OrderService.placeOrder(_receipt('OLD1', now, [await line('1', 1)]));
      final db = await DatabaseHelper.instance.database;
      await db.rawUpdate("UPDATE orders SET subtotal = 'not a number' WHERE id = 'OLD1'");

      final provider = ReceiptProvider();
      final saved = await provider.placeOrder(_receipt('NEW1', now, [await line('1', 2)]));
      expect(saved.id, 'NEW1');
      final rows = await db.query('orders', where: 'id = ?', whereArgs: ['NEW1']);
      expect(rows, hasLength(1), reason: 'the order was committed once');
    });
  });

  group('assistant', () {
    Map<String, dynamic> reply(String text) => {
          'content': [
            {'type': 'text', 'text': text}
          ],
          'stop_reason': 'end_turn',
          'model': 'claude-opus-5-5',
          'usage': {'input_tokens': 1, 'output_tokens': 1},
          'cost_usd': 0,
        };

    late List<Map<String, dynamic>> sent;
    Assistant make(List<(int, Map<String, dynamic>)> replies,
        {int maxHistoryBytes = 200 * 1024, DateTime Function()? now}) {
      sent = [];
      var i = 0;
      return Assistant(
        client: AiClient(
            baseUrl: 'https://ai.test',
            httpClient: MockClient((req) async {
              sent.add(jsonDecode(req.body) as Map<String, dynamic>);
              final (status, body) = replies[i++];
              return http.Response(jsonEncode(body), status,
                  headers: {'content-type': 'application/json'});
            })),
        tools: RestaurantTools(now: () => DateTime(2026, 12, 17, 21)),
        licenseString: () async => 'LIC.SIG',
        context: () => AssistantContext(
            now: now?.call() ?? DateTime(2026, 12, 17, 21, 5), currency: 'Rs. '),
        maxHistoryBytes: maxHistoryBytes,
      );
    }

    test('a too-large conversation restarts with just the new question', () async {
      final a = make([
        (200, reply('One')),
        (413, {'error': {'code': 'too_large', 'message': 'Request too large'}}),
        (200, reply('Two')),
      ]);
      await a.ask('First?');
      final r = await a.ask('Second?');
      expect(r.isError, isFalse);
      expect(r.text, 'Two');
      expect((sent[2]['messages'] as List), hasLength(1));
      // And the conversation carries on normally afterwards.
      expect(a.historyLength, 2);
    });

    test('a too-large error on a fresh conversation is reported, not looped', () async {
      final a = make([
        (413, {'error': {'code': 'too_large', 'message': 'Request too large'}}),
      ]);
      final r = await a.ask('Huge?');
      expect(r.isError, isTrue);
      expect(sent, hasLength(1));
    });

    test('history over the byte limit starts a new conversation', () async {
      final a = make([(200, reply('x' * 400)), (200, reply('Two'))], maxHistoryBytes: 200);
      await a.ask('First?');
      await a.ask('Second?');
      expect((sent[1]['messages'] as List), hasLength(1));
    });

    test('"today" moves on after midnight within a conversation', () async {
      var clock = DateTime(2026, 12, 17, 23, 58);
      final a = make([(200, reply('One')), (200, reply('Two'))], now: () => clock);
      await a.ask('First?');
      clock = DateTime(2026, 12, 18, 0, 2);
      await a.ask('Second?');
      expect((sent[0]['context'] as Map)['today'], '2026-12-17');
      expect((sent[1]['context'] as Map)['today'], '2026-12-18');
      expect((sent[1]['messages'] as List), hasLength(3), reason: 'history kept');
    });
  });
}
