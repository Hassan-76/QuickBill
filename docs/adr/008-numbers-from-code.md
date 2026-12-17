# ADR-008: Every number comes from code, never from the model

*Status: Accepted, 2026-12-17 (Phase 3; enforced in Phases 4–5)*

## Context

An owner will act on "sales dropped 18% this week" or "chicken runs out in 2 days". A language model can add up a list correctly most of the time, but "most of the time" is not good enough for money, and it can also misremember a figure from earlier in the conversation or fill a gap with a plausible guess.

## Decision

1. **Tools compute, the model explains.** Every total, average, percentage change, ranking, margin and days-of-stock figure is computed in SQL/Dart inside a tool and returned ready to quote. Tools return the derived numbers the question needs (e.g. `compare_periods` returns both periods *and* the change), so the model never has to do arithmetic.
2. **The system prompt forbids estimating:** every number must come from a tool result in the conversation; if no tool gives it, say so.
3. **Tool results carry their period** (dates used), and the model names it in the answer.
4. **Evals check it** (Phase 5): each question has an answer computed independently by code from the seeded data; a response passes only if every figure it states matches. Target ≥ 95%.
5. **Unknown stays unknown.** Missing cost → `null` → the tool says "cost unknown"; the model must not fill it in.

## Consequences

- More, more specific tools (nine read tools at the start) instead of one "run SQL" tool. A free-form SQL tool was rejected: the model would do the maths in SQL it writes itself, results would be harder to check, and it could reach customer columns.
- When the owner asks something no tool covers, the right answer is "I can't get that yet", which the evals reward.
