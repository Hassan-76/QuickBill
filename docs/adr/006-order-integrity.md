# ADR-006: One transaction per order, order lines as rows, IDs that never overwrite

*Status: Accepted, 2026-12-17 (Phase 2, DB version 7)*

## Context

Three known issues in the inherited checkout:

1. **Silent overwrite.** Receipt IDs were 8 hex characters (32 bits) and `addReceipt` used `ConflictAlgorithm.replace`. A collision would replace an old order with no error. With 32 bits, the chance of at least one collision passes 1% at about 9,300 orders, which a busy café reaches in months.
2. **No atomicity.** The order insert and the stock deduction were separate calls. A crash or error between them left sales and stock disagreeing.
3. **Order lines only as JSON.** Line items lived in `orders.items_json`, so "top items last month" meant decoding every order in Dart. Prices changed over time and the cost at sale time was not stored at all, so past margins couldn't be computed.

The AI layer's ground rule 4 ("numbers come from code, never from the model") depends on these numbers being correct and cheap to query.

## Decision

- **`OrderService.placeOrder`** does everything in one SQLite transaction: insert the `orders` row, insert one `order_items` row per line, deduct dish-level stock, deduct ingredient stock from recipes (deals expanded), and write ledger rows with `order_id`. Any failure rolls all of it back.
- **IDs:** 10 hex characters (40 bits; 1% collision chance at about 150,000 orders). Inserts use `ConflictAlgorithm.abort`. On a unique-constraint error, `placeOrder` retries with a fresh ID (up to 5 times) and returns the saved receipt, so the receipt screen shows the ID actually stored. `addReceipt` (kept for tests and tools) also refuses to replace.
- **`order_items`** stores a snapshot per line: menu_item_id, name, category, item_type, quantity, unit_price, **unit_cost** (effective cost at sale time, null if unknown) and line_total. Indexed on order_id and menu_item_id; `orders.dateTime` is indexed too.
- `items_json` is still written, so receipts, history and reprints work unchanged and a downgrade loses nothing.
- **Backfill:** the v7 migration builds `order_items` from `items_json` for existing orders, with `unit_cost` null (the cost then is unknown and is not invented).
- Timestamps stay local ISO-8601 strings, as before (day ranges use `>= startOfDay AND < startOfNextDay`).

## Consequences

- Sales, stock and the ledger can't drift apart because of a partial save.
- Reports and AI tools query `order_items` directly; margin over time uses the cost recorded at the time of sale.
- Customer details stay only in `orders` and are never copied into `order_items`, which keeps the AI tools (which read `order_items`) away from personal data (ground rule 3).
- Covered by `test/kitchen_and_orders_test.dart` ("placeOrder" group: lines, ingredient use, negative stock, taken ID retried, addReceipt refuses replace, ID format) and `test/migration_v7_test.dart` (backfill).
