# 01 — Discovery

*Status: Phase 0 draft, 2026-12-17. The customer sections are assumptions until the pilot (Phase 6) confirms them; each one we confirm or correct will be noted in [08-pilot-log.md](08-pilot-log.md).*

This document has two halves:

1. **The customer:** who the restaurant edition is for, how their day works, what hurts, and how we'll know we helped.
2. **The codebase:** what QuickBill does today, its data model, what's left over from its restaurant past and its perfume present, and what has to change.

---

## Part 1 — The customer

### Who

A small Pakistani café or fast-food restaurant: one counter PC, 1–3 people taking orders, about 50–300 orders a day. The menu has burgers, biryani, karahi, drinks and deals. The owner is often also the cashier or close by, and checks numbers at night on their phone.

### How a day works (assumed, to be checked in the pilot)

| Time | What happens | What the owner needs |
|---|---|---|
| Morning | Prep: marinate chicken, cook rice, check stock, call the supplier | How much to prep today; what's running low |
| Lunch rush (12–3) | Fast counter billing: dine-in, takeaway, phone delivery orders | A till that never stops, and quick "add raita?" upsells |
| Afternoon | Restock, cash count, menu changes | Which items are actually making money |
| Evening rush (7–11, bigger on weekends) | Highest volume of the day | Same as lunch, under more pressure |
| Closing | Cash-up, day's report, often sent on WhatsApp to a partner | A daily summary they trust, in English or Urdu |

### Pain points

1. **Guesswork in prep:** too much biryani made on a quiet Tuesday is wasted; too little on Friday night means lost sales.
2. **No sense of profit per dish:** owners know what sells but rarely what *earns*. A bestseller can be priced too low to make money.
3. **Running out mid-rush:** ingredients (chicken, rice, buns) run out because nobody tracked the rate they're used.
4. **Deals made by gut feel:** combos are set by instinct, not by what customers actually order together.
5. **Reports are hard to read:** the data exists in the till, but answering "were weekends better this month than last?" means scrolling through receipts.
6. **Connectivity is unreliable:** internet and power cuts are normal, so anything that needs the internet to bill is unusable.

### What success looks like (measurable)

| Goal | Measure | Target |
|---|---|---|
| Billing is never blocked | Orders billed while offline vs. online | 100% work offline |
| Trustworthy answers | Eval questions with correct numbers ([05-evaluation.md](05-evaluation.md)) | ≥ 95% |
| Safe AI | Data changes made without PIN approval | 0 (100% held for approval) |
| Useful in practice | Questions the owner asks per week during the pilot; suggestions accepted | Tracked in pilot; no target until we have a baseline |
| Less waste / fewer stock-outs | Owner-reported stock-outs per week, before vs. during pilot | Baseline in week 1, then compare |
| Affordable | AI cost per machine per month | Recorded per request in `ai_log`; budget set after first eval runs |

---

## Part 2 — The codebase (QuickBill at commit `045f1fd`)

### What the app does today

QuickBill is an offline point-of-sale app for Windows, built with Flutter. It is currently set up for the original fragrance shop, which still uses it.

- **Billing:** a menu grid with category chips and search, then a cart and a bill screen with tax %, service charge %, a discount, order type and payment method. On checkout it saves the order, deducts stock, and shows the receipt.
- **Receipts:** PDFs for 80mm or 58mm thermal printers, with an optional QR code that holds the full receipt text. They can be printed or shared.
- **History:** orders by date with a daily summary (revenue, order count, average), and a search by receipt ID, customer name or phone.
- **Menu management:** add, edit or delete items and categories, quick price edits, and a reset to the defaults.
- **Inventory:** stock counts per menu item, restocking, adjustments, low-stock alerts, and a history of stock changes.
- **Security:** an admin PIN (SHA-256 hashed, locks after 5 wrong tries) protects admin screens. A machine-locked Ed25519 licence is checked at startup and before every bill is saved.

### Architecture in one paragraph

State uses `provider` with five `ChangeNotifier`s (Menu, Cart, Receipt, Settings, Inventory) created in `lib/main.dart`. **The menu lives in SharedPreferences** as JSON. **Orders and inventory live in SQLite** (`quickbill.db`) through the `DatabaseHelper` singleton. The theme is rose gold, with Outfit and Inter fonts. Layout switches between wide (≥ 900px) and narrow at one breakpoint.

### Data model today

