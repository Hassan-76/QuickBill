# ADR-007: The agent loop runs in the app; the server is a thin, stateless relay

*Status: Accepted, 2026-12-17 (Phase 3)*

## Context

The assistant answers questions from the restaurant's own data, which lives only in SQLite on the counter PC. Ground rules: no API key in the app (2); customer data never leaves the PC (3); numbers come from code (4). Claude has to call tools that read that database. Where does the loop that runs those tools live?

## Options considered

| Option | For | Against |
|---|---|---|
| App calls Claude directly | Simplest | Needs the API key in the app (breaks rule 2); anyone can extract it |
| Upload the database (or a copy) to a server; server runs the loop | Server-side control of everything | Customer data leaves the PC (breaks rule 3); sync to build; a breach exposes every shop's sales |
| **Loop in the app, thin relay server** *(chosen)* | Data stays on the PC; only tool results (aggregates) travel; the key stays on the server; the server is ~300 lines | Each loop step is a round trip through the server; the app must echo assistant blocks unchanged |
| Managed Agents with a hosted sandbox | No loop code | The tools need the local database, which would have to leave the PC |

## Decision

- **App:** sends `{licence, context, messages}` to `POST /api/chat`. When the reply's `stop_reason` is `tool_use`, it runs the named tools on its own SQLite (read-only, no customer columns), appends the assistant content **unchanged** (thinking and fallback blocks included, as the API requires) and the `tool_result`s, and calls again. It stops on `end_turn`, `refusal` or a step limit.
- **Server:** stateless. It checks the licence, revocation and daily limits, validates the messages, adds the `<context>` block (date, time, currency), and calls Claude with **its own** system prompt and tool definitions. It returns the reply and usage and logs metadata only.
- The server owns the prompt and tool schemas, so prompt fixes ship without an app release and a copied licence can't run arbitrary prompts on our key.
- **Deployment:** Vercel functions (free tier), Web-standard `POST(request)` handlers, one optional Upstash Redis for shared counters.

## Consequences

- If the server or internet is down, only the AI panel shows an error; billing is untouched (rule 1).
- Tool definitions on the server and tool implementations in the app must stay in step: Phase 4 adds a test in the app that compares its tool list to the server's.
- The licence-copy and shared-signing-key gaps are documented in [06-security-privacy](../06-security-privacy.md).
