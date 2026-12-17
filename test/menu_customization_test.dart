import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:quickbill/services/database_helper.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('MenuProvider loads default items and categories', () async {
    final provider = MenuProvider();
    // Allow async _loadMenu to finish
    await Future.delayed(const Duration(milliseconds: 100));

    expect(provider.items.isNotEmpty, isTrue);
    expect(provider.categories.contains("Men's Perfumes"), isTrue);
    expect(provider.categories.contains("Women's Perfumes"), isTrue);
  });

  test('MenuProvider can add a new product and category', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    final initialCount = provider.items.length;
    final item = await provider.addItem(
      name: 'Special Biryani',
      price: 15.50,
      category: 'Chef Specials',
    );

    expect(provider.items.length, initialCount + 1);
    expect(item.name, 'Special Biryani');
    expect(item.price, 15.50);
    expect(item.category, 'Chef Specials');
    expect(provider.categories.contains('Chef Specials'), isTrue);

    final specials = provider.itemsByCategory('Chef Specials');
    expect(specials.length, 1);
    expect(specials.first.name, 'Special Biryani');
  });

  test('MenuProvider can update an existing product', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    final firstItem = provider.items.first;
    final updated = await provider.updateItem(
      id: firstItem.id,
      name: 'Updated Royal Oud',
      price: 6999.00,
      category: "Men's Perfumes",
    );

    expect(updated, isTrue);
    expect(provider.items.first.name, 'Updated Royal Oud');
    expect(provider.items.first.price, 6999.00);
  });

  test('MenuProvider can remove a product', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    final initialCount = provider.items.length;
    final firstItem = provider.items.first;

    final removed = await provider.removeItem(firstItem.id);
    expect(removed, isTrue);
    expect(provider.items.length, initialCount - 1);
    expect(provider.items.any((i) => i.id == firstItem.id), isFalse);
  });

  test('MenuProvider can delete a category and its items', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    expect(provider.categories.contains("Men's Perfumes"), isTrue);
    final menCount = provider.itemsByCategory("Men's Perfumes").length;
    expect(menCount > 0, isTrue);

    await provider.deleteCategory("Men's Perfumes");
    expect(provider.categories.contains("Men's Perfumes"), isFalse);
    expect(provider.itemsByCategory("Men's Perfumes"), isEmpty);
  });

  test('MenuProvider can reset to defaults', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    await provider.addItem(
      name: 'Temporary Item',
      price: 99.0,
      category: 'Temporary',
    );
    expect(provider.categories.contains('Temporary'), isTrue);

    await provider.resetToDefaults();
    expect(provider.categories.contains('Temporary'), isFalse);
    expect(provider.items.any((i) => i.name == 'Temporary Item'), isFalse);
  });

  test('New products are tracked by default, even with no initial stock',
      () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    final noStock = await provider.addItem(
        name: 'No Stock Yet', price: 10, category: 'Tracking');
    final withStock = await provider.addItem(
        name: 'Stocked', price: 10, category: 'Tracking', initialStock: 7);

    final inv0 = await DatabaseHelper.instance.getInventory(noStock.id);
    expect(inv0!['trackStock'], 1);
    expect(inv0['currentStock'], 0);

    final inv7 = await DatabaseHelper.instance.getInventory(withStock.id);
    expect(inv7!['trackStock'], 1);
    expect(inv7['currentStock'], 7);
  });

  test('Negative initial stock is stored as zero', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));

    final item = await provider.addItem(
        name: 'Negative', price: 10, category: 'Tracking', initialStock: -5);
    final inv = await DatabaseHelper.instance.getInventory(item.id);
    expect(inv!['currentStock'], 0);
    expect(await DatabaseHelper.instance.getStockTransactions(item.id), isEmpty);
  });
}
