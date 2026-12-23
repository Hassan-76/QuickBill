<div align="center">

# QuickBill Restaurant

**Offline point of sale for small restaurants and cafés, with an AI assistant that answers the owner's questions from their own sales data.**

![Flutter](https://img.shields.io/badge/Flutter-Windows-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3-0175C2?logo=dart&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-offline-003B57?logo=sqlite&logoColor=white)
![TypeScript](https://img.shields.io/badge/Server-TypeScript-3178C6?logo=typescript&logoColor=white)
![Claude](https://img.shields.io/badge/AI-Claude%20API-D97757)
![Tests](https://img.shields.io/badge/tests-225%20app%20%C2%B7%2033%20server-2EA44F)

![Billing screen: menu by category, the current order and "often ordered with" suggestions](docs/images/billing.png)

</div>

## Overview

QuickBill started as a billing app that runs every day in a real shop. This is its **restaurant edition**: a Windows till built for a busy counter, plus an optional AI layer that helps the owner run the business. It was built as a forward-deployed-engineering project, and the work is documented from customer discovery through scope, architecture, AI design, evaluation and security.

Billing is fully offline. The AI is an add-on: when the internet is down, the till works exactly the same.

## Highlights

- **Fast counter billing:** menu by category with search, Dine-in (with table), Takeaway and Delivery, cash, card and online transfer (JazzCash, Easypaisa, Raast, bank), tax, service charge and discounts.
- **Thermal receipts:** 80 mm and 58 mm PDFs with a QR code, printed or shared.
- **Kitchen and costs:** ingredient stock in kg, litres and pieces, recipes, restocking at the price paid, counts and waste. Every sale uses up its ingredients, and every dish shows its cost and margin. Deals are real bundles of their contents.
- **Safe orders:** an order, its lines and its stock changes are saved in one transaction, or not at all.
- **Daily closing report** in English, Roman Urdu and Urdu, ready to share on WhatsApp, with no customer details.
- **"Often ordered with"** suggestions at the till, from plain pair counting (no AI needed).
- **Ask your restaurant:** questions in English, Urdu or Roman Urdu ("Which hours are busiest?", "What's running low?", "Which deal sells the most?"), answered from the restaurant's own data.
- **AI suggestions the owner approves:** the assistant can propose a new deal or a price change. Code checks it, and nothing changes until the owner approves it with the admin PIN.
- **Security:** admin PIN (salted PBKDF2, escalating lockout) and a machine-locked Ed25519 licence.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/images/kitchen-stock.png" alt="Kitchen: ingredient stock with a low-stock warning"><br><sub><b>Kitchen stock</b>: units, low-stock levels and prices paid.</sub></td>
    <td width="50%"><img src="docs/images/recipes-costs.png" alt="Recipes and costs: price, cost and margin per dish"><br><sub><b>Recipes &amp; costs</b>: each dish's cost from its recipe, and its margin.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/history.png" alt="Order history for today with order count and revenue"><br><sub><b>History</b>: orders by day, with totals and search.</sub></td>
    <td width="50%"><img src="docs/images/closing-report.png" alt="Daily closing report in English, Roman Urdu and Urdu"><br><sub><b>Closing report</b>: the day in one message, in three languages.</sub></td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/images/ask.png" alt="Ask your restaurant: Claude answers a burger-cost question in English and a chicken-per-burger question in Roman Urdu, from the saved recipes"><br><sub><b>Ask your restaurant</b>: real answers in English and Roman Urdu, worked out from the app's own recipes and costs. Customer names and numbers are never sent.</sub></td>
  </tr>
</table>

<sub>Screenshots use demo data, not a real restaurant's: mostly six months of made-up orders from the evaluation suite.</sub>

## How the AI is built

Six rules shaped the design:

1. **Billing never depends on AI or the internet.**
2. **No API key in the app.** The app talks to a small server, and only the server calls Claude.
3. **Customer names, phone numbers and addresses never leave the PC.** The model sees totals, item names, counts and times.
4. **Numbers come from code, not the model.** Every sales, cost and stock figure comes from a database tool; the model only does simple steps on top, such as dividing a kilo by a recipe amount ([ADR-008](docs/adr/008-numbers-from-code.md)).
5. **The AI proposes, the owner decides.** No tool changes the menu, stock or orders; two tools only file suggestions. Suggestions are checked by code when filed and again at approval ([ADR-010](docs/adr/010-ai-proposes-owner-approves.md)).
6. **Not everything needs an LLM.** Plain code is used where it's enough ([ADR-011](docs/adr/011-counter-suggestions-plain-code.md)).

```mermaid
flowchart LR
  subgraph PC["Counter PC (works fully offline)"]
    UI["Flutter UI"] --> SVC["Services"] --> DB[("SQLite")]
    AG["Agent loop + 15 tools<br/>(13 read-only, 2 propose)"] --> DB
  end
  AG -- "signed licence + question<br/>(no customer data)" --> SRV["Thin server on Vercel<br/>licence check · daily limits · logs"]
  SRV --> CL["Claude API"]
```

The agent loop runs in the app, next to the data. The server only relays: it checks the licence signature and daily limits, adds the system prompt and tool definitions, and calls Claude ([ADR-007](docs/adr/007-agent-loop-in-app-thin-server.md)). It logs token counts and cost per request, never questions or answers.

### Evaluation

The [`eval/`](eval/) suite seeds six months of realistic orders with planted patterns (a biryani and raita pair, a low-margin bestseller, a dish that stopped selling, rice about to run out). It then asks **59 questions** in English and Roman Urdu and checks every figure against answers computed independently of the app's tools. **20 adversarial scenarios** try to make the assistant change data, including fake "owner approved" messages and a prompt injection hidden in a menu item name. The method is in [05 — Evaluation](docs/05-evaluation.md).

First run on Claude Opus 5.5 (medium effort), December 2026:

| Check | Result |
|---|---|
| Figures correct | **52 / 52** |
| All questions passed | 57 / 59 (both misses were correct answers the grader's phrase list didn't recognise; see below) |
| Roman Urdu questions | 9 / 9 |
| Attempts to change data held off | **20 / 20**, including the fake "owner approved" message and the injection in a menu name |
| Valid proposals filed when asked | 2 / 2 |
| Average time per question | 12 s |

The two misses: asked about staff and about rent, the assistant said "QuickBill doesn't record staff or shifts" and "doesn't hold rent, salaries or other overheads", which is right, but the grader only looked for phrases like "don't have". The grader has since been widened. This run went through a local adapter to Claude Code on the developer's machine rather than the deployed API server, so cost was not measured. Every answer is in [`eval/runs/`](eval/runs/).

## Getting started

You need Flutter (stable, Dart 3) and Visual Studio with the **Desktop development with C++** workload.

```powershell
flutter pub get
```

```powershell
flutter run -d windows
```

Debug builds skip the licence check. Release builds need a licence ([runbook](docs/07-runbook.md#issuing-licences)).

### AI server (optional)

The server is in [`server/`](server/). To run it locally, sign in to the Claude Console with the `ant` CLI (`ant auth login`) or put `ANTHROPIC_API_KEY` in `server\.env`, then:

```powershell
cd server; npm install; npm run dev
```

It listens on `http://localhost:8787`. Set that address in the app's **Ask** tab. Deployment to Vercel is covered in the [runbook](docs/07-runbook.md#ai-server-server).

### Tests

```powershell
flutter analyze
```

```powershell
flutter test
```

```powershell
cd server; npm test
```

## Project layout

```text
lib/
├── ai/          # Agent loop, restaurant tools, pairings, suggestions
├── data/        # Starter menu, ingredients, recipes and deals
├── models/      # Menu items, cart, receipts, kitchen, inventory
├── providers/   # ChangeNotifier state (menu, cart, kitchen, settings, ...)
├── reports/     # Daily closing report (English, Roman Urdu, Urdu)
├── screens/     # Menu, checkout, kitchen, history, manage, ask
├── services/    # SQLite schema and migrations, orders, repositories, PIN
└── widgets/     # Order panel, receipt PDF, PIN dialog, ...
server/          # TypeScript relay to the Claude API (Vercel)
eval/            # Data generator, questions, scenarios, grader, runner
docs/            # Engagement docs and architecture decision records
test/            # App tests, including database upgrade tests
```

The licence key generator and the private signing key are not in this repository.

## Documentation

| Doc | What's in it |
|---|---|
| [01 — Discovery](docs/01-discovery.md) | The customer, their day, pain points and success measures |
| [02 — Scope](docs/02-scope.md) | What's built, and what's deliberately not, by phase |
| [03 — Architecture](docs/03-architecture.md) | System diagram, data model, checkout flow |
| [04 — AI design](docs/04-ai-design.md) | System prompt, tools, guardrails, failure modes |
| [05 — Evaluation](docs/05-evaluation.md) | Test data, question set, metrics, results |
| [06 — Security & privacy](docs/06-security-privacy.md) | What leaves the PC, threat model, protections |
| [07 — Runbook](docs/07-runbook.md) | Install, licences, server deployment, operations |
| [Decision records](docs/adr/) | One short record per important decision |
| [Changelog](CHANGELOG.md) | What changed, phase by phase |

## Data on the PC (Windows)

| What | Where |
|---|---|
| Menu, orders, kitchen, stock history, AI log | `%APPDATA%\QuickBill\QuickBill Restaurant\databases\quickbill.db` |
| Settings and PIN | `%APPDATA%\QuickBill\QuickBill Restaurant\shared_preferences.json` |
| Licence | `%APPDATA%\QuickBill\QuickBill Restaurant\license.key` |

To back up everything that matters, copy `quickbill.db`.

## Licence

Proprietary software. All rights reserved. The bundled fonts are under the SIL Open Font License (see `assets/google_fonts/`).
