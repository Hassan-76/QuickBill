# ADR-010: The AI proposes; the owner approves with the PIN; code checks twice

*Status: Accepted, 2026-12-17 (Phase 4)*

## Context

The brief allows the assistant to help with decisions that change the business (a new deal, a price change), but ground rule 5 says the AI never changes data by itself. A wrong price or a deal sold below cost costs real money on every order until someone notices.

## Decision

1. **Two "write" tools that only file.** `propose_deal` and `propose_price_change` insert a row in `ai_suggestions` with status `pending`. They touch nothing else. Every other tool is read only.
2. **Code checks when filed.** `SuggestionRepository` refuses a proposal, and returns the reasons to the model as an error tool result, when:
   - a deal has fewer than 2 different items, contains a deal, uses a hidden or unknown item, or reuses an existing name;
   - a deal is not cheaper than its contents bought separately, or is more than 40% cheaper;
   - a price is at or below the item's known cost;
   - a price change is more than 30% (the owner makes big changes in Manage Menu);
   - 20 suggestions are already waiting.

   Thin margins (under 20%) and unknown costs don't block; they show as notes.
3. **Figures on the approval card come from code**, not from the model's reason text: contents, separate price, saving, cost and margin.
4. **The owner approves with the admin PIN.** If no PIN exists, the app makes the owner create one first. Approval is never one tap.
5. **Code checks again at approval**, against today's data. If the menu changed meanwhile (for example the owner already changed that price), the suggestion is marked `failed` with the reason and nothing changes.
6. **Applying is one transaction**: claim the pending row (so a double tap can't apply twice), insert the deal and its contents or update the price, record the result.

## Consequences

- The model can be wrong without cost: the worst case is a bad suggestion that the code refuses or the owner rejects.
- Limits (40%, 30%, 20%) are constants in `lib/ai/suggestions.dart`. Phase 5 evals include proposals that must be refused.
- Only two change types exist. Stock, recipes and orders stay manual; adding a type means adding a check, an apply step and tests.
