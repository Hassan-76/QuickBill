import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Database version 9: indexes only, so stock reports stay quick as the
/// ledger grows. No table or row changes.
Future<void> createV9Indexes(DatabaseExecutor db) async {
  await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_tx_order '
      'ON stock_transactions(order_id)');
  await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_tx_kind_type_date '
      'ON stock_transactions(item_kind, type, createdAt)');
}
