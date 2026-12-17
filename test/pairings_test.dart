import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/ai/pairings.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/providers/pairing_provider.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:quickbill/services/order_service.dart';
import 'package:quickbill/widgets/pairing_suggestions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

List<Set<String>> _baskets() => [
      // biryani + raita together 8 times; biryani alone 2 times
      for (var i = 0; i < 8; i++) {'biryani', 'raita', 'drink'},
      for (var i = 0; i < 2; i++) {'biryani', 'drink'},
      // burger + fries 6 times, burger alone 4
      for (var i = 0; i < 6; i++) {'burger', 'fries', 'drink'},
      for (var i = 0; i < 4; i++) {'burger', 'drink'},
      // the drink is in every order: no lift, never "because of" anything
      for (var i = 0; i < 5; i++) {'karahi', 'drink'},
      // a rare pair (2 orders) is not trusted
      for (var i = 0; i < 2; i++) {'karahi', 'kheer', 'drink'},
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PairingModel (plain counting)', () {
    final m = PairingModel.fromBaskets(_baskets());

    test('counts, confidence and lift', () {
      expect(m.totalOrders, 27);
      final s = m.stat('biryani', 'raita')!;
      expect(s.together, 8);
      expect(s.confidenceAtoB, closeTo(0.8, 1e-9));
      expect(s.confidenceBtoA, 1.0);
      expect(s.lift, closeTo(8 * 27 / (10 * 8), 1e-9));
      expect(m.stat('biryani', 'burger'), isNull);
    });

    test('suggests the strong partner, not the item in every order', () {
      final s = m.suggestFor({'biryani'});
      expect(s.map((e) => e.itemId), ['raita']);
      expect(s.first.becauseOf, 'biryani');
      expect(m.suggestFor({'burger'}).map((e) => e.itemId), ['fries']);
    });

    test('drops items already in the cart, unsellable items and rare pairs', () {
      expect(m.suggestFor({'biryani', 'raita'}), isEmpty);
      expect(m.suggestFor({'biryani'}, isSellable: (id) => id != 'raita'), isEmpty);
      expect(m.suggestFor({'karahi'}), isEmpty, reason: 'kheer seen with karahi only twice');
      expect(m.suggestFor({}), isEmpty);
      expect(PairingModel.empty.suggestFor({'biryani'}), isEmpty);
    });

    test('topPairs lists trusted pairs, most common first', () {
      final top = m.topPairs();
      expect(top.map((p) => {p.a, p.b}).toList(), [
        {'biryani', 'raita'},
        {'burger', 'fries'},
      ]);
    });
  });

  group('with the database', () {
    setUpAll(useFreshTestDatabase);
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.instance.resetForTesting();
      final menu = {for (final m in await MenuRepository.activeItems()) m.id: m};
      // Biryani single (5) with Raita (8) in 4 of 5 orders; Zinger (1) alone.
      var n = 0;
      Future<void> order(List<String> ids) async {
        final items = [for (final id in ids) CartItem(menuItem: menu[id]!)];
        final total = items.fold<double>(0, (s, i) => s + i.lineTotal);
        await OrderService.placeOrder(Receipt(
          id: 'P${n++}', dateTime: DateTime.now().subtract(Duration(hours: n)), tableNumber: 'N/A',
          items: items, subtotal: total, taxRate: 0, taxAmount: 0, serviceChargeRate: 0,
          serviceChargeAmount: 0, discountAmount: 0, grandTotal: total, paymentMethod: 'Cash',
        ));
      }

      for (var i = 0; i < 4; i++) {
        await order(['5', '8']);
      }
      await order(['5']);
      for (var i = 0; i < 5; i++) {
        await order(['1']);
      }
    });

    test('load() reads recent order lines', () async {
      final m = await PairingModel.load();
      expect(m.totalOrders, 10);
      expect(m.suggestFor({'5'}).single.itemId, '8');
    });

    testWidgets('the cart shows a chip and one tap adds the item', (tester) async {
      late MenuProvider menu;
      late PairingProvider pairs;
      await tester.runAsync(() async {
        menu = MenuProvider();
        await menu.ready;
        pairs = PairingProvider(autoLoad: false);
        await pairs.refresh();
      });
      final cart = CartProvider();
      cart.addItem(menu.byId('5')!);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: cart),
          ChangeNotifierProvider.value(value: menu),
          ChangeNotifierProvider.value(value: pairs),
        ],
        child: const MaterialApp(home: Scaffold(body: PairingSuggestions())),
      ));
      expect(find.text('Often ordered with'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pair_8')));
      await tester.pump();
      expect(cart.items.map((i) => i.menuItem.id), ['5', '8']);
      expect(find.byKey(const Key('pairingSuggestions')), findsNothing);
    });
  });
}
