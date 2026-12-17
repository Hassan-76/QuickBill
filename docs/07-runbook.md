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

### Planned change: a separate salt for the restaurant edition (Phase 1)

Today the copy still uses the perfume app's salt (`QUICKBILL-ORIGINAL-…`). With the same salt and key, **a licence issued for the perfume app would also unlock the restaurant edition on the same PC**, and the reverse.

In Phase 1 the restaurant edition gets its own salt. A PC will then show a *different* machine code in each product, so each licence only works for the product it was issued for. The keygen doesn't need any change, because it signs whatever machine code it is given.

A licence that already exists for a restaurant PC would stop working after that change. That's fine, since none have been issued yet.

### Licences and the AI server (Phase 3)

The server will receive the app's licence string, verify the signature with the same public key, and use `m` (the machine code) as the identity for the revocation list and the daily limits.

A known limit is that the server can't see the device ID, so a copied licence string could be used from somewhere else. The protections are:
- per-machine daily limits
- a revocation list
- logging that shows unusual use

The full threat model will be in [06-security-privacy.md](06-security-privacy.md).
