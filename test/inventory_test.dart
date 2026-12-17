import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/models/inventory_item.dart';
import 'package:quickbill/models/stock_transaction.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:quickbill/services/stock_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('InventoryItem Model Tests', () {
    test('Calculates isLowStock and isOutOfStock correctly when tracked', () {
      final normalItem = InventoryItem(
        id: 'inv-1',
        menuItemId: 'm-1',
        itemName: 'Zinger Burger',
        category: 'Burgers',
        price: 650.0,
        currentStock: 15,
        lowStockThreshold: 5,
        trackStock: true,
      );
      expect(normalItem.isLowStock, isFalse);
      expect(normalItem.isOutOfStock, isFalse);

      final lowItem = InventoryItem(
        id: 'inv-2',
        menuItemId: 'm-2',
        itemName: 'Mint Margarita',
        category: 'Drinks',
        price: 350.0,
        currentStock: 4,
        lowStockThreshold: 5,
        trackStock: true,
      );
      expect(lowItem.isLowStock, isTrue);
      expect(lowItem.isOutOfStock, isFalse);

      final outItem = InventoryItem(
        id: 'inv-3',
        menuItemId: 'm-3',
        itemName: 'Tobacco Vanille (100ml)',
        category: 'Unisex Fragrances',
        price: 7500.0,
        currentStock: 0,
        lowStockThreshold: 5,
        trackStock: true,
      );
      expect(outItem.isLowStock, isTrue);
      expect(outItem.isOutOfStock, isTrue);
    });

    test('Untracked items never report low stock or out of stock', () {
      final untrackedItem = InventoryItem(
        id: 'inv-4',
        menuItemId: 'm-4',
        itemName: 'Pure White Musk Attar (12ml)',
        category: 'Attars & Oils',
        price: 2200.0,
        currentStock: 0,
        lowStockThreshold: 5,
        trackStock: false,
      );
      expect(untrackedItem.isLowStock, isFalse);
      expect(untrackedItem.isOutOfStock, isFalse);
    });

    test('toJson and fromJson serialize and deserialize correctly', () {
      final item = InventoryItem(
        id: 'inv-100',
        menuItemId: 'm-100',
        itemName: 'Citrus Sparkle Mist (250ml)',
        category: 'Body Mists & Sprays',
        price: 2800.0,
        currentStock: 12,
        lowStockThreshold: 4,
        lastRestockedAt: DateTime(2026, 10, 14, 12, 0),
        trackStock: true,
      );

      final json = item.toJson();
      expect(json['id'], 'inv-100');
      expect(json['menuItemId'], 'm-100');
      expect(json['currentStock'], 12);
      expect(json['lowStockThreshold'], 4);
      expect(json['trackStock'], 1);

      final deserialized = InventoryItem.fromJson(json);
      expect(deserialized.id, item.id);
      expect(deserialized.menuItemId, item.menuItemId);
      expect(deserialized.itemName, item.itemName);
      expect(deserialized.currentStock, item.currentStock);
      expect(deserialized.trackStock, item.trackStock);
    });
  });

  group('StockTransaction Model Tests', () {
    test('toJson and fromJson correctly preserve transaction fields', () {
      final now = DateTime(2026, 10, 14, 1, 30);
      final tx = StockTransaction(
        id: 'tx-1',
        inventoryId: 'inv-1',
        menuItemId: 'm-1',
        type: 'restock',
        quantity: 10,
        previousStock: 5,
        newStock: 15,
        note: 'Supplier Batch 12',
        createdAt: now,
      );

      final json = tx.toJson();
      expect(json['id'], 'tx-1');
      expect(json['type'], 'restock');
      expect(json['quantity'], 10);
      expect(json['previousStock'], 5);
      expect(json['newStock'], 15);
      expect(json['note'], 'Supplier Batch 12');

      final deserialized = StockTransaction.fromJson(json);
      expect(deserialized.id, tx.id);
      expect(deserialized.type, 'restock');
      expect(deserialized.quantity, 10);
      expect(deserialized.newStock, 15);
      expect(deserialized.note, 'Supplier Batch 12');
    });
  });

  group('DatabaseHelper Inventory Operations', () {
    test('initInventoryForItem creates inventory row and logs restock if initialStock > 0', () async {
      final dbHelper = DatabaseHelper.instance;
      final testItemId = 'test-menu-item-init-${DateTime.now().microsecondsSinceEpoch}';

      await dbHelper.initInventoryForItem(
        testItemId,
        initialStock: 25,
        lowStockThreshold: 5,
        trackStock: true,
      );

      final inv = await dbHelper.getInventory(testItemId);
      expect(inv, isNotNull);
      expect(inv!['menuItemId'], testItemId);
      expect(inv['currentStock'], 25);
      expect(inv['trackStock'], 1);
      expect(inv['lowStockThreshold'], 5);

      final transactions = await dbHelper.getStockTransactions(testItemId);
      expect(transactions.isNotEmpty, isTrue);
      expect(transactions.first['type'], 'restock');
      expect(transactions.first['quantity'], 25);
      expect(transactions.first['newStock'], 25);

      await dbHelper.deleteInventoryForItem(testItemId);
    });

    test('updateStock adjusts stock level and records audit trail', () async {
      final dbHelper = DatabaseHelper.instance;
      final testItemId = 'test-menu-item-update-${DateTime.now().microsecondsSinceEpoch}';

      await dbHelper.initInventoryForItem(
        testItemId,
        initialStock: 10,
        trackStock: true,
      );

      // Adjust stock
      await dbHelper.updateStock(testItemId, 18, 'restock', 'Batch restock');
      var inv = await dbHelper.getInventory(testItemId);
      expect(inv!['currentStock'], 18);

      // Sale deduction
      await dbHelper.updateStock(testItemId, 15, 'sale', 'Order sale');
      inv = await dbHelper.getInventory(testItemId);
      expect(inv!['currentStock'], 15);

      final transactions = await dbHelper.getStockTransactions(testItemId);
      expect(transactions.length, greaterThanOrEqualTo(2));
      expect(transactions.first['type'], 'sale');
      expect(transactions.first['quantity'], -3);
      expect(transactions.first['previousStock'], 18);
      expect(transactions.first['newStock'], 15);

      await dbHelper.deleteInventoryForItem(testItemId);
    });

    test('deductStockForSale only deducts for tracked items', () async {
      final dbHelper = DatabaseHelper.instance;
      final ts = DateTime.now().microsecondsSinceEpoch;
      final trackedId = 'tracked-item-$ts';
      final untrackedId = 'untracked-item-$ts';

      await dbHelper.initInventoryForItem(trackedId, initialStock: 20, trackStock: true);
      await dbHelper.initInventoryForItem(untrackedId, initialStock: 20, trackStock: false);

      final cartItems = [
        CartItem(
          menuItem: MenuItem(id: trackedId, name: 'Tracked Item', price: 1000, category: 'General'),
          quantity: 3,
        ),
        CartItem(
          menuItem: MenuItem(id: untrackedId, name: 'Untracked Item', price: 1000, category: 'General'),
          quantity: 5,
        ),
      ];

      await dbHelper.deductStockForSale(cartItems);

      final trackedInv = await dbHelper.getInventory(trackedId);
      final untrackedInv = await dbHelper.getInventory(untrackedId);

      expect(trackedInv!['currentStock'], 17); // 20 - 3
      expect(untrackedInv!['currentStock'], 20); // untracked: unchanged

      await dbHelper.deleteInventoryForItem(trackedId);
      await dbHelper.deleteInventoryForItem(untrackedId);
    });

    test('setGlobalLowStockThreshold updates threshold for all inventory items', () async {
      final dbHelper = DatabaseHelper.instance;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final itemA = 'item-a-$ts';
      final itemB = 'item-b-$ts';

      await dbHelper.initInventoryForItem(itemA, lowStockThreshold: 5);
      await dbHelper.initInventoryForItem(itemB, lowStockThreshold: 5);

      await dbHelper.setGlobalLowStockThreshold(8);

      final invA = await dbHelper.getInventory(itemA);
      final invB = await dbHelper.getInventory(itemB);

      expect(invA!['lowStockThreshold'], 8);
      expect(invB!['lowStockThreshold'], 8);

      await dbHelper.deleteInventoryForItem(itemA);
      await dbHelper.deleteInventoryForItem(itemB);
    });

    test('deductStockForSale clamps stock deduction to zero and never goes negative', () async {
      final dbHelper = DatabaseHelper.instance;
      final ts = DateTime.now().microsecondsSinceEpoch;
      final clampedItemId = 'clamped-item-$ts';

      await dbHelper.initInventoryForItem(clampedItemId, initialStock: 2, trackStock: true);

      final cartItems = [
        CartItem(
          menuItem: MenuItem(id: clampedItemId, name: 'Clamped Item', price: 1000, category: 'General'),
          quantity: 5, // Attempting to deduct 5 when stock is 2
        ),
      ];

      await dbHelper.deductStockForSale(cartItems);

      final inv = await dbHelper.getInventory(clampedItemId);
      expect(inv!['currentStock'], 0); // Clamped at 0, not negative

      final txs = await dbHelper.getStockTransactions(clampedItemId);
      expect(txs.first['quantity'], -2); // Only actual stock deducted was 2
      expect(txs.first['newStock'], 0);

      await dbHelper.deleteInventoryForItem(clampedItemId);
    });
  });

  group('Restaurant selling rule (ADR-002): stock never blocks a sale', () {
    InventoryItem inv(String menuItemId, int stock, {bool tracked = true}) =>
        InventoryItem(
          id: 'inv-$menuItemId',
          menuItemId: menuItemId,
          itemName: 'Item $menuItemId',
          category: 'Burgers',
          price: 100,
          currentStock: stock,
          trackStock: tracked,
        );

    test('items can be added and incremented whatever their stock', () {
      final cart = CartProvider();
      final item = MenuItem(id: 'item-1', name: 'Item A', price: 1500, category: 'Burgers');
      cart.addItem(item);
      cart.addItem(item);
      expect(cart.incrementItem(item.id), isTrue);
      expect(cart.items.single.quantity, 3);
    });

    test('stockShortfalls warns only for tracked items the stock cannot cover', () {
      final burger = MenuItem(id: 'b', name: 'Zinger Burger', price: 650, category: 'Burgers');
      final fries = MenuItem(id: 'f', name: 'Fries', price: 250, category: 'Sides');
      final chai = MenuItem(id: 'c', name: 'Chai', price: 120, category: 'Drinks');
      final items = [
        CartItem(menuItem: burger, quantity: 3), // tracked, 2 in stock -> warn
        CartItem(menuItem: fries, quantity: 2), // tracked, 5 in stock -> fine
        CartItem(menuItem: chai, quantity: 9), // untracked -> never warns
      ];
      final stock = {
        'b': inv('b', 2),
        'f': inv('f', 5),
        'c': inv('c', 0, tracked: false),
      };
      final shortfalls = stockShortfalls(items, (id) => stock[id]);
      expect(shortfalls, ['Zinger Burger (2 in stock)']);
      expect(stockWarningText(shortfalls), contains('Order allowed'));
      expect(stockWarningText([]), isNull);
    });

    test('an item with no inventory row never warns', () {
      final m = MenuItem(id: 'x', name: 'New Dish', price: 300, category: 'Specials');
      expect(stockShortfalls([CartItem(menuItem: m, quantity: 4)], (_) => null), isEmpty);
    });
  });
}
