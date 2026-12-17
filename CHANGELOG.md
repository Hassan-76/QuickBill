# Changelog

All notable changes to QuickBill Restaurant. Versions follow `pubspec.yaml`.

## Unreleased

### Phase 1 — restaurant basics

#### Isolation from the original QuickBill ([ADR-001](docs/adr/001-separate-copy.md))
- Own Windows identity: company `QuickBill`, product `QuickBill Restaurant`, exe `quickbill_restaurant.exe`, window title "QuickBill Restaurant". Settings, menu, PIN and licence now live in `%APPDATA%\QuickBill\QuickBill Restaurant\`.
- Own installer `AppId` and setup file name (`QuickBillRestaurant_Setup_v1.0.0.exe`).
- Own licence salt. Licences issued for the original QuickBill no longer unlock this edition (new test in `test/license_test.dart`).
- The SQLite database is now stored in the app-support folder (`...\databases\quickbill.db`) instead of the working directory.

#### Restaurant look and menu
- Chilli red and saffron restaurant theme (`lib/utils/restaurant_theme.dart`) in place of the rose gold perfume theme. Perfume wording is gone from screens, receipts and PDFs.
- Restaurant starter menu: 26 items across Burgers, Biryani & Rice, Karahi & BBQ, Rolls & Sides, Drinks and Deals, from one shared list (`lib/data/default_menu.dart`). The two duplicated catalogs are gone. `catalog_version` 3 replaces any older catalog.
- Food icons for menu items.
- **Fonts are bundled** (Inter, Outfit, Roboto Mono, with OFL licences) and runtime downloading is off. Before this, the app fetched its fonts from the internet on first launch.

#### Order types and payments
- **Dine-in with a table picker**, Takeaway and Delivery, in one shared selector on the order panel, cart and bill screens. Checkout refuses a dine-in order with no table. Receipts, PDFs, QR codes and history show "Table N".
- Settings: number of dine-in tables (default 12).
- New payment method: **Online transfer** (JazzCash, Easypaisa, Raast, bank).
- New orders default to cash takeaway.

#### Selling rule ([ADR-002](docs/adr/002-stock-never-blocks-a-sale.md))
- **Stock never blocks a sale.** Items can always be added and billed, including untracked items and items showing 0. When an order needs more than the stock count, the cashier sees an amber warning instead of a refusal. The four duplicated blocking checks are replaced by one shared rule (`lib/services/stock_policy.dart`).

#### Docs
- README rewritten for the restaurant edition. CLAUDE.md updated.

#### Worth porting to the original QuickBill
- The database location fix above. The original still stores `quickbill.db` under `<working dir>\.dart_tool\sqflite_common_ffi\databases\`.
- Bundled fonts. The original also downloads Inter and Outfit at runtime, so a PC that has never been online shows fallback fonts.

### Phase 0 — discovery and setup
- Imported from QuickBill at commit `045f1fd`, without `private.key`, build output or the keygen.
- Added [docs/01-discovery.md](docs/01-discovery.md) and the licensing section of [docs/07-runbook.md](docs/07-runbook.md).
