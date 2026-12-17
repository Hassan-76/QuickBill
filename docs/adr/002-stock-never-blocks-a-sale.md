# ADR-002: Stock never blocks a sale

*Status: Proposed, 2026-12-17 (branch `phase-1/selling-rule`, waiting for review)*

## Context

The app was inherited from a fragrance store, where only items that were **tracked and in stock** could be added or billed. That rule was checked in four places (the cart provider, cart screen, order panel and bill screen). It suits sealed bottles: if the shelf is empty, there's nothing to sell.

A restaurant is different:

- **Dishes are cooked to order.** "Zinger Burger: 0" usually means nobody updated the count, not that the kitchen can't make one.
- **Counts drift during a rush.** Blocking the till at 8pm on a Friday because a number hit 0 costs real sales and makes staff stop trusting the app.
- **Not every item is counted.** Chai, naan and water are rarely tracked. Under the old rule, an untracked item couldn't be sold at all.
- In Phase 2, stock moves to **ingredients** (chicken, rice, buns). One low ingredient shouldn't stop the till either.

Ground rule 1 says billing must never be blocked by things outside the cashier's control.

## Options considered

| Option | For | Against |
|---|---|---|
| **A. Keep blocking** | Stock numbers stay "honest" | Stops sales over a bad count; untracked items can't be sold; bad fit for cooked food |
| **B. Never block, warn when the count is short** *(chosen)* | The till always works; the cashier still sees the problem; untracked items just work | Stock can be oversold, so counts need a restock or adjustment to correct |
| **C. A per-item "allow overselling" switch** | Flexible | One more setting to explain; the default still has to be picked; it adds a branch in four places |

## Decision

**Option B.** One shared rule in `lib/services/stock_policy.dart`:

- `CartProvider.addItem` / `incrementItem` never refuse because of stock.
- When a **tracked** item's quantity in the order goes above its stock count, the cashier sees an amber, non-blocking warning: on the menu card, on the cart "+" button, and once more when the order is placed.
- Untracked items and items with no inventory row never warn.
- The order panel and cart screen no longer check stock before checkout. The bill screen is the single place that warns at checkout.

The menu card's Add button is always enabled. The "Out of stock" and "Low stock" badges stay, as information.

## Consequences

- **Billing can't be stopped by inventory.** This is covered by tests (`test/inventory_test.dart`, "Restaurant selling rule").
- **Overselling is possible.** Stock deduction still clamps at 0 and records only what was actually deducted. So when 3 are sold with 2 in stock, the stock history shows −2. The order itself (in `orders`) records the full 3, which is what sales reports and the AI tools read. Phase 2 revisits this with ingredient-level stock and may allow negative counts so shortfalls are visible.
- The old "untracked items can't be sold" rule, and the v6 migration that worked around it, matter less now. The migration stays, because it's harmless.
- Four copies of a blocking check became one policy function and three thin callers.
