# ADR-005: Deals are menu items with components

*Status: Accepted, 2026-12-17 (Phase 2, DB version 7)*

## Context

Pakistani cafés sell a large share of orders as deals ("Zinger + fries + drink, Rs 899"). In Phase 1 a deal was just an item with a long name. That breaks three things:

- **Stock:** selling a Burger Deal used no burger, fries or drink stock.
- **Cost and margin:** a deal's cost was unknown, so a loss-making deal looked fine.
- **AI suggestions (Phase 4):** to propose "biryani + raita at Rs X", the AI needs to know which deals already exist and what they contain, and the code must check the margin of a proposed price.

## Options considered

| Option | For | Against |
|---|---|---|
| Deal as a cart-level discount rule | Flexible pricing | A whole pricing engine; receipts get complicated; hard to report |
| Separate `deals` table outside the menu | Clear | Deals then need their own cart, receipt and history code paths |
| **A menu item with `item_type = 'deal'` plus `deal_items`** *(chosen)* | Sold, billed, printed and reported like any item; one join to expand | Nested deals must be refused explicitly |

## Decision

- `menu_items.item_type` is `dish` or `deal`. `deal_items (deal_id, menu_item_id, quantity)` lists what one deal contains.
- **At sale time** a deal is expanded into its components, and their recipes use up ingredients (`OrderService.madeItems`). The receipt and `order_items` keep the deal as one line at the deal price, which is what the customer paid.
- **Cost of a deal** = sum of component costs × quantity, unless the owner types a manual cost. Unknown if any component's cost is unknown.
- **Rules enforced in code:** a deal can't contain itself or another deal; quantities ≥ 1. A deal with no components behaves like a plain item.
- The Recipes & Costs screen shows "bought separately" vs deal price, the customer's saving and the deal's margin. Any dish can be turned into a deal ("Make this a deal").
- Starter deals: Burger Deal (Zinger + Fries + Soft Drink 345ml), Biryani Deal (Biryani Single + Raita + Soft Drink 345ml) and Family Karahi Deal (Karahi Full + 4 Naan + 1.5L drink). The family deal price was lowered from 3199 to 2899 so it is cheaper than buying the items separately (3080).

## Consequences

- "Deal performance" (Phase 4 tool) is a plain query on `order_items` where `item_type = 'deal'`.
- AI deal proposals can be validated by code (components exist, price > cost, price < sum of parts) before the owner approves with the PIN.
- Covered by `test/kitchen_and_orders_test.dart` (deal cost, deal stock use, nesting refused).
