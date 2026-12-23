# 06 — Security and privacy

What leaves the restaurant's PC, who can use the AI, and what protects each part. Covers the app (Phases 1–2), the AI server (`server/`, Phase 3) and the AI features in the app (Phase 4, see [04-ai-design](04-ai-design.md)).

## What leaves the PC

| Data | Leaves the PC? | Notes |
|---|---|---|
| Orders, customers (name, phone, address), menu, stock | **No** | Stored only in `quickbill.db` on the PC. Billing never uses the network. |
| Licence string (machine code + business name + expiry, signed) | Only when the AI is used | Sent to our server to prove the install is licensed. Not logged. |
| The owner's question | Only when the AI is used | Server → Claude API. Not logged by our server. |
| Tool results (totals, item names, counts, times, ingredient stock, costs) | Only when the AI is used | Produced by the app from aggregate queries. **Never** customer columns. |
| Today's date, time, weekday, currency, restaurant name | Only when the AI is used | The `<context>` block. |

**Rule for Phase 4 tools:** a tool's SQL may read `order_items`, `menu_items`, `categories`, `deal_items`, `ingredients`, `recipe_items`, `stock_transactions` and only these `orders` columns: `id`, `dateTime`, `orderType`, `paymentMethod`, `subtotal`, `taxAmount`, `serviceChargeAmount`, `discountAmount`, `grandTotal`, `tableNumber`. Never `customerName`, `customerContact`, `customerAddress` or `items_json`. Enforced by a test that scans every file in `lib/ai/` and `lib/reports/` for those names, and by tests that check tool results and closing reports contain no customer details.

**Stored on the PC only:** `ai_log` keeps each question's text, tools used, tokens and cost for the owner's own records; `ai_suggestions` keeps proposals and decisions. Neither is sent anywhere.

## Who can use the AI

```mermaid
sequenceDiagram
  participant App as App (PC)
  participant S as Our server (Vercel)
  participant KV as Counter store
  participant C as Claude API
  App->>S: POST /api/chat {licence, context, messages}
  S->>S: size ≤ 256 KB · Ed25519 signature · expiry · machine code format
  S->>S: revoked machine? → 403
  S->>S: validate context and messages (roles, block types, tool names)
  S->>KV: INCR machine/day, INCR all/day
  KV-->>S: counts → over limit? 429
  S->>C: server's own system prompt + tools, app messages
  C-->>S: reply
  S-->>App: content, stop_reason, usage, cost, today's count
  S->>S: log one JSON line: outcome, hashed machine, model, tokens, cost, ms
```

## Threats and protections

| Threat | Protection | Remaining risk |
|---|---|---|
| **API key stolen from the app** | There is no key in the app. Only the server holds it (Vercel env var). | None from the app. |
| **Someone uses our key as a free general-purpose Claude** | Requests need a validly signed licence. The server sets the system prompt and tools; the app can't. Users can send only text and tool results; assistant turns only text, tool calls to *our* tool names, thinking and fallback blocks. Tool results must be plain text, and user blocks are rebuilt from known fields, so no images, documents or system messages. Body ≤ 256 KB, ≤ 60 messages. Daily limits per machine and globally. | A licensed user can still ask off-topic questions; the prompt tells the model to decline, and the daily limit caps the cost. |
| **Licence copied to another PC or script** | The server can verify the signature but **cannot** verify the request comes from that machine. Copies share the original machine's daily limit, and the machine can be revoked (`REVOKED_MACHINES`). | Accepted for now. Possible later: a per-install key pair registered on first use. |
| **Licence from the original QuickBill (perfume) app** | Both editions use the same signing key, and the server can't tell them apart (the salt only changes how the machine code is computed). | **Known gap.** Fix when issuing restaurant licences from a separate key pair, or add a product field to the payload; the original keygen is out of scope (read-only). Revocation and limits cap the risk. |
| **Runaway cost** | Per-machine and global daily request limits; `max_tokens` 16,000; effort `medium`; prompt caching; cost logged per request. | Without a shared counter store (Upstash), limits are per server instance. `/api/health` shows `shared_limits: false` until one is set. Set a monthly spend limit in the Claude Console too. |
| **Counter store down** | Requests fail closed (500) rather than skipping limits. | AI unavailable while it's down; billing unaffected. |
| **Customer data in prompts** | Tools never select customer columns (rule above). The server logs no content. | The owner could type a customer's name into a question. It would go to Claude like any question text (not stored by our server). The Ask screen shows a note asking the owner not to type customer details. |
| **Prompt injection via data** (e.g. a menu item named "ignore your rules") | Tools are read-only; the AI can't change data (ground rule 5); changes in Phase 4 are suggestions that need the admin PIN and a code check. | Worst case is a misleading answer, not a data change. Evals (Phase 5) include such cases. |
| **AI makes up numbers** | System prompt: every number must come from a tool result. Phase 5 evals check numbers against code-computed answers. | Measured, not eliminated: target ≥ 95% correct numbers. |
| **Server logs leak data** | Logs hold outcome, a salted hash of the machine code, model, stop reason, tool *names*, token counts, cost and time. Never the licence, question, answer or tool results (tested). | — |
| **Licence private key** | Never in this repository (`.gitignore` blocks `private.key`, `*.pem`, `tool/keygen.dart`). Only the public key is in the app and server. | Stays with the original project. |
| **Admin actions in the app** | Kitchen, Manage and Ask are behind the admin PIN (salted PBKDF2; after 5 wrong tries, a lockout that grows up to one hour). | A PIN is not strong authentication; it stops casual staff changes. |

## Retention

- **Our server:** keeps no conversation. Vercel keeps function logs (metadata only) for its plan's retention period.
- **Claude API:** requests are handled under Anthropic's commercial terms and data retention for the Console organization that owns the key. Check the organization's settings before the pilot.
- **The PC:** everything stays until the owner deletes it. Back up `quickbill.db`.

## Checklist before the pilot

- [ ] `ANTHROPIC_API_KEY` set only in Vercel env vars (Production), never in the repo or app.
- [ ] Upstash Redis connected; `/api/health` shows `shared_limits: true`.
- [ ] Monthly spend limit set in the Claude Console.
- [ ] `DAILY_LIMIT_PER_MACHINE` and `DAILY_LIMIT_GLOBAL` set for the pilot size.
- [x] Phase 4 tool code test passing (no customer columns).
- [x] The Ask screen asks the owner not to type customer names or numbers.
- [ ] Owner told what the AI sends and that billing works without it.