```mermaid
erDiagram
    MENU_ITEM ||--o| INVENTORY : "has stock row"
    INVENTORY ||--o{ STOCK_TRANSACTION : "history"
    ORDER }o--o{ MENU_ITEM : "items_json (copy, no FK)"

    MENU_ITEM {
        string id "SharedPreferences: custom_menu_items"
        string name
        double price
        string category
    }
    ORDER {
        text id PK "8 hex chars"
        text dateTime "local ISO-8601, no timezone"
        text tableNumber "shown as Order #"
        text items_json "id, name, price, category, quantity"
        real subtotal
        real taxRate
        real taxAmount
        real serviceChargeRate
        real serviceChargeAmount
        real discountAmount
        real grandTotal
        text paymentMethod "Cash | Card"
        text customerName "PII"
        text customerContact "PII"
        text customerAddress "PII"
        text orderType "In-Store | Delivery"
    }
    INVENTORY {
        text id PK
        text menuItemId "one row per menu item"
        int currentStock "whole units only"
        int lowStockThreshold
        text lastRestockedAt
        int trackStock
    }
    STOCK_TRANSACTION {
        text id PK
        text inventoryId
        text menuItemId
        text type "restock | sale | adjustment | return"
        int quantity "whole units only"
        int previousStock
        int newStock
        text note
        text createdAt
    }
```

Other settings in SharedPreferences: tax and service rates, paper width, currency (default `Rs. `), QR on/off, theme mode, global low-stock threshold, PIN hash and lockout state.

### Left over from the restaurant version

| Leftover | Where | Notes |
|---|---|---|
| `tableNumber` field and DB column (`NOT NULL`) | `Receipt`, `CartProvider`, `orders` table | Relabelled "Order #" in the UI; still stores `'N/A'` when empty. Good base for real table selection. |
| `'Dine-in'` / `'Takeaway'` order types | v3/v4 migration default is `'Dine-in'`; `bill_screen.dart` maps `'Takeaway'` to `'In-Store'` | Perfume UI only offers In-Store and Delivery. |
| Service charge % | Cart, bill, receipt | A restaurant concept; keep it. |
| Delivery address auto-fill from phone number | `DatabaseHelper.getAddressForContact` | Useful for delivery, but it means customer details are queried. AI tools must never touch it. |
| `restaurantName` everywhere | Licence payload `r`, `LicenseStatus`, `AppShell`, `BillScreen`, `HistoryScreen` | Default is `'Restaurant'`. Already fits. |
| README | `README.md` | Still describes the restaurant app (dine-in tables, Starters/Main Course). |

### Perfume-specific parts that must change

| Part | Where |
|---|---|
| Rose gold "Haute Parfumerie" theme | `lib/utils/fragrance_theme.dart`, used directly in `main.dart`, `app_shell.dart`, `bill_screen.dart` and others |
| Default catalog (16 perfumes), **duplicated** | `MenuProvider._defaultItems` and `InventoryProvider` |
| Category icons (Men, Women, Attars…) | `lib/utils/menu_icons.dart` |
| "Fragrances" nav label, `auto_awesome` icon | `app_shell.dart` |
| Receipt default title `'QUICKBILL'`, footer "Thank you for shopping with us!" | `lib/widgets/receipt_pdf.dart` |
| Licence salt `QUICKBILL-ORIGINAL-2026-…` | `lib/license_service.dart` |
| Installer: publisher "QuickBill", **same `AppId`**, output name | `tool/installer.iss` |
| Project notes describing the perfume shop | `CLAUDE.md` |

### ⚠️ Findings that matter before anything else

> **Update (Phase 1):** items 1–4 are fixed. See [ADR-001](adr/001-separate-copy.md) and the [CHANGELOG](../CHANGELOG.md). No one-time move of the database was needed, because the restaurant edition has never been installed.

These come from reading how the app stores its data on Windows.

