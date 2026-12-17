# QuickBill POS

A modern, fast, and completely offline Point of Sale (POS) and Restaurant Billing System built with **Flutter (Windows Desktop)** and **SQLite**. 

Designed for restaurants, cafes, and retail eateries, this application requires **no internet connection**, **no external servers**, and **no monthly cloud subscriptions**. It comes with an embedded, machine-locked **Ed25519 digital signature licensing system** to safeguard software distribution.

---

## 🚀 Key Features

### 1. 📋 Billing & Point of Sale
* **Intuitive Ordering Interface:** Visual category chips, dynamic item grids, and lightning-fast search for instant order building.
* **Smart Cart & Calculation:** Automatic real-time calculations for subtotal, taxes, service charges, and discounts.
* **Multiple Order Types:**
  * **Dine-in:** Table assignment.
  * **Takeaway:** Fast customer checkout.
  * **Delivery:** Customer name, phone number, and delivery address tracking (with intelligent auto-fill for returning customer phone numbers).
* **Payment Methods:** Support for Cash, Card, and digital payment methods.

### 2. 🧾 Professional Receipts & Thermal Printing
* **Dynamic PDF Generation:** Pixel-perfect receipts sized dynamically for standard thermal receipt printers.
* **Paper Width Toggle:** Instant switching between **80mm** (standard) and **58mm** (compact) roll sizes.
* **Digital QR Code:** On-receipt QR code containing full itemized receipt breakdown for smartphone scanning.
* **Print & Share:** Direct Windows print dispatch (`printing` package) and digital receipt sharing.

### 3. 🍕 Full Menu & Products Customization
* **Add Products:** Add custom products with a custom name, price, and category directly inside the app.
* **Edit Products:** Easily update item names, adjust prices, or reassign categories at any time.
* **Remove Products:** Delete obsolete items with safety confirmation dialogs.
* **Custom Categories:** Create and delete custom menu categories (e.g., *Starters*, *Main Course*, *Deals*, *Beverages*, *Desserts*).
* **Inline Quick-Price Editor:** Fast in-grid price modifications with a single Enter press or bulk-confirm floating action button.
* **Factory Reset:** Revert back to starter default items at any time.

### 4. 📊 Sales History & Analytics
* **Daily Revenue Summary:** Real-time metrics tracking total daily revenue, completed order count, and average order value.
* **Calendar Date Picker:** Seamlessly browse sales history by date with quick navigation.
* **Receipt Lookup:** Search historical orders by Receipt ID, Customer Name, or Phone Number.
* **Local SQLite Engine:** High-performance, embedded database (`orders` table in `quickbill.db`) capable of storing years of sales history with zero lag.

### 5. ⚙️ Administrative Security
* **Admin PIN Protection:** Protect sensitive operations (Manage Tab, changing prices, viewing past revenue) with a secure 4–6 digit PIN (SHA-256 hashed).
* **Persistent Preferences:** Tax rates, service charges, paper width, theme mode (Light / Dark / System), and currency symbol (e.g., `Rs.` or `$`) remain permanently saved.

---

## 🔒 Offline Machine-Locked Licensing System

The application features a secure, hardware-bound licensing architecture requiring **zero internet connection**:

```
+-------------------------------------------------------------------------+
|                              HOW IT WORKS                               |
|                                                                         |
|  1. Customer PC generates Machine Code:                                 |
|     SHA256(SALT + Windows Device ID) -> AAAAA-BBBBB-CCCCC-DDDDD         |
|                                                                         |
|  2. Owner signs Machine Code using keygen CLI on Developer PC:          |
|     Payload: {"m": "<Machine-Code>", "r": "<Name>"}                     |
|     Signature: Ed25519 digital signature over payload                   |
|     License: base64(payload) . base64(signature)                        |
|                                                                         |
|  3. Customer pastes License into App:                                   |
|     App verifies signature with embedded Public Key & hardware ID.      |
|     Valid -> Permanently unlocked to license.key                        |
+-------------------------------------------------------------------------+
```

### Key Security Highlights:
* **Asymmetric Cryptography:** Uses **Ed25519** digital signatures. The private signing key (`private.key`) **never leaves your development computer**.
* **Hardware Binding:** Locks to the Windows machine GUID (`device_info_plus`), preventing customers from copying the installation folder to other PCs.
* **Anti-Tampering Checkpoints:** License validity is verified at startup and continuously guarded across critical business flows (e.g., generating receipts, printing, and opening administrative menus).
* **Developer Bypass:** Guarded strictly by `kDebugMode` during local development without bypassing release binaries.

