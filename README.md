# QuickBill Restaurant

An **offline point-of-sale app for small restaurants and cafés**, built with Flutter for Windows. An **optional AI assistant** is planned that helps the owner run the business: it answers questions about sales, suggests deals and plans prep, and never touches billing.

QuickBill already runs in a real fragrance store. This repository is the restaurant edition, built as a forward-deployed-engineering portfolio project. The customer discovery, scope, architecture, AI design, evaluation and pilot are all documented below.

> **Status:** Phase 1 (restaurant basics) is in progress. The AI layer comes in Phases 3–5. See the [plan](docs/01-discovery.md#proposed-plan) and the [CHANGELOG](CHANGELOG.md).
>
> *Screenshot coming once the restaurant UI is finished.*

## Ground rules

1. **Billing never depends on AI or the internet.** With no connection, the till works fully and the AI features show an offline state.
2. **No API key in the app.** The app talks to a small server we own, and only the server calls Claude.
3. **Customer names, phone numbers and addresses never leave the PC.**
4. **Numbers come from code, not the model.** The AI explains figures returned by database tools and never invents them.
5. **The AI never changes data.** It creates suggestions, and the owner approves each one with the admin PIN.
6. **Not everything needs an LLM.** Plain code is used where it's enough, for example the "often ordered with" counter suggestions.

## Features today

- **Fast counter billing:** a category grid with search and a cart with tax, service charge and discount.
- **Order types:** **Dine-in with table selection**, Takeaway and Delivery, the last with a delivery address that auto-fills for returning customers.
- **Payments:** Cash, Card and Online transfer (JazzCash, Easypaisa, Raast, bank).
- **Thermal receipts:** 80mm and 58mm PDFs with an optional QR code, which can be printed or shared.
- **History:** orders by day with a daily summary and search.
- **Menu management:** a restaurant starter menu (burgers, biryani, karahi, rolls, drinks, deals) that can be fully edited.
- **Kitchen:** ingredient stock (kg, L, pieces), recipes, restocking with the price paid, counts and waste, with a full history. Every sale uses up its ingredients.
- **Cost and margin:** each dish's cost from its recipe (or typed in), and its margin. Deals are real bundles: they use their contents' stock and add up their cost.
- **Safe orders:** each order, its lines (with price and cost at that moment) and its stock changes are saved together or not at all; an older order can never be overwritten.
- **Security:** an admin PIN (SHA-256 hashed, locks after 5 wrong tries) and a machine-locked Ed25519 licence.
- **Fully offline:** SQLite storage and bundled fonts. Nothing is downloaded at runtime.

## Run it

You need Flutter (stable) and Visual Studio with the "Desktop development with C++" workload.

```powershell
flutter pub get
```

```powershell
flutter run -d windows
```

Debug builds skip the licence check. Release builds need a licence; see [Issuing licences](docs/07-runbook.md#issuing-licences).

### Check it

```powershell
flutter analyze
```

```powershell
flutter test
```

```powershell
flutter build windows --release
```

The server (`server/`) and the evaluation suite (`evals/`) will be added in Phases 3 and 5, with their own run instructions.

## Where data is stored (Windows)

| What | Where |
|---|---|
| Menu, orders, ingredients, recipes, stock history | `%APPDATA%\QuickBill\QuickBill Restaurant\databases\quickbill.db` |
| Settings, PIN | `%APPDATA%\QuickBill\QuickBill Restaurant\shared_preferences.json` |
| Licence | `%APPDATA%\QuickBill\QuickBill Restaurant\license.key` |

To back up the menu and sales, copy `quickbill.db`. These paths are separate from the original QuickBill app, so both can be installed on the same PC ([ADR-001](docs/adr/001-separate-copy.md)).

## Documentation

| Doc | What's in it |
|---|---|
| [01 — Discovery](docs/01-discovery.md) | The customer, their day, pain points, success measures; what the codebase does today and what has to change |
| [02 — Scope](docs/02-scope.md) | What we're building and deliberately not building, by phase |
| [03 — Architecture](docs/03-architecture.md) | System diagram, data model, checkout flow |
| [ADRs](docs/adr/) | One record per important decision |
| [04 — AI design](docs/04-ai-design.md) | System prompt, tools, guardrails, failure modes |
| [05 — Evaluation](docs/05-evaluation.md) | Method, test data, metrics, results per run |
| [06 — Security & privacy](docs/06-security-privacy.md) | What leaves the PC, threat model, protections |
| [07 — Runbook](docs/07-runbook.md) | Install, licences, deployment, rollback, offline checklist |
| 08 — Pilot log | *(Phase 6)* Notes from a real restaurant |
| 09 — Case study | *(End)* The portfolio write-up |

## Project layout

```text
lib/
├── main.dart                 # Startup: DB location, offline fonts, licence gate, theme
├── license_service.dart      # Machine code + Ed25519 licence verification
├── data/                     # Starter menu, starter ingredients/recipes/deals
├── models/                   # MenuItem, CartItem, Receipt, order options, inventory, kitchen
├── providers/                # Menu, Cart, Receipt, Settings, Inventory, Kitchen
├── screens/                  # Menu, bill, receipt, history, kitchen, inventory, manage menu
├── services/                 # DatabaseHelper + schema, OrderService, Menu/Kitchen repositories, PinService
├── utils/                    # RestaurantTheme, menu icons
└── widgets/                  # Order panel, order type selector, receipt PDF, PIN dialog
assets/google_fonts/          # Bundled Inter, Outfit, Roboto Mono (+ OFL licences)
docs/                         # FDE-style engagement docs and ADRs
tool/installer.iss            # Inno Setup installer script
```

The licence keygen and the private signing key are **not** in this repository. They stay with the original QuickBill project.

## Licence

Proprietary software. All rights reserved. The bundled fonts are under the SIL Open Font License (see `assets/google_fonts/`).
