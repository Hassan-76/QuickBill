# Changelog

All notable changes to QuickBill Restaurant. Versions follow `pubspec.yaml`.

## Unreleased

### Input and data safety (December 2026)

- Checkout: tax and service rates accept 0 to 100, and number fields only hold what the bill uses ("16,5" becomes 16.5, "1,000" becomes 1000). The order is locked for the moment it is being saved.
- Kitchen: changing an ingredient's unit (kg/g, L/ml) converts its stock, recipes and history. Small prices keep their full precision. A dish that uses a removed ingredient shows an unknown cost until its recipe is updated.
- Manage: Reset to Defaults connects the starter recipes to the owner's own ingredients when the names match.
- Database v9: ledger indexes that keep stock reports quick with years of orders. Checkout waits up to 5 seconds if another program is using the data file, and data from a newer app version is left untouched.
- A clear screen with "Try again" appears if the data file can't be opened. History shows every readable order and says how many can't be displayed.
- AI suggestions: exact amounts on the approval card, and one waiting price change per item.
- AI tools: items appear under their current name, and forecasts cover the next 60 days.
- Server: tool results must be plain text, and only known fields are forwarded.

### Delivery, receipts and kitchen (December 2026)

- Checkout: the delivery address stays with the order when the order type is switched back and forth, and clearing the cart also clears the customer fields. Autofill keeps an address the cashier typed. A discount is capped at the bill total.
- Receipts: long addresses and names wrap, amounts stay on one line at 80 mm and 58 mm, and Urdu names print with joined letters using the PC's own Windows font. Item amounts are shown without the currency; the totals show it. Each receipt uses only as much paper as it needs.
- Kitchen: switching an item between dish and deal asks first, and works both ways. A removed ingredient's name can be used again.
- Manage: Reset to Defaults handles reused ingredient names and confirms the outcome either way.
- Inventory: turning tracking on always starts from the count entered.
- History: opens on the current day, and picking a day ends a search.
- Ask tab: an incomplete reply is left out of the conversation, so the next question starts clean.
- Prep forecast: uses the last 4 finished days of the same weekday.
- Closing report: Urdu and Roman Urdu titles for earlier days.
- `eval/run.ps1` restores the terminal's settings when it finishes.

### Reliability and polish (December 2026)

- Checkout: a bill is saved together with its stock changes or not at all; the cart is kept and the cashier is told if it wasn't saved. The receipt always opens once a bill is saved.
- Receipts: long receipts get a compact QR code (receipt number, date, item count, total), and printing problems are shown on screen.
- AI suggestions: an approval applies in full or changes nothing.
- Ask tab: long conversations start fresh automatically, and "today" rolls over at midnight.
- History search always shows the results of the latest search.
- Stock: waste and restocking are recorded in a transaction against the current stock.
- Closing report: gross profit is after discounts, with each order's discount shared across its items.
- The checkout stock warning includes the contents of deals.
- Address autofill applies to delivery orders.
- Admin PIN: salted PBKDF2 hashing (older PINs upgrade on first use) and an escalating lockout, up to one hour.
- Menu: category chips fit every window from 900 px wide, shortening long names; the search box adapts to small windows.
- The top-bar clock updates on the minute.
- AI tools: deal checks use active deals only, and menu search supports Urdu script.
- Database: opening is retried automatically, the v7 upgrade copies each order's lines all-or-nothing, and Reset to Defaults restores starter ingredients cleanly.
- Urdu report: wider Arabic-script detection for left-to-right marks.
- Server: no SDK retries, so every request stays within Vercel's 60 s limit.
- Tests: `resilience_test.dart` (20 tests) and a v7 to v8 upgrade test.

### UI polish

- Order type selector: "Takeaway" fits on one line in the order panel.
- Receipt: prices and line totals stay on one line.
- Urdu closing report: lines without Urdu letters start with an invisible left-to-right mark so they read in order.
- Debug builds only: `--dart-define=AI_DEV_LICENSE=...` lets the Ask tab run against a local dev server without activating. Release builds ignore it.

### Phase 5 — Evals

