# ADR-004: Ingredients and recipes, recorded in the existing stock ledger

*Status: Accepted, 2026-12-17 (Phase 2, DB version 7)*

## Context

A restaurant doesn't count "Chicken Biryani: 14". It counts chicken, rice and oil. To answer "what does a biryani cost me?", "what will run out tomorrow?" and "what should I reorder?", the app needs:

1. ingredients with a unit, a stock level and a price,
2. recipes saying how much of each ingredient one dish uses,
3. a history of every stock movement (restock, sale, count, waste).

The inherited app already had a `stock_transactions` table for dish-level stock. The kickoff brief asks to reuse the existing inventory and stock-transaction tables rather than build a parallel system.

## Options considered

| Option | For | Against |
|---|---|---|
| Separate `ingredient_transactions` table | Clean types (REAL quantities) | Two ledgers to query and keep in step; the brief asks for reuse |
| **Reuse `stock_transactions` with an `item_kind` column** *(chosen)* | One ledger, one history query, one place for audits | Quantities become REAL; `inventoryId` means "inventory row" or "ingredient" depending on kind |
| Recompute stock from sales only (no ledger) | No writes at sale time | Can't record restocks, waste or counts; no audit trail |

## Decision

- New `ingredients` (unit from a fixed list: kg, g, L, ml, pcs; REAL `current_stock`; threshold; `cost_per_unit`; soft delete) and `recipe_items` (menu_item_id, ingredient_id, quantity per one dish, `CHECK (quantity > 0)`).
- `stock_transactions` gains `item_kind` (`menu_item` | `ingredient`, default `menu_item` so old rows keep their meaning) and `order_id` (which sale caused a movement). New databases create the quantity columns as REAL; upgraded ones keep INTEGER affinity, which SQLite still stores fractional values in exactly.
- **Recipe units = the ingredient's unit.** No conversion tables. "0.15 kg chicken", not "150 g". Changing an ingredient's unit (kg/g, L/ml) converts its stock, recipes and history once, at that moment.
- **Ingredient stock may go negative.** A sale is never blocked (ADR-002). A negative count is a visible signal that a delivery wasn't recorded or the recipe is off. Dish-level stock keeps its clamp at 0 for backward compatibility.
- **Cost per unit = latest purchase price.** Restocking with "total paid" sets `cost_per_unit = paid / quantity`. Simple and what owners expect; weighted average cost was considered and left out as harder to explain for little gain at this size.
- **Effective cost of a dish** = the owner's manual `cost` if set, else the recipe cost; unknown (null) if there is no recipe or any ingredient has no price. Unknown is shown as "?" and never guessed.
- Fresh installs get starter ingredients and recipes for all 23 starter dishes with 2026 Lahore wholesale estimates, so margins work on day one. They are labelled as estimates to correct.
- Dish-level counting stays available (the Dish Stock tab) for ready-made items such as canned drinks; new dishes start untracked.

## Consequences

- One query answers "what happened to chicken stock this week" for restocks, sales and waste alike.
- Every sale writes one ledger row per ingredient used, inside the order transaction (ADR-006). At café volume (hundreds of orders a day) this is negligible for SQLite.
- Covered by `test/kitchen_and_orders_test.dart` (costs, restock price, negative stock, validation, removal).
