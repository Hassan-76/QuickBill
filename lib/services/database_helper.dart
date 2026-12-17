import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/cart_item.dart';
import '../models/receipt.dart';
import 'order_service.dart';
import 'schema_v7.dart';
import 'schema_v8.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Future<Database>? _database;

  DatabaseHelper._init();

  /// Current schema version. See `onUpgrade` and lib/services/schema_v7.dart.
  static const int schemaVersion = 8;

  /// Opens the database once. Concurrent first callers share one open.
  /// A failed open (for example the file was locked) is forgotten, so the
  /// next call tries again instead of failing until the app restarts.
  Future<Database> get database => _database ??= _initDB('quickbill.db')
      .catchError((Object e, StackTrace st) {
        _database = null;
        return Future<Database>.error(e, st);
      });

  /// Tests only: closes the database but keeps the file, so the next access
  /// reopens it (and runs any upgrade).
  @visibleForTesting
  Future<void> closeForTesting() async {
    final open = _database;
    _database = null;
    if (open != null) await (await open).close();
  }

  /// Tests only: closes and deletes the database so the next access starts
  /// from an empty file.
  @visibleForTesting
  Future<void> resetForTesting() async {
    final open = _database;
    _database = null;
    if (open != null) await (await open).close();
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'quickbill.db'));
  }

  /// Stores the database in the per-user app-support folder
  /// (%APPDATA%\QuickBill\QuickBill Restaurant\databases on Windows).
  ///
  /// Without this, sqflite_common_ffi uses `<working dir>\.dart_tool\...`, so
  /// the orders file would move depending on how the app was launched.
  /// Call once at startup, before the first database access. Tests skip it
  /// and point sqflite at a temp folder instead (test/helpers/test_db.dart).
  static Future<void> useAppSupportStorage() async {
    if (kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dbDir = Directory(join(supportDir.path, 'databases'));
    await dbDir.create(recursive: true);
    await databaseFactory.setDatabasesPath(dbDir.path);
  }

  Future<Database> _initDB(String filePath) async {
    if (kIsWeb) {
      throw UnsupportedError('sqflite is not supported on Web');
    }

    // Initialize FFI for Windows/Linux desktop
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: schemaVersion,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute(
                "ALTER TABLE orders ADD COLUMN customerAddress TEXT DEFAULT ''");
          } catch (e) {
            debugPrint('Migration error v2: $e');
          }
        }
        if (oldVersion < 3) {
          try {
            await db.execute(
                "ALTER TABLE orders ADD COLUMN orderType TEXT DEFAULT 'Dine-in'");
          } catch (e) {
            debugPrint('Migration error v3: $e');
          }
          try {
            await db.execute(
                "ALTER TABLE orders ADD COLUMN customerAddress TEXT DEFAULT ''");
          } catch (e) {
            debugPrint('Migration error v3.1: $e');
          }
        }
        if (oldVersion < 4) {
          try {
            await db.execute(
                "ALTER TABLE orders ADD COLUMN orderType TEXT DEFAULT 'Dine-in'");
          } catch (e) {
            debugPrint('Migration error v4: $e');
          }
          try {
            await db.execute(
                "ALTER TABLE orders ADD COLUMN customerAddress TEXT DEFAULT ''");
          } catch (e) {
            debugPrint('Migration error v4.1: $e');
          }
        }
        if (oldVersion < 5) {
          try {
            await db.execute('''
              CREATE TABLE IF NOT EXISTS inventory (
                id TEXT PRIMARY KEY,
                menuItemId TEXT NOT NULL,
                currentStock INTEGER NOT NULL DEFAULT 0,
                lowStockThreshold INTEGER NOT NULL DEFAULT 5,
                lastRestockedAt TEXT,
                trackStock INTEGER NOT NULL DEFAULT 1,
                FOREIGN KEY (menuItemId) REFERENCES menu_items(id) ON DELETE CASCADE
              )
            ''');
            await db.execute('''
              CREATE TABLE IF NOT EXISTS stock_transactions (
                id TEXT PRIMARY KEY,
                inventoryId TEXT NOT NULL,
                menuItemId TEXT NOT NULL,
                type TEXT NOT NULL,
                quantity INTEGER NOT NULL,
                previousStock INTEGER NOT NULL,
                newStock INTEGER NOT NULL,
                note TEXT DEFAULT '',
                createdAt TEXT NOT NULL,
                FOREIGN KEY (inventoryId) REFERENCES inventory(id)
              )
            ''');

            // Seed default inventory rows for existing items from SharedPreferences
            final prefs = await SharedPreferences.getInstance();
            final customMenuJson = prefs.getString('custom_menu_items');
            if (customMenuJson != null && customMenuJson.isNotEmpty) {
              try {
                final List<dynamic> decoded = jsonDecode(customMenuJson);
                for (final item in decoded) {
                  final mId = (item['id'] ?? '').toString();
                  if (mId.isNotEmpty) {
                    final existing = await db.query('inventory',
                        where: 'menuItemId = ?', whereArgs: [mId], limit: 1);
                    if (existing.isEmpty) {
                      await db.insert('inventory', {
                        'id': const Uuid().v4(),
                        'menuItemId': mId,
                        'currentStock': 0,
                        'lowStockThreshold': 5,
                        'lastRestockedAt': null,
                        // Tracked so items stay sellable once restocked
                        // (untracked items are blocked from sale).
                        'trackStock': 1,
                      });
                    }
                  }
                }
              } catch (e) {
                debugPrint('Migration error seeding v5: $e');
              }
            }
          } catch (e) {
            debugPrint('Migration error v5: $e');
          }
        }
        if (oldVersion < 6) {
          // The v5 upgrade seeded existing items as untracked with 0 stock and
          // no history, which now blocks them from sale. Turn tracking on for
          // exactly those rows; items the user untracked after stocking or
          // restocking them keep their setting.
          try {
            await db.execute('''
              UPDATE inventory SET trackStock = 1
              WHERE trackStock = 0
                AND currentStock = 0
                AND id NOT IN (SELECT inventoryId FROM stock_transactions)
            ''');
          } catch (e) {
            debugPrint('Migration error v6: $e');
          }
        }
        if (oldVersion < 7) {
          // No try/catch: if v7 fails, the whole upgrade rolls back and the
          // app keeps the v6 data intact rather than a half-migrated file.
          await addLedgerColumns(db);
          await createV7Tables(db);
          await importOrSeedMenu(db);
          await backfillOrderItems(db);
        }
        if (oldVersion < 8) {
          await createV8Tables(db);
        }
      },
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE orders (
        id TEXT PRIMARY KEY,
        dateTime TEXT NOT NULL,
        tableNumber TEXT NOT NULL,
        items_json TEXT NOT NULL,
        subtotal REAL NOT NULL,
        taxRate REAL NOT NULL,
        taxAmount REAL NOT NULL,
        serviceChargeRate REAL NOT NULL,
        serviceChargeAmount REAL NOT NULL,
        discountAmount REAL NOT NULL,
        grandTotal REAL NOT NULL,
        paymentMethod TEXT NOT NULL,
        customerName TEXT NOT NULL,
        customerContact TEXT NOT NULL,
        customerAddress TEXT NOT NULL,
        orderType TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory (
        id TEXT PRIMARY KEY,
        menuItemId TEXT NOT NULL,
        currentStock INTEGER NOT NULL DEFAULT 0,
        lowStockThreshold INTEGER NOT NULL DEFAULT 5,
        lastRestockedAt TEXT,
        trackStock INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (menuItemId) REFERENCES menu_items(id) ON DELETE CASCADE
      )
    ''');

    // One ledger for dish stock (item_kind 'menu_item', inventoryId =
    // inventory.id) and ingredient stock (item_kind 'ingredient',
    // inventoryId = ingredients.id). Quantities are REAL for ingredients.
    await db.execute('''
      CREATE TABLE stock_transactions (
        id TEXT PRIMARY KEY,
        inventoryId TEXT NOT NULL,
        menuItemId TEXT NOT NULL,
        type TEXT NOT NULL,
        quantity REAL NOT NULL,
        previousStock REAL NOT NULL,
        newStock REAL NOT NULL,
        note TEXT DEFAULT '',
        createdAt TEXT NOT NULL,
        item_kind TEXT NOT NULL DEFAULT 'menu_item',
        order_id TEXT
      )
    ''');

    await createV7Tables(db);
    await importOrSeedMenu(db);
    await createV8Tables(db);
  }

  // ===========================================================================
  // Orders & Receipts
  // ===========================================================================

  /// Saves an order and its `order_items` in one transaction. Fails if the
  /// ID already exists (an old order is never overwritten). Stock is not
  /// touched; checkout uses `OrderService.placeOrder`, which also deducts it.
  Future<void> addReceipt(Receipt receipt) async {
    final db = await instance.database;
    await db.transaction((txn) => OrderService.insertOrderRows(txn, receipt));
  }

  /// Retrieves receipts for a specific calendar date (midnight to 23:59:59)
  Future<List<Receipt>> getReceiptsForDate(DateTime date) async {
    final db = await instance.database;
    final startOfDay =
        DateTime(date.year, date.month, date.day).toIso8601String();
    // Exclusive upper bound: microsecond timestamps after 23:59:59.999
    // would sort past an inclusive "...999" bound and be dropped.
    final startOfNextDay =
        DateTime(date.year, date.month, date.day + 1).toIso8601String();

    final maps = await db.query(
      'orders',
      where: 'dateTime >= ? AND dateTime < ?',
      whereArgs: [startOfDay, startOfNextDay],
      orderBy: 'dateTime DESC',
    );

    return _mapsToReceipts(maps);
  }

  /// Retrieves receipts strictly BEFORE the start of a given date, with pagination
  Future<List<Receipt>> getOlderReceipts(DateTime beforeDate,
      {int limit = 50, int offset = 0}) async {
    final db = await instance.database;
    final startOfDay =
        DateTime(beforeDate.year, beforeDate.month, beforeDate.day)
            .toIso8601String();

    final maps = await db.query(
      'orders',
      where: 'dateTime < ?',
      whereArgs: [startOfDay],
      orderBy: 'dateTime DESC',
      limit: limit,
      offset: offset,
    );

    return _mapsToReceipts(maps);
  }

  /// Search receipts across all dates by ID, customer name, or contact info
  Future<List<Receipt>> searchReceipts(String query) async {
    final db = await instance.database;
    // Escape LIKE wildcards so '%' and '_' in the query match literally.
    final escaped = query
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final likeQuery = '%$escaped%';

    final maps = await db.query(
      'orders',
      where: r"id LIKE ? ESCAPE '\' OR customerName LIKE ? ESCAPE '\' "
          r"OR customerContact LIKE ? ESCAPE '\'",
      whereArgs: [likeQuery, likeQuery, likeQuery],
      orderBy: 'dateTime DESC',
      limit: 100, // Limit results for performance
    );

    return _mapsToReceipts(maps);
  }

  /// Get the most recent address for a given contact number
  Future<String?> getAddressForContact(String contact) async {
    if (contact.trim().isEmpty) return null;

    final db = await instance.database;
    final maps = await db.query(
      'orders',
      columns: ['customerAddress'],
      where: "customerContact = ? AND customerAddress != ''",
      whereArgs: [contact],
      orderBy: 'dateTime DESC',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return maps.first['customerAddress'] as String?;
    }
    return null;
  }

  /// Get a daily summary (total revenue, count) for a specific date
  Future<Map<String, dynamic>> getDailySummary(DateTime date) async {
    final db = await instance.database;
    final startOfDay =
        DateTime(date.year, date.month, date.day).toIso8601String();
    // Exclusive upper bound: microsecond timestamps after 23:59:59.999
    // would sort past an inclusive "...999" bound and be dropped.
    final startOfNextDay =
        DateTime(date.year, date.month, date.day + 1).toIso8601String();

    final result = await db.rawQuery('''
      SELECT COUNT(*) as count, SUM(grandTotal) as revenue
      FROM orders
      WHERE dateTime >= ? AND dateTime < ?
    ''', [startOfDay, startOfNextDay]);

    if (result.isNotEmpty) {
      return {
        'count': result.first['count'] ?? 0,
        'revenue': result.first['revenue'] ?? 0.0,
      };
    }
    return {'count': 0, 'revenue': 0.0};
  }

  List<Receipt> _mapsToReceipts(List<Map<String, Object?>> maps) {
    return maps.map((map) {
      final json = Map<String, dynamic>.from(map);
      json['items'] = jsonDecode(json['items_json']);
      return Receipt.fromJson(json);
    }).toList();
  }

  // ===========================================================================
  // Inventory Management
  // ===========================================================================

  /// Initializes an inventory record for a menu item if it doesn't already exist.
  Future<void> initInventoryForItem(
    String menuItemId, {
    int initialStock = 15,
    int lowStockThreshold = 5,
    bool trackStock = true,
  }) async {
    final db = await instance.database;
    final existing = await db.query(
      'inventory',
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
      limit: 1,
    );

    if (existing.isEmpty) {
      final id = const Uuid().v4();
      final nowIso = DateTime.now().toIso8601String();
      await db.insert('inventory', {
        'id': id,
        'menuItemId': menuItemId,
        'currentStock': initialStock,
        'lowStockThreshold': lowStockThreshold,
        'lastRestockedAt': initialStock > 0 ? nowIso : null,
        'trackStock': trackStock ? 1 : 0,
      });

      if (initialStock > 0) {
        await db.insert('stock_transactions', {
          'id': const Uuid().v4(),
          'inventoryId': id,
          'menuItemId': menuItemId,
          'type': 'restock',
          'quantity': initialStock,
          'previousStock': 0,
          'newStock': initialStock,
          'note': 'Initial stock',
          'createdAt': nowIso,
        });
      }
    }
  }

  /// Retrieves the inventory record for a specific menu item.
  Future<Map<String, dynamic>?> getInventory(String menuItemId) async {
    final db = await instance.database;
    final maps = await db.query(
      'inventory',
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
      limit: 1,
    );
    if (maps.isNotEmpty) {
      return Map<String, dynamic>.from(maps.first);
    }
    return null;
  }

  /// Retrieves all inventory records.
  Future<List<Map<String, dynamic>>> getAllInventory() async {
    final db = await instance.database;
    final results = await db.query('inventory', orderBy: 'menuItemId ASC');
    return results.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  /// Retrieves inventory records where currentStock <= lowStockThreshold AND trackStock = 1.
  Future<List<Map<String, dynamic>>> getLowStockItems() async {
    final db = await instance.database;
    final results = await db.query(
      'inventory',
      where: 'currentStock <= lowStockThreshold AND trackStock = 1',
      orderBy: 'currentStock ASC',
    );
    return results.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  /// Sets stock to an absolute level and logs it, in one transaction.
  Future<void> updateStock(
    String menuItemId,
    int newStock,
    String type,
    String note,
  ) =>
      _changeStock(menuItemId, type, note, newStock: newStock);

  /// Adds [delta] (negative to remove) to the stock as it is in the database
  /// at that moment, so a sale saved since the screen last loaded is kept.
  Future<void> addStock(
    String menuItemId,
    int delta,
    String type,
    String note,
  ) =>
      _changeStock(menuItemId, type, note, delta: delta);

  Future<void> _changeStock(
    String menuItemId,
    String type,
    String note, {
    int? newStock,
    int? delta,
  }) async {
    assert((newStock == null) != (delta == null));
    final db = await instance.database;
    if (await getInventory(menuItemId) == null) {
      await initInventoryForItem(menuItemId);
    }
    await db.transaction((txn) async {
      final rows = await txn.query('inventory',
          where: 'menuItemId = ?', whereArgs: [menuItemId], limit: 1);
      if (rows.isEmpty) return;
      final inv = rows.first;

      final invId = inv['id'] as String;
      final previousStock = (inv['currentStock'] as num?)?.toInt() ?? 0;
      final target = newStock ?? previousStock + delta!;
      final quantityDelta = target - previousStock;
      final nowIso = DateTime.now().toIso8601String();

      final Map<String, dynamic> updateValues = {
        'currentStock': target,
      };
      if (type == 'restock') {
        updateValues['lastRestockedAt'] = nowIso;
      }

      await txn.update(
        'inventory',
        updateValues,
        where: 'menuItemId = ?',
        whereArgs: [menuItemId],
      );

      await txn.insert('stock_transactions', {
        'id': const Uuid().v4(),
        'inventoryId': invId,
        'menuItemId': menuItemId,
        'type': type,
        'quantity': quantityDelta,
        'previousStock': previousStock,
        'newStock': target,
        'note': note,
        'createdAt': nowIso,
      });
    });
  }

  /// Enables or disables inventory tracking for an item.
  Future<void> setTrackStock(String menuItemId, bool track) async {
    final db = await instance.database;
    var inv = await getInventory(menuItemId);
    if (inv == null) {
      await initInventoryForItem(menuItemId, trackStock: track);
      return;
    }
    await db.update(
      'inventory',
      {'trackStock': track ? 1 : 0},
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
    );
  }

  /// Sets the low stock threshold for an item.
  Future<void> setLowStockThreshold(String menuItemId, int threshold) async {
    final db = await instance.database;
    var inv = await getInventory(menuItemId);
    if (inv == null) {
      await initInventoryForItem(menuItemId, lowStockThreshold: threshold);
      return;
    }
    await db.update(
      'inventory',
      {'lowStockThreshold': threshold},
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
    );
  }

  /// Sets the global low stock threshold for all items across the store.
  Future<void> setGlobalLowStockThreshold(int threshold) async {
    final db = await instance.database;
    await db.update(
      'inventory',
      {'lowStockThreshold': threshold},
    );
  }

  /// Retrieves transaction history for an item, sorted newest first.
  Future<List<Map<String, dynamic>>> getStockTransactions(
    String menuItemId, {
    int limit = 50,
  }) async {
    final db = await instance.database;
    final results = await db.query(
      'stock_transactions',
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
      orderBy: 'createdAt DESC',
      limit: limit,
    );
    return results.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  /// Batch deducts stock when an order is completed, only for tracked items.
  Future<void> deductStockForSale(List<CartItem> items) async {
    final db = await instance.database;
    final nowIso = DateTime.now().toIso8601String();

    for (final item in items) {
      final menuItemId = item.menuItem.id;
      final inv = await getInventory(menuItemId);
      if (inv == null) continue;

      final trackStock = inv['trackStock'] == 1;
      if (!trackStock) continue;

      final currentStock = (inv['currentStock'] as num?)?.toInt() ?? 0;
      final qtyToDeduct = item.quantity;
      final newStock = (currentStock - qtyToDeduct).clamp(0, 999999);
      final actualDeducted = currentStock - newStock;
      final invId = inv['id'] as String;

      await db.update(
        'inventory',
        {'currentStock': newStock},
        where: 'menuItemId = ?',
        whereArgs: [menuItemId],
      );

      await db.insert('stock_transactions', {
        'id': const Uuid().v4(),
        'inventoryId': invId,
        'menuItemId': menuItemId,
        'type': 'sale',
        'quantity': -actualDeducted,
        'previousStock': currentStock,
        'newStock': newStock,
        'note': 'Order sale (${item.quantity} qty)',
        'createdAt': nowIso,
      });
    }
  }

  /// Cleans up inventory data if a menu item is permanently removed.
  Future<void> deleteInventoryForItem(String menuItemId) async {
    final db = await instance.database;
    await db.delete(
      'stock_transactions',
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
    );
    await db.delete(
      'inventory',
      where: 'menuItemId = ?',
      whereArgs: [menuItemId],
    );
  }
}