---

## 🛠️ Developer & Licensing CLI Guide

The repository includes a private command-line signing tool located at `tool/keygen.dart`. **Never ship `tool/` or `private.key` to customers.**

### Step 1: Initialize Your Signing Keys (Run Once)
```bash
dart run tool/keygen.dart init
```
* Generates `private.key` in your project root (automatically excluded by `.gitignore`).
* Outputs your public key in base64. Ensure this public key is set in `lib/license_service.dart`:
  ```dart
  const kPublicKeyBase64 = 'YOUR_GENERATED_PUBLIC_KEY_BASE64';
  ```

### Step 2: Sign a Customer License
When a customer launches the app and provides their Machine Code (e.g. `C2BA8-53CAE-EFC87-89E47`):

```bash
# Permanent License:
dart run tool/keygen.dart sign <MACHINE-CODE> "QuickBill POS"

# Or Expiring / Trial License (YYYY-MM-DD):
dart run tool/keygen.dart sign <MACHINE-CODE> "QuickBill POS" 2026-12-31
```
Send the outputted license string to the customer.

---

## 🏗️ Project Architecture

```text
lib/
├── activation_screen.dart       # Hardware activation & license input screen
├── license_service.dart         # Ed25519 verification & machine code generator
├── main.dart                    # Startup gating, routing, theme initialization
├── models/
│   ├── cart_item.dart           # Active cart item model with quantity
│   ├── menu_item.dart           # Menu item model (name, price, category)
│   └── receipt.dart             # Complete receipt and order data model
├── providers/
│   ├── cart_provider.dart       # Order cart state & calculations
│   ├── menu_provider.dart       # Persistent menu items and category CRUD
│   ├── receipt_provider.dart    # SQLite order operations & daily summaries
│   └── settings_provider.dart   # App settings (Currency, Tax, Theme, Paper)
├── screens/
│   ├── app_shell.dart           # Responsive navigation rail & layout shell
│   ├── bill_screen.dart         # Checkout, customer details, & bill generation
│   ├── cart_screen.dart         # Mobile-responsive cart view
│   ├── history_screen.dart      # Past orders, search, and daily summary
│   ├── manage_menu_screen.dart  # Menu customization & admin settings
│   ├── menu_screen.dart         # Main POS product catalog
│   └── receipt_screen.dart      # Receipt preview, print, and share
├── services/
│   ├── database_helper.dart     # SQLite database service (orders table)
│   └── pin_service.dart         # SHA-256 encrypted Admin PIN service
└── widgets/
    ├── menu_item_card.dart      # Interactive POS catalog card
    ├── order_panel.dart         # Persistent sidebar checkout panel
    ├── pin_dialog.dart          # PIN entry and setup dialog
    └── receipt_pdf.dart         # Dynamic thermal receipt PDF builder
tool/
└── keygen.dart                  # Private offline license generator CLI
test/
├── license_test.dart            # Unit tests for Ed25519 licensing rules
└── menu_customization_test.dart # Unit tests for menu CRUD and persistence
```

---

## 📦 Building and Packaging for Customers

### 1. Run Unit Tests & Linter
Ensure everything is clean before compiling:
```bash
flutter analyze
flutter test
```

### 2. Compile Native Windows Release
Compile native, optimized, and obfuscated Windows executables:
```bash
flutter build windows --release --obfuscate --split-debug-info=build/symbols
```

### 3. Package the Build
The compiled binaries are located in:
```text
build\windows\x64\runner\Release\
```

Zip the contents of this folder or package it with an installer (like Inno Setup):
```powershell
Compress-Archive -Path "build\windows\x64\runner\Release\*" -DestinationPath "build\QuickBillPOS.zip" -Force
```

> **Important:** Never include `tool/` or `private.key` in customer packages. Only send the contents of the `Release` folder.

---

## 💾 Data Storage Locations (Windows)

* **Sales History Database:** SQLite database stored locally in:
  ```text
  <App Folder>\.dart_tool\sqflite_common_ffi\databases\quickbill.db
  ```
  *(To back up sales data, simply back up `quickbill.db`).*
* **License File:** Stored in the Windows Application Support Directory:
  ```text
  %APPDATA%\com.example\quickbill\license.key
  ```
* **Custom Menu & App Settings:** Persisted locally via `SharedPreferences`.

---

## 📄 License
Proprietary software. All rights reserved.
