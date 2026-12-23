# 03 — Architecture

How QuickBill Restaurant is put together: the offline app, and the optional AI layer that sits beside it.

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
  subgraph AI["AI layer (optional, needs internet)"]
    AG["Agent loop in the app<br/>13 read-only tools · 2 that file suggestions"]
    SRV["AI server (stateless relay)<br/>licence check · limits · metadata-only logs"]
    CL["Claude API"]
  end
  S -. aggregated numbers only .-> AG
  AG -- signed licence + question --> SRV --> CL
  AG -. pending suggestion .-> DB
  UI -. admin PIN + code check applies it .-> DB
```

Billing (left box) never waits on anything in the right box.

## Layers

| Layer | Files | Role |
|---|---|---|
| Screens / widgets | `lib/screens/*`, `lib/widgets/*` | Draw state and call providers. `app_shell.dart` switches between wide (≥900px, rail + order panel) and narrow (bottom bar) layouts. Kitchen and Manage are behind the admin PIN. |
| Providers | `lib/providers/*` | `ChangeNotifier`s created in `main.dart`. They keep the screens' view of data and call services. |
| Services | `lib/services/*` | All database work. `OrderService` (checkout transaction), `MenuRepository`, `KitchenRepository` (ingredients, recipes, deals, costs), `DatabaseHelper` (open, migrate, orders and dish-stock queries), `stock_policy.dart` (warnings). |
| Data | `lib/data/*` | Starter menu, starter ingredients/recipes/deals (seeded on fresh installs and on reset). |

## Database (version 9)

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
  ai_suggestions }o--o{ menu_items : "proposes deal or price"

  menu_items { text id PK  text name  real price  real cost  text category  text item_type  int is_active }
  ingredients { text id PK  text name  text unit  real current_stock  real low_stock_threshold  real cost_per_unit }
  recipe_items { text menu_item_id  text ingredient_id  real quantity }
  deal_items { text deal_id  text menu_item_id  int quantity }
  orders { text id PK  text dateTime  text orderType  text tableNumber  real grandTotal  text paymentMethod  text customerName  text items_json }
  order_items { int id PK  text order_id  text menu_item_id  text name  int quantity  real unit_price  real unit_cost  real line_total }
  stock_transactions { text id PK  text inventoryId  text type  real quantity  real newStock  text item_kind  text order_id }
  ai_log { int id PK  text created_at  text kind  text question  text tools  int steps  real cost_usd  text model  text outcome }
  ai_suggestions { text id PK  text type  text title  text details_json  text reason  text status  text created_at  text decided_at }
```

- Customer details live **only** in `orders`. `order_items`, `menu_items` and the ledger hold none, and the AI tools read only those tables plus order totals and times (see [06 — Security and privacy](06-security-privacy.md)).
- Migrations run in `onUpgrade` keyed on `DatabaseHelper.schemaVersion`. The steps from v7 on are in `lib/services/schema_v7.dart` to `schema_v9.dart` (v8 adds `ai_log` and `ai_suggestions`, v9 adds ledger indexes). Data saved by a newer version is refused and left as it was; the whole upgrade is one transaction.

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

See [docs/adr](adr/): 001 separate copy · 002 stock never blocks a sale · 003 menu in SQLite · 004 ingredients and one ledger · 005 deals as bundles · 006 order integrity · 007 agent loop in the app, thin server · 008 numbers from code · 009 model and effort · 010 the AI proposes, the owner approves · 011 counter suggestions in plain code. The AI design itself is in [04 — AI design](04-ai-design.md).
