# ADR-003: Move the menu from SharedPreferences into SQLite

*Status: Accepted, 2026-12-17 (Phase 2, DB version 7)*

## Context

The inherited app kept the menu as one JSON string in SharedPreferences (`custom_menu_items`, `custom_categories`), while orders and stock lived in SQLite. That split caused real problems:

- **No joins.** Every report that needed an item's category or cost had to decode the JSON in Dart and match it by hand. The AI tools in Phase 4 ("top items by margin this month") need SQL over menu + orders.
- **No cost, no type.** There was nowhere to store a dish's cost or to say "this item is a deal".
- **Deletes lost history.** Removing an item erased it, so old orders pointed at an ID nobody could name.
- **Two writers.** `MenuProvider` and `InventoryProvider` both read the JSON, with a duplicated default list (fixed in Phase 1).

## Options considered

| Option | For | Against |
|---|---|---|
| Keep prefs JSON, add more keys | No migration | Every problem above stays; reports stay in Dart |
| **SQLite `menu_items` + `categories`** *(chosen)* | Joins, indexes, one transaction with orders; soft delete | A migration; providers need rewriting |
| A separate menu DB file | Isolated | Two files to back up; no cross-file transactions |

## Decision

- New tables `menu_items` (id, name, price, **cost** nullable, category, **item_type** `dish`/`deal`, **is_active**, sort_order, timestamps) and `categories` (name, sort_order).
- **Soft delete.** Removing an item or category sets `is_active = 0`. Old orders, recipes and reports still resolve the name.
- **Migration (v6 → v7):** if prefs hold a restaurant menu (`catalog_version >= 3`) it is imported exactly, including empty categories. Otherwise the starter menu, ingredients, recipes and deals are seeded. The prefs keys are left in place (harmless) so a downgrade can't lose the menu.
- `MenuProvider` and `InventoryProvider` keep their public API, so screens barely changed.
- Item IDs stay strings (`'1'`…`'26'` for the starter menu, `millisecondsSinceEpoch` for new items), so `items_json` in old orders still matches.

## Consequences

- Reports and AI tools can use plain SQL joins (`order_items` ⨝ `menu_items`).
- The whole migration runs in sqflite's upgrade transaction with no try/catch: if any step fails, the file stays at v6 and the app can retry, instead of a half-migrated database.
- Covered by `test/migration_v7_test.dart` (import + backfill), `test/default_menu_test.dart` (fresh seed, old perfume catalog replaced, restaurant menu imported) and `test/menu_customization_test.dart`.
