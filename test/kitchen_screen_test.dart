import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/providers/kitchen_provider.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/kitchen_screen.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  Future<Widget> app(WidgetTester tester, Widget child) async {
    late MenuProvider menu;
    late KitchenProvider kitchen;
    late SettingsProvider settings;
    await tester.runAsync(() async {
      menu = MenuProvider();
      kitchen = KitchenProvider();
      settings = SettingsProvider();
      await menu.ready;
      await kitchen.ready;
    });
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: menu),
        ChangeNotifierProvider.value(value: kitchen),
        ChangeNotifierProvider.value(value: settings),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  testWidgets('Ingredients tab lists starter ingredients with stock',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await app(tester, const IngredientsTab()));
    await tester.pump();
    expect(find.text('Basmati rice'), findsOneWidget);
    expect(find.text('25 kg'), findsOneWidget);
    expect(find.byKey(const Key('addIngredient')), findsOneWidget);
  });

  testWidgets('Recipes tab shows price, cost and margin per item',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await app(tester, const RecipesTab()));
    await tester.pump();
    // Naan: price 50, recipe 0.12 kg flour x Rs 150 = Rs 18 -> 64% margin
    final naan = find.byKey(const Key('cost_13'));
    expect(naan, findsOneWidget);
    expect(find.descendant(of: naan, matching: find.text('64%')), findsOneWidget);
    expect(find.byKey(const Key('cost_25')), findsOneWidget); // a deal
  });

  test('fmtQty trims trailing zeros', () {
    expect(fmtQty(2), '2');
    expect(fmtQty(0.15), '0.15');
    expect(fmtQty(1.2500), '1.25');
  });
}
