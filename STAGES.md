# KAPITAN POS - Build Status

Honest status of each stage. "Written" means code exists. "Verified" means it
was compiled and run. Nothing is marked verified until the GitHub Actions
build and a real phone test pass.

| Stage | Scope | Status |
|------|-------|--------|
| 1 Foundation | Project, architecture, branding, navigation, SQLite (Drift), store registration, PIN login | **Written - not yet compiled or run** |
| 2 Core POS | Products, categories, scanner, cart, checkout, sales history | Not started |
| 3 Inventory | Receiving, deduction, adjustments, packaging, alerts | Not started |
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
