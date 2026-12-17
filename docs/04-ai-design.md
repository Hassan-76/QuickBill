# 04 — AI design

How the AI features work, what the model may and may not do, and how each one fails safely. Security and data rules are in [06-security-privacy](06-security-privacy.md); the decisions behind this design are ADR-007 to ADR-011.

## The features

| Feature | Where | Uses AI? | Works offline? |
|---|---|---|---|
| **Ask your restaurant**: questions in English, Urdu or Roman Urdu | Ask tab (admin PIN) | Yes | No; billing is unaffected |
| **Suggestions**: new deals and price changes the AI proposes | Ask → Suggestions | Proposals only | Approving: yes |
| **Often ordered with**: chips under the cart | Checkout / cart | No, plain counting ([ADR-011](adr/011-counter-suggestions-plain-code.md)) | Yes |
| **Prep forecast, menu analysis, reorder list** | Through Ask (tools) | AI explains, code computes | No |
| **Daily closing report** with WhatsApp share | History → report icon | No | Yes |

The rule of thumb is: **code computes, the model explains** ([ADR-008](adr/008-numbers-from-code.md)). Where a fixed rule does the job (counter suggestions, closing report) no model is involved at all.

## How a question is answered

```mermaid
sequenceDiagram
  participant O as Owner
  participant A as App (Assistant)
  participant DB as Local SQLite
  participant S as Our server
  participant C as Claude API
  O->>A: "Is hafte kitni biryani biki?"
  A->>S: licence + context (date, currency) + conversation
  S->>C: system prompt + 15 tools + conversation
  C-->>S: tool_use find_menu_items("biryani")
  S-->>A: assistant content (unchanged)
  A->>DB: run tool (read only)
  A->>S: conversation + tool_result
  S->>C: ...
  C-->>S: tool_use top_items(...)
  S-->>A: ...
  A->>DB: run tool
  A->>S: conversation + tool_result
  S->>C: ...
  C-->>S: text answer
  S-->>A: answer
  A-->>O: answer + "Checked: find menu items, top items"
```

- The **loop runs in the app** (`lib/ai/assistant.dart`). The server is stateless: it checks the licence and limits, adds its own system prompt and tools, and relays one model call per request ([ADR-007](adr/007-agent-loop-in-app-thin-server.md)).
- Assistant content goes back to the server **exactly as received** (thinking and fallback blocks included), as the API requires.
- Today's date, weekday, time, currency and restaurant name are sent in a `<context>` block fixed for the conversation, so the system prompt stays byte-identical and cached.
- At most 8 model calls per question. A failed turn (error, refusal, too many steps) is removed from the conversation so the next question starts clean. Conversations reset after 40 messages.
- Every run is written to `ai_log` on the PC: question, tools used, steps, tokens, cost, outcome and time. Nothing from it is sent anywhere.

## The tools

All run in the app against local SQLite (`lib/ai/restaurant_tools.dart`). Names and inputs must match `server/src/agent-config.ts`; a test compares the two lists.

| Tool | Answers | Notes |
|---|---|---|
| `sales_summary` | Orders, revenue, average bill, discounts, tax, gross profit | Profit only over items whose cost was known at sale |
| `top_items` | Best/worst by quantity, revenue or profit, per category | Unsold items count as zero, so "slowest sellers" finds them |
| `sales_by_time` | By hour, weekday (with days-in-period and per-day average) or date | |
| `compare_periods` | Period A vs B, change and %, biggest movers | |
| `find_menu_items` | Matches "biryni", "ZINGER", partial names | Edit distance for typos; the model is told to use it before guessing |
| `item_details` | Price, cost and where it comes from, margin, recipe, deal contents, sales, last sold | |
| `stock_status` | Ingredient stock, daily use, days left | Negative stock flagged as unrecorded usage/deliveries |
| `order_mix` | Order types and payment methods | |
| `deal_performance` | Deal sales, saving vs separate, margin now | |
| `ordered_together` | Item pairs with lift and confidence; already-in-a-deal flag | Same counting as the counter chips |
| `prep_forecast` | Expected dishes for a date and the ingredients needed | Same weekday, last 4 weeks; deals expanded into dishes; says how many weeks it used |
| `menu_analysis` | Stars, workhorses, puzzles, dogs; unsold; unknown cost | Classic menu engineering: 70% popularity rule, weighted average margin |
| `reorder_list` | What to buy to cover N days, with cost | buy = daily use × days + low level − stock, rounded up |
| `propose_deal` | Files a deal suggestion | Only files; see below |
| `propose_price_change` | Files a price suggestion | Only files; see below |