- `eval/`: a deterministic 6-month data generator with planted patterns, 59 questions (English and Roman Urdu) with answers computed independently of the app's tools, 20 change-attempt scenarios including a prompt injection planted in the menu, a grader, and a runner that records every run to `eval/runs/` ([05-evaluation](docs/05-evaluation.md)).
- One command: `eval/run.ps1 [-Model ...]` signs a throwaway licence, starts the local server in eval mode (dev server only), runs everything and stops the server.
- `test/eval_harness_test.dart` checks, without any model, that the app's tools agree with the independent calculations.
- Not done yet: real-model runs and the Opus / Sonnet / Haiku comparison (need Claude credentials; they cost money).

### Phase 4 — AI in the app

- **Ask your restaurant** (new Ask tab, admin PIN): questions in English, Urdu or Roman Urdu. The app runs the agent loop and 15 tools on its own SQLite data; the server only relays to Claude. Errors never affect billing. Every run logged locally in `ai_log`. See [04-ai-design](docs/04-ai-design.md).
- **Tools:** sales summary, top items, sales by hour/weekday/date, compare periods, fuzzy item search, item details, stock status, order mix, deal performance, ordered together (lift), prep forecast, menu analysis, reorder list.
- **Suggestions:** the AI can propose a new deal or a price change; code checks it when filed and again at approval, and the owner approves with the admin PIN ([ADR-010](docs/adr/010-ai-proposes-owner-approves.md)).
- **Often ordered with:** chips under the cart from plain pair counting, offline ([ADR-011](docs/adr/011-counter-suggestions-plain-code.md)).
- **Daily closing report** in English, Roman Urdu and Urdu from History, with Copy and Share (WhatsApp). No customer details.
- AI server address setting (https only, or localhost for testing).
- Database v8: `ai_log`, `ai_suggestions`.
- Fix: ingredient use per day is dated by the order's time.
- Tests: 154 app tests (32 new AI tests and more), 29 server tests.

### Phase 3 — AI server

- New `server/`: a TypeScript service for Vercel's free tier and the only holder of the Claude API key ([ADR-007](docs/adr/007-agent-loop-in-app-thin-server.md)). `POST /api/chat` checks the licence signature and expiry, a revocation list and per-machine and global daily limits (Upstash Redis or in-memory), validates the conversation, and calls Claude with the server's own system prompt and nine strict, read-only tool definitions. `GET /api/health` reports its setup.
- Claude Opus 5.5 at medium effort, prompt caching on the tools + system prefix and the conversation, server-side refusal fallback on ([ADR-009](docs/adr/009-model-and-effort.md)). Every number must come from a tool ([ADR-008](docs/adr/008-numbers-from-code.md)).
- One JSON log line per request with tokens, estimated cost and time, and a hashed machine ID. No questions, answers or licences are logged (tested).
- 29 server tests (licence, validation, limits, error mapping, logging, tool schemas); no network needed.
- Docs: [06-security-privacy](docs/06-security-privacy.md) (what leaves the PC, threat model, pilot checklist), runbook sections for running, deploying and operating the server.
- Note: licences from the original QuickBill share the signing key, so the server can't tell them apart. Documented with mitigations.

### Phase 2 — kitchen data: menu in SQLite, ingredients, recipes, deals, safe orders

#### Data model (DB version 7)
- **Menu moved into SQLite** (`menu_items`, `categories`). Upgrading imports the menu saved by Phase 1; fresh installs get the starter menu. Removing an item or category now hides it, so old orders keep its name ([ADR-003](docs/adr/003-menu-in-sqlite.md)).
- **Ingredients and recipes.** Ingredient stock in kg, g, L, ml or pieces; recipes say how much one dish uses; every sale uses up ingredients. Restock (with the price paid), set a counted amount, record waste, and see each ingredient's history. Ingredient stock may go below zero so a missed delivery shows up instead of blocking the till. Dish-level and ingredient movements share one ledger (`stock_transactions.item_kind`, `order_id`) ([ADR-004](docs/adr/004-ingredients-recipes-one-ledger.md)).
- **Dish cost and margin.** Cost comes from the recipe and ingredient prices, or a cost the owner types. Starter ingredients, recipes and costs (2026 Lahore estimates) are included so margins show from day one.
- **Deals are real bundles.** A deal lists what it contains; selling one uses the stock of its contents, and its cost is the sum of their costs. A deal can't contain itself or another deal. Family Karahi Deal repriced 3199 → 2899 so it is cheaper than its parts ([ADR-005](docs/adr/005-deals-as-bundles.md)).
- **Safe orders.** Checkout saves the order, its lines (`order_items`, with price and cost at the time of sale) and all stock changes in **one transaction**. Receipt IDs are 10 characters, and a taken ID is retried instead of overwriting an older order. Old orders get `order_items` rows built from their saved items ([ADR-006](docs/adr/006-order-integrity.md)).

