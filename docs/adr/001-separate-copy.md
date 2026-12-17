# ADR-001: A separate copy instead of one app for both businesses

*Status: Accepted, 2026-12-17*

## Context

QuickBill already runs in a real fragrance store. We want a restaurant edition with an AI layer for a portfolio project and a restaurant pilot. The two businesses need different things:

- **Restaurant:** tables, recipes, ingredient stock, deals, and AI.
- **Store:** none of those, plus stability, because it is live.

## Options considered

| Option | For | Against |
|---|---|---|
| **A. One app with a "business type" setting** | One codebase; fixes reach both | Every restaurant or AI change risks the live store. Schema migrations would run on the store's data. Feature flags spread across billing code. Harder to show as one clean project. |
| **B. A git branch of the original** | Shares history; easy to cherry-pick fixes | Same repository as a customer's live app, and close to `private.key`. Branches drift and merges get painful. |
| **C. A separate copy in its own repository** *(chosen)* | The live store is never at risk. Free to change the schema. A clean history and docs for the portfolio. Secrets stay out by design. | Fixes made in one must be copied by hand to the other. |

## Decision

**Option C.** `D:\Projects\quickbill-restaurant` is a new repository, imported from the original at commit `045f1fd` using git-tracked files only. The original folder is read-only for this project.

To make the copy truly separate on a PC where both might be installed, it has its own:

- **Windows identity** (`Runner.rc`: company `QuickBill`, product `QuickBill Restaurant`, exe `quickbill_restaurant.exe`). Settings, menu, PIN and `license.key` are stored in `%APPDATA%\QuickBill\QuickBill Restaurant\`, not the original's `%APPDATA%\com.example\quickbill\`.
- **Installer `AppId`**, so it never installs over the original.
- **Licence salt**, so a PC's machine code differs between the two products and a licence for one can't unlock the other. A test covers this.
- **Database location** in the app-support folder (`...\databases\quickbill.db`), not the working directory.

**Shared on purpose:** the Ed25519 key pair. One keygen and one private key, both kept only in the original folder, issue licences for both products.

## Consequences

- Bug fixes in shared code (for example the receipt-ID collision) must be applied to each repository separately. We list cross-repo fixes in the CHANGELOG so the original's owner can port them.
- The original's code is our reference for "how it worked before", and nothing more.
- No data migration is needed: the restaurant edition has never been installed anywhere, so there are no old database or settings locations to move from.
