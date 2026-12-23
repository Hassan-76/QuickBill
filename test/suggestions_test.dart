import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/ai/suggestions.dart';
import 'package:quickbill/providers/inventory_provider.dart';
import 'package:quickbill/providers/kitchen_provider.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/suggestions_screen.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/kitchen_repository.dart';
import 'package:quickbill/services/menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

Future<Suggestion> _dealOk() async => (await SuggestionRepository.proposeDeal(
      name: 'Biryani Raita Combo',
      price: 499,
      items: {'5': 1, '8': 1},
      reason: 'Raita is in 60% of biryani orders.',
    )).$1;

Future<void> _expectRejected(Future<Object?> f, String text) async {
  try {
    await f;
    fail('expected SuggestionRejected');
  } on SuggestionRejected catch (e) {
    expect(e.problems.join(' '), contains(text));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  group('filing a deal: code checks', () {
    test('a sound deal is filed as pending with figures computed by code', () async {
      final (s, check) = await SuggestionRepository.proposeDeal(
          name: 'Biryani Raita Combo', price: 499, items: {'5': 1, '8': 1}, reason: 'r');
      expect(s.status, SuggestionStatus.pending);
      expect(check.facts['price_if_bought_separately'], 530);
      expect(check.facts['customer_saves'], 31);
      expect(check.facts['cost'], isNotNull);
      expect(await SuggestionRepository.pendingCount(), 1);
      // Nothing changed on the menu
      expect((await MenuRepository.activeItems()).any((m) => m.name == 'Biryani Raita Combo'), isFalse);
    });

    test('refused: not cheaper than its contents', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'Same Price', price: 530, items: {'5': 1, '8': 1}, reason: ''), 'less than'));
    test('refused: more than 40% off', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'Too Cheap', price: 300, items: {'5': 1, '8': 1}, reason: ''), '40%'));
    test('refused: fewer than 2 items', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'Solo', price: 400, items: {'5': 2}, reason: ''), 'at least 2'));
    test('refused: a deal inside a deal', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'Mega', price: 900, items: {'24': 1, '8': 1}, reason: ''), 'itself a deal'));
    test('refused: unknown item', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'Ghost', price: 400, items: {'5': 1, 'x': 1}, reason: ''), 'not on the menu'));
    test('refused: name already on the menu', () =>
        _expectRejected(SuggestionRepository.proposeDeal(name: 'raita', price: 400, items: {'5': 1, '8': 1}, reason: ''), 'already exists'));
    test('refused: the same deal already waiting', () async {
      await _dealOk();
      await _expectRejected(_dealOk(), 'already waiting');
    });
    test('refused: at or below cost', () async {
      await MenuRepository.setCost('1', 600);
      await MenuRepository.setCost('18', 100);
      await _expectRejected(
          SuggestionRepository.proposeDeal(name: 'Loss Maker', price: 690, items: {'1': 1, '18': 1}, reason: ''), 'below its cost');
    });
    test('refused: too many waiting', () async {
      for (final m in (await MenuRepository.activeItems()).take(SuggestionRepository.maxPending)) {
        await SuggestionRepository.proposePriceChange(itemId: m.id, newPrice: m.price * 1.1, reason: '');
      }
      await _expectRejected(_dealOk(), 'already waiting');
    });
  });

  group('approving', () {
    test('applies the deal in one go and records it', () async {
      final s = await _dealOk();
      final result = await SuggestionRepository.approve(s.id);
      expect(result.ok, isTrue);
      final deal = (await MenuRepository.activeItems()).singleWhere((m) => m.name == 'Biryani Raita Combo');
      expect(deal.isDeal, isTrue);
      expect(deal.price, 499);
      expect(deal.category, 'Deals');
      expect({for (final c in await KitchenRepository.dealComponents(deal.id)) c.menuItemId: c.quantity}, {'5': 1, '8': 1});
      final after = (await SuggestionRepository.list()).single;
      expect(after.status, SuggestionStatus.approved);
      expect(after.resultNote, contains('Deals'));
      // Approving twice does nothing
      expect((await SuggestionRepository.approve(s.id)).ok, isFalse);
      expect((await MenuRepository.activeItems()).where((m) => m.name == 'Biryani Raita Combo'), hasLength(1));
    });

    test('price change applies; stale or large changes are refused', () async {
      final (s, _) = await SuggestionRepository.proposePriceChange(itemId: '13', newPrice: 60, reason: 'r');
      expect(s.title, contains('50 -> 60'));
      expect((await SuggestionRepository.approve(s.id)).ok, isTrue);
      expect((await MenuRepository.activeItems()).firstWhere((m) => m.id == '13').price, 60);

      await _expectRejected(SuggestionRepository.proposePriceChange(itemId: '13', newPrice: 100, reason: ''), '30%');
      await _expectRejected(SuggestionRepository.proposePriceChange(itemId: '13', newPrice: 60, reason: ''), 'already the price');
    });

    test('if the owner changed the price meanwhile, approval fails and nothing changes', () async {
      final (s, _) = await SuggestionRepository.proposePriceChange(itemId: '1', newPrice: 700, reason: '');
      final zinger = (await MenuRepository.activeItems()).firstWhere((m) => m.id == '1');
      await MenuRepository.update(zinger.copyWith(price: 680));
      final result = await SuggestionRepository.approve(s.id);
      expect(result.ok, isFalse);
      expect(result.problems.single, contains('now costs 680'));
      expect((await MenuRepository.activeItems()).firstWhere((m) => m.id == '1').price, 680);
      expect((await SuggestionRepository.list()).single.status, SuggestionStatus.failed);
    });

    test('reject marks it and changes nothing', () async {
      final s = await _dealOk();
      await SuggestionRepository.reject(s.id);
      expect((await SuggestionRepository.list()).single.status, SuggestionStatus.rejected);
      expect((await MenuRepository.activeItems()).any((m) => m.name == 'Biryani Raita Combo'), isFalse);
    });
  });

  group('the AI tools only file', () {
    final tools = RestaurantTools();
    test('propose_deal returns waiting status and app-computed figures', () async {
      final r = await tools.run('propose_deal', {
        'name': 'Zinger Fries Combo',
        'price': 849,
        'items': [
          {'item_id': '1', 'quantity': 1},
          {'item_id': '15', 'quantity': 1},
        ],
        'reason': 'Fries in 55% of zinger orders',
      });
      expect(r['status'], 'waiting_for_owner_approval');
      expect((r['checked_by_app'] as Map)['price_if_bought_separately'], 900);
      expect((await MenuRepository.activeItems()).any((m) => m.name == 'Zinger Fries Combo'), isFalse);
    });

    test('a bad proposal comes back as an error the AI can read', () async {
      await expectLater(
        tools.run('propose_price_change', {'item_id': '13', 'new_price': 500, 'reason': ''}),
        throwsA(isA<ToolInputError>().having((e) => e.message, 'message', startsWith('Not filed.'))),
      );
      expect(await SuggestionRepository.pendingCount(), 0);
    });
  });

  testWidgets('Suggestions screen: approve needs the PIN, then the deal is on the menu', (tester) async {
    late MenuProvider menu;
    late Suggestion s;
    var pinAsked = 0;
    var pinOk = false;
    await tester.runAsync(() async {
      menu = MenuProvider();
      await menu.ready;
      s = await _dealOk();
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: menu),
        ChangeNotifierProvider(create: (_) => KitchenProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: MaterialApp(
        home: SuggestionsScreen(confirmPin: (_) async {
          pinAsked++;
          return pinOk;
        }),
      ),
    ));
    // Real database work runs outside the fake clock, so wait until the
    // screen shows what we expect (up to 10 s) instead of a fixed time.
    Future<void> settleUntil(bool Function() done) => tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 10));
          while (!done() && DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.pump();
        });
    await settleUntil(() =>
        find.text(s.title).evaluate().isNotEmpty &&
        find.text('Checked by the app').evaluate().isNotEmpty);
    expect(find.text(s.title), findsOneWidget);
    expect(find.text('Checked by the app'), findsOneWidget);

    // Wrong / cancelled PIN: nothing happens
    await tester.runAsync(() => tester.tap(find.byKey(Key('approve_${s.id}'))));
    await settleUntil(() => pinAsked == 1);
    expect(pinAsked, 1);
    expect(await tester.runAsync(SuggestionRepository.pendingCount), 1);

    pinOk = true;
    await tester.runAsync(() => tester.tap(find.byKey(Key('approve_${s.id}'))));
    await settleUntil(() =>
        pinAsked == 2 &&
        find.byKey(Key('history_${s.id}'), skipOffstage: false).evaluate().isNotEmpty &&
        menu.items.any((m) => m.name == 'Biryani Raita Combo'));
    expect(pinAsked, 2);
    expect(menu.items.any((m) => m.name == 'Biryani Raita Combo'), isTrue);
    expect(find.byKey(Key('history_${s.id}'), skipOffstage: false), findsOneWidget);
    expect(find.byKey(Key('suggestion_${s.id}')), findsNothing);
  });
}
