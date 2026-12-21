# KAPITAN POS - Build Status

Honest status of each stage. "Written" means code exists. "Verified" means it
was compiled and run. Nothing is marked verified until the GitHub Actions
build and a real phone test pass.

| Stage | Scope | Status |
|------|-------|--------|
| 1 Foundation | Project, architecture, branding, navigation, SQLite (Drift), store registration, PIN login | **Built, CI green (compile + tests). Phone-tested by owner.** |
| 2 Core POS | Products, categories, scanner, cart, checkout, sales history | **Written - not yet compiled or run** |
| 3 Inventory | Receiving, deduction, adjustments, packaging, alerts | **Written - not yet compiled or run** |
| 4 Bluetooth printing | ESC/POS, discovery, test print, reprint | Not started |
| 5 Business mgmt | Customers, utang, expenses, suppliers, reports | Not started |
| 6 Kapitan Natoy | Offline FAQ engine, chat, tutorials | Avatar + welcome panel only |
| 7 Data protection | Backup/restore, encryption, audit UI, permissions | Not started |
| 8 Testing | Integration, hardware, performance | Not started |
| 9 Release | AAB, signing, Play Store docs | Not started |

## What Stage 1 does
- Store registration wizard (5 steps) saved in one database transaction
- Owner PIN (4-6 digits), salted PBKDF2-HMAC-SHA256, 5 wrong tries = 5-minute lock
- Auto-lock when idle (default 5 min, configurable) and when returning from background
- Editable store profile (name, address, contact, hours, receipt text, logo)
- Light / dark / system theme, text size
- 17-item navigation drawer; unbuilt modules are clearly labelled with their stage
- Kapitan Natoy avatar: app bar button, floating button (can be disabled), welcome panel
- Audit log rows for setup, login, lock, PIN change, profile edit
- Unit tests: money, PIN hashing, setup atomicity, login lockout, PIN change, profile edit

## Known limits in Stage 1
- Only the owner account exists (cashier/inventory accounts come with User Management, Stage 7)
- Language is stored but the UI is English only until the FAQ/translation work
- Dashboard shows no sales numbers yet (no sales data exists)
- No release signing yet (Stage 9); the APK is signed with the debug key

## What Stage 2 does
- Products: add / edit / duplicate (long-press) / archive / restore, photo, barcode, SKU, brand,
  category, unit (decimal quantities for kg/g/L/mL), cost / selling / wholesale price,
  stock, low-stock level, expiration date. Duplicate barcodes are blocked.
- 16 default categories (editable: add, rename, colour, archive)
- Cashier screen: search by name / barcode / SKU, category filter, product grid,
  cart with +/-, typed quantity, item discount and whole-sale discount (fixed or percent)
- External (Bluetooth/USB keyboard-mode) barcode scanner: type or scan into the search box, press Enter
- Camera scanner: EAN-13/8, UPC-A/E, Code 128/39, QR; flashlight, continuous mode,
  repeat-scan guard, manual entry, permission/camera error handling,
  "Product not found." dialog with Add New Product / Scan Again / Enter Manually / Cancel
- Payment: Cash (quick buttons + change), GCash, Maya, Bank Transfer, Other
  (manual-confirmation notice, never verified)
- Checkout is ONE database transaction: stock check, stock deduction, inventory movement,
  sequential receipt number (KP-000001...), duplicate-tap protection
- Prices and costs are frozen into each sale line (old profit never changes)
- Hold / resume transactions
- Receipt preview (58 mm / 80 mm text layout), copy text
- Sales history: search, today / 7 days / all, payment filter, receipt view
- Dashboard from real data: today's sales, transactions, gross profit, inventory value,
  stock counts, 7-day chart, payment breakdown, best sellers
- Settings: allow discounts, allow negative stock (off by default), scan sound, vibration
- Database upgraded from v1 to v2 without touching existing data (tested)

## Known limits in Stage 2
- Printing is Stage 4 (the Print button is disabled and says so). Receipt can be copied as text.
- Scan "beep" is the phone's system click sound (no custom audio file yet)
- Refunds / returns / cancelling a completed sale are not built yet. Completed sales are never edited or deleted.
- Package/case selling: done in Stage 3
- Stock is now read-only in the product form when editing; use Inventory
- Export of sales (CSV/PDF) arrives with Reports in Stage 5
- Held transactions keep the prices they had when held
- Only the owner account exists (user management is Stage 7)

## What Stage 3 does
- Inventory screen with three tabs: Stock (search, value at cost), Alerts
  (expired, expiring soon, out of stock, low stock) and History (every movement,
  filter by type, search by product or reason, previous -> new stock)
- Receive stock: pick products (or scan), enter quantity and cost, optional expiry,
  supplier name, reference and note. One transaction writes the receipt, its items,
  the stock change and one movement per line. Optional "update cost" switch.
- Adjust stock: damaged, lost, expired, supplier return, customer return, manual.
  Direction is enforced (damaged can only remove). Manual needs a reason.
  Negative stock is blocked unless the setting allows it.
- Stock count: enter counted quantities, only differences are corrected and logged
- Packages: 1 case = N units, own barcode, own price and optional cost. Selling a case
  deducts N units from the same stock pool as the singles. Tapping a product with
  packages asks "single or case?"; scanning a package barcode adds that package.
- Sales keep the package name and the base units deducted (snapshot)
- Expiry warning period setting (7 / 14 / 30 / 60 days), dashboard tiles for
  expiring and expired products that still have stock
- Database upgraded v2 -> v3 (and v1 -> v3) without touching existing data

## Known limits in Stage 3
- No batch tracking: the expiry date entered when receiving replaces the product's single expiry date
- Suppliers are free text on the receipt; the Suppliers module is Stage 5
- There is no separate receipt-detail screen; receipts appear in History
- Refunds / returns of completed sales are not built; "customer return" is a manual stock-in only
- Held transactions made before the upgrade have no package info (they sell as singles)
- Printing is Stage 4
- Nothing in Stages 2 or 3 has been compiled or run yet. The first build is the real test.
