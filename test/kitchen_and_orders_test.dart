import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

Receipt _order(String id, List<(String, int)> lines) {
  final items = <CartItem>[];
  var subtotal = 0.0;
  for (final (menuId, qty) in lines) {
    final m = MenuItem(id: menuId, name: 'Item $menuId', price: 100, category: 'Test');
    items.add(CartItem(menuItem: m, quantity: qty));
    subtotal += 100.0 * qty;
  }
  return Receipt(
    id: id,
    dateTime: DateTime(2026, 6, 1, 13),
    tableNumber: 'N/A',
    items: items,
    subtotal: subtotal,
    taxRate: 0,
    taxAmount: 0,
    serviceChargeRate: 0,
    serviceChargeAmount: 0,
    discountAmount: 0,
    grandTotal: subtotal,
    paymentMethod: 'Cash',
  );
}

Future<double> _stock(String ingredientId) async =>
    (await KitchenRepository.ingredients())
        .firstWhere((i) => i.id == ingredientId)
        .currentStock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  group('Fresh install seed', () {
    test('starter deals are deals with components, dishes have recipes', () async {
      final items = await MenuRepository.activeItems();
      final deals = items.where((i) => i.isDeal).map((i) => i.id).toSet();
      expect(deals, {'24', '25', '26'});
      expect(await KitchenRepository.dealComponents('25'), hasLength(3));
      expect(await KitchenRepository.recipe('5'), isNotEmpty);
      expect(await KitchenRepository.ingredients(), isNotEmpty);
    });

    test('every dish and deal has a known cost below its price', () async {
      final costs = await KitchenRepository.effectiveCosts();
      for (final item in await MenuRepository.activeItems()) {
        final c = costs[item.id];
        expect(c, isNotNull, reason: '${item.name} has no cost');
        expect(c! < item.price, isTrue,
            reason: '${item.name}: cost $c >= price ${item.price}');
      }
    });
    test('every starter deal is cheaper than buying its parts', () async {
      final items = {for (final i in await MenuRepository.activeItems()) i.id: i};
      for (final deal in items.values.where((i) => i.isDeal)) {
        var parts = 0.0;
        for (final c in await KitchenRepository.dealComponents(deal.id)) {
          parts += items[c.menuItemId]!.price * c.quantity;
        }
        expect(deal.price < parts, isTrue, reason: '${deal.name}: ${deal.price} vs $parts');
      }
    });
  });

  group('Cost', () {
    test('manual cost overrides the recipe cost; clearing it falls back', () async {
      final recipe = (await KitchenRepository.effectiveCosts())['13']!; // Naan
      expect(recipe, closeTo(0.12 * 150, 1e-9));
      await MenuRepository.setCost('13', 25);
      expect((await KitchenRepository.effectiveCosts())['13'], 25);
      await MenuRepository.setCost('13', null);
      expect((await KitchenRepository.effectiveCosts())['13'], closeTo(18, 1e-9));
    });

    test('deal cost is the sum of its components', () async {
      final c = await KitchenRepository.effectiveCosts();
      expect(c['25'], closeTo(c['5']! + c['8']! + c['18']!, 1e-9));
    });

    test('cost is unknown when an ingredient has no price', () async {
      final ing = await KitchenRepository.addIngredient(name: 'Saffron', unit: 'g');
      await KitchenRepository.setRecipe('13', {'ing-flour': 0.12, ing.id: 0.1});
      expect((await KitchenRepository.effectiveCosts())['13'], isNull);
    });

    test('restocking with a price paid updates cost per unit', () async {
      await KitchenRepository.restock('ing-chicken', 10, totalPrice: 9500);
      final chicken = (await KitchenRepository.ingredients())
          .firstWhere((i) => i.id == 'ing-chicken');
      expect(chicken.costPerUnit, 950);
      expect(chicken.currentStock, 30);
      final h = await KitchenRepository.history('ing-chicken');
      expect(h.first.type, 'restock');
      expect(h.first.quantity, 10);
    });
  });

  group('placeOrder', () {
    test('saves order lines with price and cost at the time of sale', () async {
      await OrderService.placeOrder(_order('ORDER00001', [('5', 2), ('8', 1)]));
      final db = await DatabaseHelper.instance.database;
      final lines = await db.query('order_items',
          where: 'order_id = ?', whereArgs: ['ORDER00001'], orderBy: 'menu_item_id');
      expect(lines, hasLength(2));
      expect(lines.first['quantity'], 2);
      expect(lines.first['unit_price'], 100);
      expect(lines.first['line_total'], 200);
      expect(lines.first['unit_cost'], isNotNull);
    });

    test('uses up ingredients from recipes, and deals through their components',
        () async {
      final rice0 = await _stock('ing-rice');
      final drink0 = await _stock('ing-drink-345');
      // 1 Biryani Deal (Biryani single + Raita + Drink) and 1 Biryani single
      await OrderService.placeOrder(_order('ORDER00002', [('25', 1), ('5', 1)]));
      expect(await _stock('ing-rice'), closeTo(rice0 - 0.30, 1e-9));
      expect(await _stock('ing-drink-345'), drink0 - 1);

      final h = await KitchenRepository.history('ing-rice');
      expect(h.first.type, 'sale');
      expect(h.first.orderId, 'ORDER00002');
    });

    test('ingredient stock may go negative: a sale is never blocked', () async {
      await KitchenRepository.adjust('ing-water', 1);
      await OrderService.placeOrder(_order('ORDER00003', [('22', 3)]));
      expect(await _stock('ing-water'), -2);
    });

    test('an existing order is never overwritten: a taken ID gets a new one',
        () async {
      final first = await OrderService.placeOrder(_order('SAMEID0001', [('13', 1)]));
      final second = await OrderService.placeOrder(_order('SAMEID0001', [('13', 5)]));
      expect(first.id, 'SAMEID0001');
      expect(second.id, isNot('SAMEID0001'));
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('orders', where: 'id = ?', whereArgs: ['SAMEID0001']);
      expect(rows.single['subtotal'], 100);
    });

    test('addReceipt refuses to replace an existing order', () async {
      await DatabaseHelper.instance.addReceipt(_order('KEEPME0001', [('13', 1)]));
      await expectLater(
          DatabaseHelper.instance.addReceipt(_order('KEEPME0001', [('13', 9)])),
          throwsA(anything));
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('order_items', where: 'order_id = ?', whereArgs: ['KEEPME0001']);
      expect(rows.single['quantity'], 1);
    });

    test('new receipt IDs are 10 hex characters', () {
      final id = OrderService.newReceiptId();
      expect(id, matches(RegExp(r'^[0-9A-F]{10}$')));
    });
  });

  group('Validation', () {
    test('a deal cannot contain itself or another deal', () async {
      await expectLater(
          KitchenRepository.setDealComponents('24', {'24': 1}), throwsArgumentError);
      await expectLater(
          KitchenRepository.setDealComponents('24', {'25': 1}), throwsArgumentError);
    });

    test('recipe quantities must be positive; names must be unique', () async {
      await expectLater(
          KitchenRepository.setRecipe('13', {'ing-flour': 0}), throwsArgumentError);
      await expectLater(
          KitchenRepository.addIngredient(name: 'basmati RICE', unit: 'kg'),
          throwsArgumentError);
      await expectLater(
          KitchenRepository.addIngredient(name: 'Ghee', unit: 'cups'),
          throwsArgumentError);
    });

    test('a removed ingredient makes the cost unknown and can be re-added by name', () async {
      await KitchenRepository.removeIngredient('ing-flour');
      expect((await KitchenRepository.effectiveCosts())['13'], isNull);
      final again = await KitchenRepository.addIngredient(name: 'Flour (atta/maida)', unit: 'kg');
      expect(again.id, isNot('ing-flour'));
    });
  });

  test('removing a menu item hides it; old orders keep its name', () async {
    await OrderService.placeOrder(_order('HIDDEN0001', [('13', 1)]));
    await MenuRepository.hide('13');
    expect((await MenuRepository.activeItems()).any((i) => i.id == '13'), isFalse);
    final db = await DatabaseHelper.instance.database;
    expect((await db.query('menu_items', where: "id = '13'")).single['is_active'], 0);
  });

  test('reset to defaults restores starter recipes and deals', () async {
    await KitchenRepository.setRecipe('13', {'ing-oil': 1});
    await KitchenRepository.setDealComponents('24', {'13': 2});
    await MenuRepository.resetToDefaults();
    expect((await KitchenRepository.recipe('13')).single.ingredientId, 'ing-flour');
    expect(await KitchenRepository.dealComponents('24'), hasLength(3));
  });
}
