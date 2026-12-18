# QuickBill AI server

The small relay between QuickBill Restaurant and the Claude API. It holds the only API key, checks each request's licence, applies daily limits, and calls Claude with the assistant's prompt and tools. It stores no conversations and logs no content.

- `POST /api/chat`: `{ license, context: { today, weekday, time, currency, restaurant? }, messages }` returns `{ content, stop_reason, stop_details, model, usage, cost_usd, limit }`. The app runs the tool loop (see [ADR-007](../docs/adr/007-agent-loop-in-app-thin-server.md)).
- `GET /api/health`: model, effort, and whether limits are shared across instances.

| File | What |
|---|---|
| `src/chat.ts` | Request handling: validation, licence, limits, Claude call, logging |
| `src/agent-config.ts` | System prompt and the 15 tool schemas (strict): 13 read-only, 2 that only file suggestions for the owner to approve |
| `src/license.ts` | Ed25519 licence check, same rules as the app |
| `src/store.ts` | Daily counters: Upstash Redis REST, or memory for local runs |
| `src/config.ts` | Environment settings and per-model prices for cost logging |
| `api/*.ts` | Vercel function entry points |
| `test/*.test.ts` | Vitest; no network, throwaway signing keys |

```powershell
npm install
npm test
npm run typecheck
npm run dev   # http://localhost:8787, uses .env or `ant auth login`
```

Setup, deployment and operations: [docs/07-runbook.md](../docs/07-runbook.md#ai-server-server). Security model: [docs/06-security-privacy.md](../docs/06-security-privacy.md).
