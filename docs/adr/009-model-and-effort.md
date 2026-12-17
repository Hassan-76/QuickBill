# ADR-009: Start with Claude Opus 5.5 at medium effort; choose the shipping model from evals

*Status: Accepted for development, 2026-12-17. The shipping model is the owner's decision after Phase 5.*

## Context

The assistant has to understand short questions in English, Urdu and Roman Urdu, choose among nine tools, work out date ranges and explain results briefly. Requests are small (system prompt + tools ≈ 2–3k tokens, cached; a few tool results) and volume is low (a handful of questions a day per shop).

## Decision

- **Model:** `claude-opus-5-5` (configurable with `AI_MODEL`; the server allows Opus 5.5, Sonnet 5.5 and Haiku 5.5). Start with the most capable mainstream model so evals measure what's achievable, then try cheaper ones.
- **Effort:** `medium` (`AI_EFFORT`), Opus 5.5's default. Thinking is adaptive and can't be turned off on this model; effort is the control.
- **No forced tool choice:** Opus 5.5 rejects `tool_choice` `any`/`tool`, so tools are steered by the prompt, with `strict: true` schemas guaranteeing valid tool inputs.
- **Prompt caching:** the stable prefix (tools → system) has a cache breakpoint, plus a top-level breakpoint so each tool-loop step reuses the conversation so far. Per-request facts go in the first user message, not the system prompt, so the prefix never changes.
- **Refusals:** server-side fallback is on (`fallbacks: "default"`, beta `server-side-fallback-2026-07-01`), so a safety-classifier decline is retried on Anthropic's recommended fallback model instead of failing. The app still handles `stop_reason: "refusal"`.
- **`max_tokens`:** 16,000, non-streaming (answers are short; the function has a 60-second limit).

## Cost estimate (to check against real logs)

A typical question ≈ 3 requests. With ~2.5k cached prefix tokens, ~1.5k new input and ~600 output tokens per request at Opus 5.5 prices ($4 / $20 per MTok, cache reads $0.20):
`3 × (2,500 × 0.20 + 1,500 × 4 + 600 × 20) / 10⁶ ≈ $0.056` per question. 20 questions a day ≈ $1.10 a day per shop. Sonnet 5.5 would be roughly half, Haiku 5.5 a small fraction. These are estimates until the eval runs and server logs give real numbers.

## Next

Phase 5 runs the same eval set on `claude-opus-5-5`, `claude-sonnet-5-5` and `claude-haiku-5-5` and reports accuracy, refusal-handling, cost and latency per model. The owner picks the shipping model.