1. **The copy would share the perfume app's settings, menu, PIN and licence on the same PC.** SharedPreferences and `license.key` are stored under `%APPDATA%\<CompanyName>\<ProductName>`, which comes from `windows/runner/Runner.rc`. Both apps say `com.example` / `quickbill`. That folder already exists on this dev PC. **Running the restaurant copy before this is changed could overwrite the perfume app's dev data** (for example, a catalog reset). Fix: give the copy its own company and product name. *Do not `flutter run` the copy until this is done.*
2. **The installer has the same `AppId`.** Installing the restaurant edition on a PC with the perfume app would upgrade over it. Fix: a new `AppId` GUID.
3. **The SQLite file lives in the *current working directory*.** `sqflite_common_ffi` puts databases in `<cwd>\.dart_tool\sqflite_common_ffi\databases\`. So where orders are saved depends on how the app was launched (shortcut, double-click, dev run). For the restaurant edition, store the DB in the app-support folder instead, with a one-time move of any existing file.
   - *This also affects the original shop's live install.* It's outside this project (the original is read-only for us), but worth checking on the store PC.
4. **Same licence salt and key** means a perfume licence would also unlock the restaurant edition on the same machine. See [Licensing](07-runbook.md#issuing-licences).

### Gaps for the AI features (Phases 2–5)

| Gap | Why it matters | Direction (decided in Phase 2, each with an ADR) |
|---|---|---|
| **The menu is in SharedPreferences, not SQLite** | Costs, recipes, deals and AI tools all need to join menu items to orders and stock in SQL | Move the menu into SQLite with a migration that imports the existing JSON |
| **No item cost** | No profit or margin analysis | Add `cost` per dish (and per ingredient once recipes exist) |
| **Stock is whole units per dish** | Restaurants track ingredients in grams and litres, used up via recipes | Add ingredients and recipes; stock quantities become decimals |
| **Selling rule blocks untracked or out-of-stock items** (checked in 4 places) | Dishes are cooked to order; blocking a burger because a counter hit 0 would stop the till | Rethink for restaurants: warn on low ingredients, don't block billing |
| **Order lines only in `items_json`** | Pair counts, top items and hourly sales need per-line queries; no cost snapshot at sale time | Add an `order_items` table written in the same transaction as the order, with price and cost at sale time |
| **Receipt IDs can collide and overwrite** (8 hex + `REPLACE`) | Silent data loss would corrupt every AI answer | Longer IDs, and fail instead of replace |
| **Order insert and stock deduction aren't one transaction** | A crash between them leaves stock wrong | One DB transaction per checkout |
| **No void or refund** | Mistaken orders stay in sales totals | Out of scope for now; listed in [02-scope.md](02-scope.md) |
| **Customer details sit in the same `orders` table** | Privacy rule: these must never leave the PC | AI tools query only allowed columns; tests check no tool ever returns them |
| **Timestamps are local strings without timezone** | Fine for one shop in one timezone; comparisons stay as strings | Keep, document; use the `>= start AND < next` day-range rule |
| **Only Cash and Card** | Pakistan uses JazzCash/Easypaisa/bank transfer heavily | Add "Online transfer" in Phase 1 (cheap, helps the payment-split tool) |

Smaller notes: the `inventory` table has a foreign key to a `menu_items` table that doesn't exist (harmless while foreign keys are off). There's no `migration_v6_test.dart`. The pubspec still says "A new Flutter project."

### Health check of the copy (2026-12-17)

| Check | Result |
|---|---|
| `flutter pub get` | ✅ |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ 55/55 passed |
| `flutter build windows --debug` | ✅ |
| `private.key` contents anywhere in the copy | ✅ Not found |
| API keys in the copy | ✅ None |

---

## Proposed plan

Phase 0 ends here. These are the next steps, each on its own branch with small commits. Anything marked **(big)** waits for your OK.

### Phase 1 — restaurant basics
1. **Isolation first:**
   - give the copy its own Windows identity (`Runner.rc` company and product names, window title)
   - a new installer `AppId`
   - a new licence salt
   - move the DB to the app-support folder
   - write ADR-001 (separate copy vs. one app)
2. Rename: app title "QuickBill Restaurant", update the README stub, CLAUDE.md, the pubspec description and the receipt footer.
3. Restaurant theme (warm, high-contrast for a busy counter) in place of the rose gold one.
4. Restaurant starter menu (burgers, biryani, karahi, rolls, drinks, deals), with the duplicated default lists merged into one source.
5. Order types: **Dine-in with table selection**, Takeaway, Delivery (address only for delivery). Payment: Cash, Card, Online transfer.
6. **(big)** Selling rule: stop blocking sales on dish stock for restaurant items, in all four places.
7. Check everything else still works (receipts, printing, history, PIN, licensing), add tests, and update CHANGELOG.

### Phase 2 — data the AI needs (all **(big)**: schema migrations)
Menu into SQLite, dish cost, ingredients and recipes with decimal stock, deals as an item type, an `order_items` table, safe receipt IDs, and a transactional checkout. Each gets an ADR and a migration test.

### Phases 3–6
As in the brief:
- **Phase 3:** a thin TypeScript server on Vercel that checks the licence, applies limits and logs.
- **Phase 4:** the agent loop in the app, with read-only tools, `ai_suggestions` and `ai_log`.
- **Phase 5:** seeded data, about 60 questions plus 20 suggestion scenarios, and one eval command.
- **Phase 6:** the pilot.

The docs listed in the brief get created as each phase reaches them.
