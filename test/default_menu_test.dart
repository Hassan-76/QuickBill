import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/data/default_menu.dart';
import 'package:quickbill/providers/menu_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Default menu has unique ids, positive prices and restaurant categories',
      () {
    final ids = kDefaultMenuItems.map((m) => m['id']).toList();
    expect(ids.toSet().length, ids.length, reason: 'ids must be unique');
    for (final m in kDefaultMenuItems) {
      expect((m['price'] as num) > 0, isTrue, reason: '${m['name']}');
      expect((m['name'] as String).trim(), isNotEmpty);
    }
    final categories = kDefaultMenuItems.map((m) => m['category']).toSet();
    expect(categories, containsAll(<String>[
      'Burgers', 'Biryani & Rice', 'Karahi & BBQ', 'Rolls & Sides', 'Drinks', 'Deals',
    ]));
  });

  test('Fresh install loads the restaurant starter menu', () async {
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));
    expect(provider.items.length, kDefaultMenuItems.length);
    expect(provider.items.any((i) => i.name == 'Chicken Biryani (Full)'), isTrue);
  });

  test('An old (v2, perfume) catalog is replaced by the restaurant menu',
      () async {
    SharedPreferences.setMockInitialValues({
      'catalog_version': 2,
      'custom_menu_items':
          '[{"id":"1","name":"Royal Oud (100ml)","price":6500.0,"category":"Men\'s Perfumes"}]',
    });
    final provider = MenuProvider();
    await Future.delayed(const Duration(milliseconds: 100));
    expect(provider.items.any((i) => i.name.contains('Oud')), isFalse);
    expect(provider.categories, contains('Burgers'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('catalog_version'), 3);
  });
}
