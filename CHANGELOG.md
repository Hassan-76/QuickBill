# Changelog

All notable changes to QuickBill Restaurant. Versions follow `pubspec.yaml`.

## Unreleased

### Phase 1 — restaurant basics

#### Isolation from the original QuickBill ([ADR-001](docs/adr/001-separate-copy.md))
- Own Windows identity: company `QuickBill`, product `QuickBill Restaurant`, exe `quickbill_restaurant.exe`, window title "QuickBill Restaurant". Settings, menu, PIN and licence now live in `%APPDATA%\QuickBill\QuickBill Restaurant\`.
- Own installer `AppId` and setup file name (`QuickBillRestaurant_Setup_v1.0.0.exe`).
- Own licence salt. Licences issued for the original QuickBill no longer unlock this edition (new test in `test/license_test.dart`).
- The SQLite database is now stored in the app-support folder (`...\databases\quickbill.db`) instead of the working directory.

#### Worth porting to the original QuickBill
- The database location fix above. The original still stores `quickbill.db` under `<working dir>\.dart_tool\sqflite_common_ffi\databases\`.

### Phase 0 — discovery and setup
- Imported from QuickBill at commit `045f1fd`, without `private.key`, build output or the keygen.
- Added [docs/01-discovery.md](docs/01-discovery.md) and the licensing section of [docs/07-runbook.md](docs/07-runbook.md).