Bad input (impossible dates, unknown items, unknown tools) comes back to the model as an error result with a plain reason, so it can correct itself instead of guessing.

## Changes: propose, check, approve

Ground rule 5 says the AI never changes data. The two `propose_*` tools write a **pending** row in `ai_suggestions` and nothing else ([ADR-010](adr/010-ai-proposes-owner-approves.md)).

1. **Checked by code when filed.** A deal must have 2+ different dishes, no deals inside, cost the customer less than its parts but not more than 40% less, and sell above its known cost. A price change must stay within 30% and above cost. At most 20 suggestions can wait. A refused proposal goes back to the model with the reasons.
2. **The owner sees code-computed figures** (contents, separate price, saving, cost, margin), plus warnings such as a thin margin or unknown cost.
3. **Approval needs the admin PIN.** With no PIN set, the owner must create one first.
4. **Checked again at approval** against today's data. If the owner changed that price meanwhile, the suggestion is marked failed and nothing changes.
5. **Applied in one transaction**, with a guard so it can't be applied twice.

## The system prompt, in short

Kept on the server (`server/src/agent-config.ts`) so it can be fixed without an app update.

- Every number must come from a tool result; if no tool gives it, say so.
- Date-range rules ("this week" = Monday to today, inclusive end dates).
- Match item names with `find_menu_items` (Roman Urdu, typos).
- Can't change anything; may only file proposals when asked, based on tool figures, and must say they await approval.
- No customer data; off-topic questions get a one-line decline.
- Answer in the question's language and script; lead with the answer; name the period; flag anomalies.

## Failure modes

| What goes wrong | What the owner sees | Billing |
|---|---|---|
| No internet / server down | "Couldn't reach the AI server… Billing works normally without it." | Unaffected |
| Server slow (> 75 s) | "The AI server took too long…" | Unaffected |
| Daily limit reached | Server message, e.g. "Today's AI limit is used up." | Unaffected |
| Licence missing/expired/revoked | Licence message | Unaffected (licence rules for billing unchanged) |
| Model refuses | "The assistant can't help with that question…" | — |
| Model loops on tools | Stopped after 8 calls with a message | — |
| Model invents a number | Not prevented at runtime; measured by evals (Phase 5, target ≥ 95% correct) | — |
| Model proposes something unsafe | Refused by the code check, or rejected by the owner | Nothing changes without PIN |
| Answer cut off (max tokens) | Answer with "(The answer was cut short.)" | — |

## Cost

About Rs 15 (US$0.05) per question on Claude Opus 5.5 at medium effort with caching; see [ADR-009](adr/009-model-and-effort.md). The server caps questions per machine per day. Phase 5 compares Sonnet 5.5 and Haiku 5.5 on the same evals.

## Testing

- `test/ai_tools_test.dart`, `test/ai_planning_tools_test.dart`: each tool's figures against hand-computed answers on seeded orders; bad input; no customer data in results; AI code never mentions customer columns; tool list matches the server.
- `test/assistant_test.dart`: the loop against a fake server (tool round trip, unchanged echo, rollback on errors, step cap, offline, local log).
- `test/suggestions_test.dart`: every check, approval, stale approval, reject, the PIN step on screen.
- `test/pairings_test.dart`, `test/closing_report_test.dart`, `test/ask_screen_test.dart`.
- Real-model quality is measured in Phase 5.
