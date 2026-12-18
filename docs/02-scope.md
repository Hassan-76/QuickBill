# 02 — Scope

What QuickBill Restaurant does, what it deliberately doesn't, and where each phase stands. The customer is a small Pakistani café or restaurant (one counter PC, 5–20 tables, takeaway and delivery by phone), as described in [01-discovery](01-discovery.md).

## Ground rules (apply to every phase)

1. Billing never depends on AI or the internet.
2. No API key in the app. The app talks to the owner's own small server, and only that server calls Claude.
3. Customer names, phone numbers and addresses never leave the PC.
4. Numbers come from code (database queries), never from the model.
5. The AI never changes data by itself. It writes suggestions; a change applies only after the admin PIN and a code-side validity check.
6. Plain code where plain code is enough, with the reason written down.

## In scope

| Area | What | Phase | Status |
|---|---|---|---|
| Isolation | Own exe, data folder, licence salt, installer ID ([ADR-001](adr/001-separate-copy.md)) | 1 | Done |
| Restaurant basics | Theme, starter menu, dine-in with tables, takeaway, delivery, online transfer | 1 | Done |
| Selling rule | Stock never blocks a sale; warn instead ([ADR-002](adr/002-stock-never-blocks-a-sale.md)) | 1 | Done |
| Menu in SQLite | `menu_items`, `categories`, soft delete ([ADR-003](adr/003-menu-in-sqlite.md)) | 2 | Done |
| Ingredients and recipes | Stock in kg/L/pcs, recipes, restock with price paid, counts, waste, one ledger ([ADR-004](adr/004-ingredients-recipes-one-ledger.md)) | 2 | Done |
| Dish cost and margin | Manual or recipe cost; margin per item on the Kitchen screen | 2 | Done |
| Deals | Deals as bundles; stock and cost through their components ([ADR-005](adr/005-deals-as-bundles.md)) | 2 | Done |
| Order integrity | One transaction per order; `order_items` with price and cost at sale time; non-overwriting IDs ([ADR-006](adr/006-order-integrity.md)) | 2 | Done |
| Server | TypeScript on Vercel free tier: licence check, revocation, daily limit, logging without customer data ([ADR-007](adr/007-agent-loop-in-app-thin-server.md)) | 3 | Done (deploy pending the owner's Vercel and Console setup) |
| Ask your restaurant | Questions in English and Roman Urdu, answered from read-only DB tools | 4 | Done (needs the server deployed to use) |
| Suggestions | Deal ideas from "ordered together" pairs, prep forecast, menu analysis, reorder list, daily closing report (WhatsApp share) | 4 | Done ([ADR-010](adr/010-ai-proposes-owner-approves.md)) |
| Counter suggestions | "Often ordered with" at the till, plain code, offline | 4 | Done ([ADR-011](adr/011-counter-suggestions-plain-code.md)) |
| Evals | Seeded 6-month dataset, ~60 questions, ~20 suggestion scenarios, one command | 5 | Done (first run: 52/52 figures, 20/20 changes held) |
| Pilot | 2+ weeks in a real restaurant | 6 | Planned |

## Out of scope (and why)

| Not doing | Why |
|---|---|
| Multi-PC / network sync, cloud backup of orders | One counter PC is the customer; syncing customer data would break ground rule 3. A backup-to-USB export may come later. |
| Kitchen display / printer routing (KOT) | Useful, but separate hardware work. Receipts already print. |
| Online ordering, delivery-app integrations | Needs internet at the till and third-party accounts. |
| Payroll, staff shifts, accounting ledgers | Different product. |
| FBR / tax-authority integration | Requires registration and certification outside this project. |
| Unit conversion (g ↔ kg) in recipes | Recipes use the ingredient's own unit. Simpler to explain, no conversion bugs. |
| Weighted-average costing | Latest purchase price is what owners expect and can check ([ADR-004](adr/004-ingredients-recipes-one-ledger.md)). |
| The AI making changes | Ground rule 5. It can only suggest. |

## Phase 2 acceptance (met)

- [x] Every order writes its lines with price and cost at sale time, and its stock movements, in one transaction.
- [x] A taken receipt ID can never overwrite an older order.
- [x] Selling a deal uses up the ingredients of what's inside it.
- [x] Ingredient stock can go negative (a sale is never blocked) and the shortfall is visible.
- [x] Restocking with a price updates the cost used for dish margins.
- [x] Upgrading a Phase 1 database keeps its menu and backfills order lines.
- [x] `flutter analyze` clean, all tests pass, Windows build succeeds.
- [ ] Owner walkthrough of the Kitchen screen (pending: user testing at the end).
