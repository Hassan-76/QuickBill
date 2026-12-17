# 03 — Architecture

How QuickBill Restaurant is put together today (end of Phase 2), and where the AI parts will attach.

## Big picture

```mermaid
flowchart LR
  subgraph PC["Counter PC (works fully offline)"]
    UI["Flutter UI<br/>Menu · Checkout · Kitchen · History · Manage"]
    P["Providers<br/>Menu · Cart · Receipt · Inventory · Kitchen · Settings"]
    S["Services<br/>OrderService · MenuRepository · KitchenRepository · DatabaseHelper"]
    DB[("SQLite<br/>quickbill.db")]
    PREF[("SharedPreferences<br/>settings, PIN, tax rates")]
    LIC["license.key<br/>(Ed25519, machine-locked)"]
    UI --> P --> S --> DB
    P --> PREF
    UI -. startup + every bill .-> LIC
  end
  subgraph Later["Phase 3–4 (optional, needs internet)"]
    AG["Agent loop in the app<br/>read-only DB tools"]
    SRV["Owner's server (Vercel)<br/>licence check · limits · logs"]
    CL["Claude API"]
  end
  S -. aggregated numbers only .-> AG
  AG -- signed licence + question --> SRV --> CL
```

Billing (left box) never waits on anything in the right box.

## Layers

| Layer | Files | Role |
|---|---|---|
| Screens / widgets | `lib/screens/*`, `lib/widgets/*` | Draw state and call providers. `app_shell.dart` switches between wide (≥900px, rail + order panel) and narrow (bottom bar) layouts. Kitchen and Manage are behind the admin PIN. |
| Providers | `lib/providers/*` | `ChangeNotifier`s created in `main.dart`. They keep the screens' view of data and call services. |
| Services | `lib/services/*` | All database work. `OrderService` (checkout transaction), `MenuRepository`, `KitchenRepository` (ingredients, recipes, deals, costs), `DatabaseHelper` (open, migrate, orders and dish-stock queries), `stock_policy.dart` (warnings). |
| Data | `lib/data/*` | Starter menu, starter ingredients/recipes/deals (seeded on fresh installs and on reset). |

## Database (version 7)

```mermaid
erDiagram
  categories ||--o{ menu_items : groups
  menu_items ||--o{ recipe_items : "made from"
  ingredients ||--o{ recipe_items : "used in"
  menu_items ||--o{ deal_items : "deal contains"
  orders ||--|{ order_items : has
  menu_items ||--o{ order_items : "sold as"
  menu_items ||--o| inventory : "dish-level count"
  inventory ||--o{ stock_transactions : "item_kind = menu_item"
  ingredients ||--o{ stock_transactions : "item_kind = ingredient"
  orders ||--o{ stock_transactions : "order_id"

  menu_items { text id PK  text name  real price  real cost  text category  text item_type  int is_active }
  ingredients { text id PK  text name  text unit  real current_stock  real low_stock_threshold  real cost_per_unit }
  recipe_items { text menu_item_id  text ingredient_id  real quantity }
  deal_items { text deal_id  text menu_item_id  int quantity }
  orders { text id PK  text dateTime  text orderType  text tableNumber  real grandTotal  text paymentMethod  text customerName  text items_json }
  order_items { int id PK  text order_id  text menu_item_id  text name  int quantity  real unit_price  real unit_cost  real line_total }
  stock_transactions { text id PK  text inventoryId  text type  real quantity  real newStock  text item_kind  text order_id }
```

- Customer details live **only** in `orders`. `order_items`, `menu_items` and the ledger hold none, and the Phase 4 AI tools will read only those tables plus order totals and times.
- Migrations run in `onUpgrade` keyed on `DatabaseHelper.schemaVersion`. v7's steps are in `lib/services/schema_v7.dart`; the whole upgrade is one transaction.

## Checkout flow

```mermaid
sequenceDiagram
  participant C as Cashier
  participant B as BillScreen
  participant L as LicenseService
  participant O as OrderService
  participant DB as SQLite
  C->>B: Generate & Print
  B->>B: dine-in needs a table; stock shortfall → amber warning (never blocks)
  B->>L: checkSavedLicense()
  B->>O: placeOrder(receipt)
  O->>DB: BEGIN
  O->>DB: INSERT orders (abort on duplicate id)
  O->>DB: INSERT order_items (price + cost now)
  O->>DB: expand deals → dish stock (clamp 0) + ingredient stock (may go < 0)
  O->>DB: INSERT stock_transactions (order_id)
  O->>DB: COMMIT
  Note over O,DB: duplicate id → rollback, new id, retry (max 5)
  O-->>B: saved receipt
  B->>B: refresh stock, clear cart, show receipt
```

## Where things live on disk (Windows)

| What | Where |
|---|---|
| Database | `%APPDATA%\QuickBill\QuickBill Restaurant\databases\quickbill.db` |
| Settings, PIN hash, tax rates | `%APPDATA%\QuickBill\QuickBill Restaurant\shared_preferences.json` |
| Licence | `%APPDATA%\QuickBill\QuickBill Restaurant\license.key` |
| Fonts | Bundled in the app (`assets/google_fonts/`), no downloads |

## Decisions

See [docs/adr](adr/): 001 separate copy · 002 stock never blocks a sale · 003 menu in SQLite · 004 ingredients and one ledger · 005 deals as bundles · 006 order integrity. ADRs for the AI layer (agent loop in the app, numbers from code, PIN approval, model choice, plain-code counter suggestions) come with Phases 3–4.