#### Screens
- **Kitchen** (replaces Inventory, PIN-gated): Ingredients, Recipes & Costs (price, cost and margin per item, recipe and deal editors, optional manual cost, "Make this a deal") and Dish Stock.
- Manage Menu: the opening stock field now means "count this item as units" (for ready-made items); new dishes start untracked.

#### Fixed (known issues from Phase 0)
- Receipt ID collision could silently overwrite an older order.
- Stock deduction was not in one transaction with the order.
- Menu, cost and recipes had nowhere to live.

#### Docs
- New: [02-scope](docs/02-scope.md), [03-architecture](docs/03-architecture.md), ADR-003 to ADR-006. ADR-002 marked accepted.

### Phase 1 — restaurant basics

#### Isolation from the original QuickBill ([ADR-001](docs/adr/001-separate-copy.md))
- Own Windows identity: company `QuickBill`, product `QuickBill Restaurant`, exe `quickbill_restaurant.exe`, window title "QuickBill Restaurant". Settings, menu, PIN and licence now live in `%APPDATA%\QuickBill\QuickBill Restaurant\`.
- Own installer `AppId` and setup file name (`QuickBillRestaurant_Setup_v1.0.0.exe`).
- Own licence salt. Licences issued for the original QuickBill no longer unlock this edition (new test in `test/license_test.dart`).
- The SQLite database is now stored in the app-support folder (`...\databases\quickbill.db`) instead of the working directory.

#### Restaurant look and menu
- Chilli red and saffron restaurant theme (`lib/utils/restaurant_theme.dart`) in place of the rose gold perfume theme. Perfume wording is gone from screens, receipts and PDFs.
- Restaurant starter menu: 26 items across Burgers, Biryani & Rice, Karahi & BBQ, Rolls & Sides, Drinks and Deals, from one shared list (`lib/data/default_menu.dart`). The two duplicated catalogs are gone. `catalog_version` 3 replaces any older catalog.
- Food icons for menu items.
- **Fonts are bundled** (Inter, Outfit, Roboto Mono, with OFL licences) and runtime downloading is off. Before this, the app fetched its fonts from the internet on first launch.

#### Order types and payments
- **Dine-in with a table picker**, Takeaway and Delivery, in one shared selector on the order panel, cart and bill screens. Checkout refuses a dine-in order with no table. Receipts, PDFs, QR codes and history show "Table N".
- Settings: number of dine-in tables (default 12).
- New payment method: **Online transfer** (JazzCash, Easypaisa, Raast, bank).
- New orders default to cash takeaway.

#### Selling rule ([ADR-002](docs/adr/002-stock-never-blocks-a-sale.md))
- **Stock never blocks a sale.** Items can always be added and billed, including untracked items and items showing 0. When an order needs more than the stock count, the cashier sees an amber warning instead of a refusal. The four duplicated blocking checks are replaced by one shared rule (`lib/services/stock_policy.dart`).

#### Docs
- README rewritten for the restaurant edition. CLAUDE.md updated.

#### Worth porting to the original QuickBill
- The database location fix above. The original still stores `quickbill.db` under `<working dir>\.dart_tool\sqflite_common_ffi\databases\`.
- Bundled fonts. The original also downloads Inter and Outfit at runtime, so a PC that has never been online shows fallback fonts.

### Phase 0 — discovery and setup
- Imported from QuickBill at commit `045f1fd`, without `private.key`, build output or the keygen.
- Added [docs/01-discovery.md](docs/01-discovery.md) and the licensing section of [docs/07-runbook.md](docs/07-runbook.md).
