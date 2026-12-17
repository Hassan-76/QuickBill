# 07 — Runbook

*Status: Phase 0. Only the licensing section is written so far. Install, configuration, server deployment, machine revocation, rollback and the offline test checklist will be added as each phase builds them.*

## Issuing licences

### How licensing works

Each install is locked to one PC.

1. The app computes a **machine code** from a fixed app salt and the Windows device ID: `SHA-256(salt | deviceId)`, first 10 bytes, shown as `AAAAA-BBBBB-CCCCC-DDDDD`. The activation screen displays it.
2. The owner sends that code to us.
3. We sign a small JSON payload with the **private** Ed25519 key: `{"m": "<machine code>", "r": "<restaurant name>", "e": "<YYYY-MM-DD>"}`. The `e` (expiry) field is optional.
4. The licence string is `base64url(payload).base64url(signature)`. The owner pastes it into the activation screen.
5. The app checks the signature with the **public** key (`kPublicKeyBase64` in `lib/license_service.dart`), checks that `m` matches this PC, and checks the expiry date. It then saves the licence as `license.key` in the app-support folder. The check runs at startup and before every bill is saved.

### What lives where

| Item | Location | Rule |
|---|---|---|
| Public key | `lib/license_service.dart` in this repo | Safe to commit; it can only *verify* |
| Private key (`private.key`) | `D:\Projects\quickbill` only | **Never copied, committed or printed.** Gitignored here too |
| Keygen tool (`tool/keygen.dart`) | `D:\Projects\quickbill` only | Not part of this repo; gitignored here as well |

The restaurant edition uses **the same key pair** as the original, so a single keygen and private key serve both products.

### Generating a licence for the restaurant edition

Run this from the **original** folder, because the keygen reads `private.key` from the current directory:

```powershell
Set-Location D:\Projects\quickbill
```

```powershell
dart run tool/keygen.dart sign <MACHINE-CODE> "<Restaurant Name>" 2027-12-31
```

Leave out the date for a licence that never expires. The restaurant name is printed in the app header and on receipts.

### Each product has its own salt

The restaurant edition uses its own salt (`QUICKBILL-RESTAURANT-2026-…`, changed in Phase 1). The original uses `QUICKBILL-ORIGINAL-…`. Because of this, **one PC shows a different machine code in each product**, so a licence only works for the product it was issued for. `test/license_test.dart` checks that a licence issued for the original is rejected here.

The keygen needed no change, because it signs whatever machine code it is given. Always generate a licence from the code shown on the **restaurant edition's** activation screen.

The saved licence is stored at `%APPDATA%\QuickBill\QuickBill Restaurant\license.key`.

### Licences and the AI server

The server verifies the app's licence string with the same public key and uses `m` (the machine code) as the identity for the revocation list and daily limits. It can't see the device ID, so a copied licence string works elsewhere until revoked; copies share the original's daily limit. Full threat model: [06-security-privacy](06-security-privacy.md).

## AI server (`server/`)

A small TypeScript service on Vercel's free tier. It is the only place the Claude API key exists. Billing never depends on it.

### Run it locally

```powershell
Set-Location D:\Projects\quickbill-restaurant\server
npm install
npm test
npm run typecheck
```

For Claude credentials, sign in once with `ant auth login` (a Claude Console account, separate from claude.ai; no key to copy), or put `ANTHROPIC_API_KEY=...` in `server\.env` yourself (copy `.env.example`; `.env` is gitignored). Then:

```powershell
npm run dev
```

The server listens on `http://localhost:8787` (`/api/health`, `/api/chat`). `npm run dev` binds to 127.0.0.1 only.

### Deploy to Vercel (first time)

1. Create a Vercel project from the repository with **Root Directory** = `server`. No build command is needed.
2. Project Settings → Environment Variables (Production): `ANTHROPIC_API_KEY` (create it in the Claude Console under the organization that should be billed), optionally `AI_MODEL`, `AI_EFFORT`, `DAILY_LIMIT_PER_MACHINE`, `DAILY_LIMIT_GLOBAL`, `REVOKED_MACHINES`.
3. Storage → add **Upstash Redis** (free tier) to the project. It sets `KV_REST_API_URL` and `KV_REST_API_TOKEN`; without them, daily limits are only per instance.
4. Deploy, then open `https://<project>.vercel.app/api/health`. Expect `"ok": true` and `"shared_limits": true`.
5. In the Claude Console, set a monthly spend limit for the organization.

### Day-to-day

| Task | How |
|---|---|
| Turn off AI for one shop | Add its machine code to `REVOKED_MACHINES` (comma separated) and redeploy. |
| Raise or lower limits | Change `DAILY_LIMIT_PER_MACHINE` / `DAILY_LIMIT_GLOBAL` and redeploy. Limits reset at 00:00 UTC (05:00 Pakistan time). |
| Switch model | Set `AI_MODEL` to `claude-opus-5-5`, `claude-sonnet-5-5` or `claude-haiku-5-5` and redeploy. Run the evals first (Phase 5). |
| See usage and cost | Vercel → Logs. One JSON line per request: `outcome`, hashed `machine`, `model`, `stop_reason`, tool names, token counts, `cost_usd`, `ms`. No questions or answers are logged. |
| Rotate the API key | Create a new key in the Console, update the Vercel env var, redeploy, then delete the old key. |
| Roll back | Vercel → Deployments → pick the previous deployment → Promote to Production. |

### Error codes the app shows

| Code | Status | Meaning |
|---|---|---|
| `missing_license`, `malformed_license`, `bad_signature`, `license_expired` | 401 | The app's licence can't be used for AI. |
| `revoked` | 403 | AI turned off for this machine. |
| `daily_limit`, `service_limit` | 429 | Today's limit for this machine, or for everyone, is used up. |
| `invalid_json`, `invalid_context`, `invalid_messages`, `conversation_too_long`, `too_large` | 400/413 | App bug or tampering. |
| `ai_busy`, `ai_unavailable`, `ai_unreachable`, `ai_rejected_request` | 502/503 | Claude API problem; try later. |
| `server_misconfigured` | 500 | API key missing or wrong. |
