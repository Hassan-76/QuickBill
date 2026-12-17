# ADR-011: "Often ordered with" uses plain counting, not AI

*Status: Accepted, 2026-12-17 (Phase 4)*

## Context

At the counter, a cashier adding a biryani should be reminded about raita. This needs an answer in milliseconds, offline, many times an hour.

## Decision

Count it. `PairingModel` (`lib/ai/pairings.dart`) reads the last 60 days of order lines and, for each pair of items, counts orders with both. A pair is shown when:

- it appeared together in at least 3 orders,
- lift is at least 1.2 (together more often than chance; this filters items that are in almost every order, like drinks and naan), and
- at least 15% of orders with the cart item also had the other one.

Up to 3 chips appear under the cart, strongest first; one tap adds the item. Counts load at start-up and refresh after a sale at most every 30 minutes. The same counts feed the AI's `ordered_together` tool for deal ideas.

## Why not AI

- **Speed and cost:** a model call per cart change would be slow and cost money all day; counting costs nothing.
- **Offline:** billing must never depend on the internet (ground rule 1).
- **Explainable:** "70% of biryani orders also had raita" can be checked by hand; the tooltip says exactly that.
- **Good enough:** with a few dozen menu items, pair counts capture the pattern well. Sequence models or embeddings would add complexity for little gain at this size.

## Consequences

- A new item has no suggestions until it has sold together with something at least 3 times.
- Thresholds are constants in `PairingModel`; pilot feedback (Phase 6) may tune them.
