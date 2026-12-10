# TindaTrack v2 — Engineering & Feature Roadmap

This document serves as the master backlog, defect tracker, and engineering roadmap for **TindaTrack v2**. It prioritizes newly identified functional bug fixes, UI/Dark Mode token systemization, and architecture improvements, while recording the verified completion of the v2.0 foundation (Phases 0–6).

---

## 📊 Status Matrix & Issue Tracker

### ✅ Phases 7 & 8

| ID | Phase | Component | Priority | Status | Description |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **FIX-01** | Phase 7 | Database / POS | **P0 (Blocker)** | 🟢 Done | Persist ad-hoc quick item labels; fix `"Deleted item"` in Sales History |
| **FIX-02** | Phase 7 | Inventory / Alerts | **P1 (High)** | 🟢 Done | Fix expiry alert query to include past-due/already-expired items |
| **FIX-03** | Phase 7 | Database / Analytics | **P2 (Medium)** | 🟢 Done | Correct seed data payday logic (`date.day == date.month` anomaly) |
| **FIX-04** | Phase 7 | POS / Cashier | **P2 (Medium)** | 🟢 Done | Fix cash keypad showing insufficient denomination buttons (`* 0.9`) |
| **FIX-05** | Phase 7 | Data / CSV Export | **P2 (Medium)** | 🟢 Done | Export human-readable category names instead of raw IDs in Inventory CSV |
| **THEME-01**| Phase 8 | UI / Theming | **P1 (High)** | 🟢 Done | Modernize `CheckoutSheet` Total Due box with adaptive Material 3 tokens |
| **THEME-02**| Phase 8 | UI / Theming | **P1 (High)** | 🟢 Done | Replace hardcoded pastel quantity pills in `SalesHistoryScreen` |
| **THEME-03**| Phase 8 | UI / Theming | **P1 (High)** | 🟢 Done | Modernize `ReceiptDialog` monospace preview container for dark mode |
| **THEME-04**| Phase 8 | UI / Theming | **P1 (High)** | 🟢 Done | Standardize `StatTile` and `StatCard` labels to `onSurfaceVariant` |
| **THEME-05**| Phase 8 | UI / Theming | **P2 (Medium)** | 🟢 Done | Replace hardcoded grey subtitle in `QuickItemSheet` |
| **BLD-02** | Maintenance | Gradle / AGP | **P3 (Deferred)**| ⚪ Tracking | AGP 9.1+ Built-in Kotlin migration & Gradle 10 forward compatibility |

### 🛠️ Phase 9: Stock / Utang Integrity & AI Scanner Tuning

| ID | Phase | Component | Priority | Status | Description |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **FIX-06** | Phase 9 | Database / POS | **P0 (Blocker)** | 🟢 Done | Checkout decrements stock in SQL instead of writing the cart's stale item snapshot |
| **FIX-07** | Phase 9 | Inventory | **P0 (Blocker)** | 🟢 Done | Atomic, DB-keyed restock (works beyond the first page; surfaces failures) |
| **FIX-08** | Phase 9 | POS / Utang | **P0 (Blocker)** | 🟢 Done | Utang charge recorded in the same DB transaction as the sale |
| **FIX-09** | Phase 9 | Sales / Utang | **P0 (Blocker)** | 🟢 Done | Voiding an utang sale reverses the customer's debt (once) |
| **SCAN-01** | Phase 9 | AI Scanner | **P1 (High)** | 🟢 Done | Match OCR keywords against the full catalog, not the first 50 loaded items |
| **SCAN-02** | Phase 9 | AI Scanner | **P2 (Medium)** | 🟢 Done | Remove ML Kit image-labeling fallback and package (never matched product names) |
| **SCAN-03** | Phase 9 | AI Scanner | **P2 (Medium)** | 🟢 Done | Capture at `ResolutionPreset.high` (720p) for legible sachet print |
| **SCAN-04** | Phase 9 | AI Scanner | **P3 (Low)** | 🟢 Done | Remove unused stream-mode object detector |
| **FIX-10** | Phase 9 | Customers / Utang | **P1 (High)** | 🟢 Done | Customer delete removes their `debt_logs` atomically and is refused while a balance is owed |
| **FIX-11** | Phase 9 | Database | **P1 (High)** | 🟢 Done | Pre-migration snapshot only taken before an upgrade, versioned, never overwritten |
| **FIX-12** | Phase 9 | Database | **P1 (High)** | 🟢 Done | Schema v6: explicit v5 columns, legacy `sales.item_id NOT NULL` removed, integrity errors surface |
| **FIX-13** | Phase 9 | Dashboard / Inventory | **P1 (High)** | 🟢 Done | Counts, search, parent pickers, barcode check, tingi lookup and CSV export use the whole catalog |
| **FIX-14** | Phase 9 | Settings / Backup | **P1 (High)** | 🟢 Done | Backup checkpoints the WAL before copying (restore flow still not built) |
| **FIX-15** | Phase 9 | Reports | **P3 (Low)** | 🟢 Done | Monthly "transactions" counts receipts; demo sales get receipt ids |
| **ML-01** | Phase 9 | AI Scanner | **P2 (Medium)** | 🔴 Open | Upgrade `google_mlkit_*` 0.17 → 1.x and remove exact version pins (needs device testing) |
| **ML-02** | Phase 9 | Build / Size | **P3 (Low)** | 🔴 Open | Use unbundled (Play services) barcode model for `mobile_scanner`; ship split-ABI APKs / app bundle |
| **ML-03** | Phase 9 | AI Scanner | **P3 (Low)** | ⚪ Known limit | ML Kit base object detector reports ≤ 5 objects, so photo counts cap at 5 |

---

## 🧭 Phasing & Implementation Roadmap

```
Phase 7: Functional & Data Integrity Defect Remediation (P0 / P1) — [COMPLETED]
  ├── [x] FIX-01: Schema migration v5 & SalesDao ad-hoc quick label persistence
  ├── [x] FIX-02: Expiry alert query expansion (past expired + upcoming expiries)
  ├── [x] FIX-03: Payday logic alignment in seed database generation
  ├── [x] FIX-04: Strict covering denomination filter on cashier tender keypad
  └── [x] FIX-05: Inventory CSV export category name resolution

Phase 8: Complete UI Semantic Token Modernization (Light & Dark Mode Neutrality) (P1) — [COMPLETED]
  ├── [x] THEME-01: CheckoutSheet Total Due container adaptive tokens
  ├── [x] THEME-02: SalesHistoryScreen quantity badge tokens
  ├── [x] THEME-03: ReceiptDialog theme-adaptive monospace paper container
  ├── [x] THEME-04: StatTile & StatCard secondary text onSurfaceVariant tokens
  └── [x] THEME-05: QuickItemSheet subtitle onSurfaceVariant token

Phase 9: Stock / Utang Integrity & AI Scanner Tuning — [ML follow-ups open]
  ├── [x] FIX-06: Relative stock decrement at checkout (no stale snapshot writes)
  ├── [x] FIX-07: Atomic DB-keyed restock + movement log
  ├── [x] FIX-08: Utang charge inside the checkout transaction
  ├── [x] FIX-09: Debt reversal on void
  ├── [x] SCAN-01..04: Full-catalog OCR matching, drop image labeling, 720p capture, dead code
  ├── [x] FIX-10..15: Customer delete, snapshot, schema v6, whole-catalog lookups, WAL backup, report count
  └── [ ] ML-01..02: ML Kit 1.x upgrade, APK size reduction

Maintenance & Upstream Tooling
  └── [ ] BLD-02: Android Gradle Plugin 10 & Kotlin DSL forward compatibility tracking
```

---

## 🚨 Phase 7: Functional & Data Integrity Defect Remediation

### 1. Persist Ad-Hoc Quick Item Names in Sales & Receipts (FIX-01)
- **Component**: `DatabaseHelper`, `SalesDao`, `SalesRepository`, `TransactionLine`
- **Priority**: **P0 (Blocker)**
- **Issue**:
  When a cashier enters an unbarcoded quick item (e.g. *"Ice Candy"*, *"Eggs x6"*, *"Garlic"*) via `QuickItemSheet`, `line.quickLabel` is passed into `SalesRepository.processCheckout()`, but is **omitted from the `sales` table insert** because the table lacks a label column.
  When viewing receipts in `SalesHistoryScreen`, `SalesDao.getTransactionLines` runs:
  ```sql
  SELECT s.item_id, s.quantity_sold, s.total_price,
         COALESCE(i.name, 'Deleted item') AS name
  FROM sales s LEFT JOIN items i ON i.id = s.item_id
  ```
  Since `item_id` is null for quick items, the line permanently displays as **`"Deleted item"`** instead of the entered name.
- **Root Cause**:
  Lack of a dedicated `quick_label` or `custom_name` column in the `sales` SQLite table schema.
- **Alternatives & Proposed Solutions**:
  - **Option A (Recommended — Schema v5 Migration with Self-Healing)**:
    1. Increment database version to `5` in `DatabaseHelper`.
    2. Add migration block in `_upgradeDB`:
       ```sql
       ALTER TABLE sales ADD COLUMN quick_label TEXT;
       ```
    3. Include `quick_label` in defensive `verifySchemaIntegrity` startup check.
    4. Update `SalesRepository.processCheckout` to include `'quick_label': line.quickLabel` in `saleMap`.
    5. Update `SalesDao.getTransactionLines`:
       ```sql
       SELECT s.item_id, s.quantity_sold, s.total_price,
              COALESCE(i.name, s.quick_label, 'Quick Item') AS name
       FROM sales s LEFT JOIN items i ON i.id = s.item_id
       ```
    6. Update `SalesDao.getSalesForExport`:
       ```sql
       COALESCE(i.name, s.quick_label, 'Quick Item') AS item_name
       ```
  - **Option B (Query-Only Hotfix — Zero Migration)**:
    Change fallback string in `SalesDao.getTransactionLines` from `'Deleted item'` to `'Quick Item'`. 
    *Drawback*: Generic label only; loses the cashier's custom description ("Ice Candy").
- **Verification Plan**:
  Add unit tests in `test/daos_test.dart` and `test/repositories_test.dart` asserting that checkout with an ad-hoc item preserves `quickLabel` in `getTransactionLines` and CSV exports.

---

### 2. Include Already-Expired Goods in Expiry Alerts (FIX-02)
- **Component**: `ItemDao`, `Item`, `DashboardScreen`
- **Priority**: **P1 (High)**
- **Issue**:
  `ItemDao.getExpiringItems` and `ItemDao.getExpiringItemCount` use:
  ```sql
  WHERE expiration_date IS NOT NULL
    AND expiration_date >= ? -- bound to today
    AND expiration_date <= ? -- bound to today + 7 days
  ```
  And `Item.isExpiringSoon` checks `expiry.isAfter(now.subtract(const Duration(days: 1)))`.
  If an item expired yesterday or last week, it **drops off the alert completely** and is neither counted in `expiringItemCount` nor shown in queries. In retail operations, items that are *already expired* are higher priority for removal than items expiring in 6 days.
- **Root Cause**:
  Lower bound constraint (`expiration_date >= today`) filtering out past-due inventory.
- **Alternatives & Proposed Solutions**:
  - **Option A (Recommended — Dual Urgency: Expired vs. Expiring Soon)**:
    1. Update `ItemDao.getExpiringItems` to query `expiration_date <= ?` (up to `today + daysAhead`), sorting by `expiration_date ASC`.
    2. Add `bool get isExpired` to `Item` model (`expiry.isBefore(now)`).
    3. On `DashboardScreen`, differentiate tiers in `_buildInsights`:
       - Tier 1 (Critical Red): *"X item(s) already expired — remove from shelf immediately."*
       - Tier 2 (Warning Orange): *"Y item(s) expiring within 7 days."*
  - **Option B (Combined Lower Bound Removal)**:
    Query `expiration_date <= ?` without segmentation, grouping expired and expiring into a single count.
- **Verification Plan**:
  Unit test in `test/daos_test.dart` ensuring items with past expiration dates (e.g. yesterday, 3 days ago) are included in `getExpiringItems` and `getExpiringItemCount`.

---

### 3. Database Seed Payday Logic Correction (FIX-03)
- **Component**: `DatabaseHelper.seedDatabase`
- **Priority**: **P2 (Medium)**
- **Issue**:
  Line 394 in `database_helper.dart` contains:
  ```dart
  // Payday boost on 15th and last day of month
  final isPayday = date.day == 15 || date.day == date.month;
  ```
  Instead of checking whether `date.day` is the end of the month, it checks if the **day equals the month number** (e.g. March 3, July 7, October 10).
- **Proposed Solution**:
  Align with `SalesPredictor`'s validated calendar heuristic:
  ```dart
  final lastDayOfMonth = DateTime(date.year, date.month + 1, 0).day;
  final isPayday = date.day == 15 || date.day >= (lastDayOfMonth - 1);
  ```
- **Verification Plan**:
  Run seed generation test in `test/daos_test.dart` ensuring sales spikes correlate to actual 15th and end-of-month paydays.

---

### 4. Cash Tender Denomination Keypad Logic (FIX-04)
- **Component**: `CheckoutSheet`
- **Priority**: **P2 (Medium)**
- **Issue**:
  Line 340 in `checkout_sheet.dart` filters quick cash buttons using:
  ```dart
  for (final d in _denominations)
    if (d >= total * 0.9)
      DenomButton(label: '₱${d.toStringAsFixed(0)}', onTap: () => _setCash(d)),
  ```
  Because of `total * 0.9`, buttons for amounts **less than the total** appear. For example, for a bill of ₱105, `105 * 0.9 = 94.5`, so the `₱100` button is rendered. When tapped, it replaces the cash amount with ₱100, which is insufficient, disabling the confirm button and displaying negative change (`-₱5.00`).
- **Alternatives & Proposed Solutions**:
  - **Option A (Strict Covering Denominations — Recommended)**:
    Change the condition to `if (d >= total)`. Only buttons that fully cover or equal the total bill appear (e.g., for ₱105, show "Exact (₱105)", "₱200", "₱500", "₱1,000").
  - **Option B (Additive Tapping Mode)**:
    Allow cashier to tap denominations incrementally (e.g. tap ₱100, then tap ₱50 $\rightarrow$ ₱150).
- **Verification Plan**:
  Widget test in `test/phase4_features_test.dart` verifying that for any cart total, only buttons $\ge$ total are displayed, or additive accumulation is supported.

---

### 5. Inventory CSV Export Category Resolution (FIX-05)
- **Component**: `ExportService.buildInventoryCsv`
- **Priority**: **P2 (Medium)**
- **Issue**:
  Under the `"Category"` column header in `tindatrack_inventory.csv`, line 35 outputs `item.categoryId` (`cat_drinks`, `cat_snacks`) instead of the human-readable display name (`Beverages`, `Snacks`).
- **Proposed Solution**:
  Accept category mapping `Map<String, String>` or fetch categories from `ItemDao` in `ExportService.buildInventoryCsv`, mapping `item.categoryId` to its display name with fallback to the raw ID.
- **Verification Plan**:
  Unit test in `test/csv_test.dart` asserting that exported inventory rows contain display names (`Beverages`) rather than IDs (`cat_drinks`).

---

## 🎨 Phase 8: Complete UI Semantic Token Modernization (Light & Dark Mode Neutrality)

### 1. Neutralize `CheckoutSheet` "TOTAL DUE" Container (THEME-01)
- **File**: `lib/widgets/sheets/checkout_sheet.dart` (lines 198–240)
- **Issue**: Hardcoded `Colors.teal.shade50`, `Colors.teal.shade700`, `Colors.green.shade100`, and `Colors.green.shade900` produce a bright pastel mint container on top of dark modal sheet backgrounds in Dark Mode.
- **Solution**:
  - Background: `Theme.of(context).colorScheme.primaryContainer`
  - Subtitle & Header: `Theme.of(context).colorScheme.onPrimaryContainer`
  - Amount Text: `Theme.of(context).colorScheme.primary`
  - Savings Badge: `Theme.of(context).colorScheme.tertiaryContainer` with text in `Theme.of(context).colorScheme.onTertiaryContainer`.

---

### 2. Neutralize `SalesHistoryScreen` Quantity Badges (THEME-02)
- **File**: `lib/screens/sales_history_screen.dart` (lines 206–215)
- **Issue**: Quantity indicator pill uses hardcoded `Colors.teal.shade50` background and `Colors.teal.shade800` text, displaying as a bright pastel pill inside dark expansion tiles.
- **Solution**:
  - Background: `Theme.of(context).colorScheme.secondaryContainer`
  - Text: `Theme.of(context).colorScheme.onSecondaryContainer`

---

### 3. Modernize `ReceiptDialog` Monospace Preview Box (THEME-03)
- **File**: `lib/widgets/dialogs/receipt_dialog.dart` (lines 45–55)
- **Issue**: Monospace receipt container uses hardcoded light paper styling (`Colors.grey.shade100`, `Colors.grey.shade300`, `Colors.black87`), clashing inside dark dialog surfaces.
- **Solution**:
  - Container Background: `Theme.of(context).colorScheme.surfaceContainerHighest`
  - Border: `Border.all(color: Theme.of(context).colorScheme.outlineVariant)`
  - Text: `Theme.of(context).colorScheme.onSurface`

---

### 4. Standardize `StatTile` and `StatCard` Text Tokens (THEME-04)
- **Files**: `lib/widgets/stat_tile.dart` (lines 35, 57), `lib/widgets/stat_card.dart` (line 43)
- **Issue**: Subtitle and label styles use hardcoded `Colors.grey.shade700` and `Colors.grey.shade600`. On dark card surfaces (`#1E222B`), contrast is poor and fails accessibility guidelines.
- **Solution**:
  - Replace hardcoded greys with `Theme.of(context).colorScheme.onSurfaceVariant`.

---

### 5. Standardize `QuickItemSheet` Subtitle Token (THEME-05)
- **File**: `lib/widgets/sheets/quick_item_sheet.dart` (line 50)
- **Issue**: Subtitle hint uses hardcoded `Colors.grey.shade600`.
- **Solution**:
  - Replace with `Theme.of(context).colorScheme.onSurfaceVariant`.

---

## 🛠️ Phase 9: Stock / Utang Integrity & AI Scanner Tuning

### Completed

- **FIX-06 — Stale checkout writes** (`lib/db/daos/sales_dao.dart`, `lib/repositories/sales_repository.dart`): checkout used to write back the whole `Item` cached in the cart (`quantity = cached − sold`), so a restock or price edit made while the item sat in the cart was silently reverted. Stock is now decremented with `UPDATE items SET quantity = quantity - ? … WHERE quantity >= ?`, and only the item id is passed down.
- **FIX-07 — Restock** (`StockMovementDao.restockItem`, `InventoryProvider.restock`): restock looked up the item in the paged in-memory list and silently did nothing for items outside the first 50. It also wrote an absolute quantity and logged the movement separately, swallowing errors. Restock now adds relative to the live row and logs the movement in one transaction. It returns the new quantity (or `null` with `error` set), and the Inventory dialog and AI restock show the real result.
- **FIX-08 — Atomic utang checkout** (`CartProvider.checkout(utangCustomerId:)`): the debt charge used to be written after the sale had committed, with no error handling. It is now recorded inside the checkout transaction for the post-discount total, and an unknown customer rolls back the whole sale.
- **FIX-09 — Void reverses utang** (`SalesDao.voidTransaction`): voiding now adds a `payment` ledger entry ("Sale voided (utang reversed)") and lowers `customers.total_debt` for any charge tied to the receipt. Repeat voids are no-ops.
- **SCAN-01..04 — AI photo scanner** (`lib/widgets/ai_photo_scanner.dart`, `lib/services/object_detection_service.dart`):
  - OCR keywords are matched against `ItemRepository.getAllItems()`, which is loaded in parallel with capture.
  - The image-labeling tier and the `google_mlkit_image_labeling` dependency are removed: its ~400 generic labels never matched product names.
  - Capture uses `ResolutionPreset.high` (720p). `medium` is only 480p on Android, which is too low for small sachet print.
  - The unused stream detector is removed.
- **Tests:** `test/data_integrity_test.dart` adds 10 regression tests covering these cases. 
- **FIX-10 — Customer delete** (`CustomerDao.deleteCustomer`): deletes the customer's `debt_logs` in the same transaction, and throws (with a message in `CustomersScreen`) while `total_debt > 0`. `PRAGMA foreign_keys` was deliberately **not** enabled globally. With the existing `ON DELETE NO ACTION` constraints it would make every item with sales history undeletable, and the app intentionally keeps that history as "Deleted item".
- **FIX-11 — Migration snapshot** (`DatabaseHelper._snapshotBeforeMigration`): reads `user_version` read-only first and copies the file (plus `-wal`/`-shm`) to `tindatrack_pre_migration_v<old>.db` only when an upgrade is pending. An existing snapshot is never overwritten.
- **FIX-12 — Schema v6** (`DatabaseHelper`):
  - Every column is added through an idempotent `_ensureColumn`. `discount_amount`, `parent_item_id` and `pieces_per_unit` are now part of the v5 migration step.
  - The new v6 step rebuilds `sales` when an install from the v2.0 baseline still has `item_id TEXT NOT NULL`. On those installs every quick-item sale failed.
  - `verifySchemaIntegrity` no longer swallows errors. Instead, `main()` shows a startup error screen rather than a blank app.
  - First-open is now guarded against two concurrent callers.
- **FIX-13 — Whole-catalog lookups:**
  - The dashboard tiles use SQL counts (and refresh when stock changes).
  - Inventory search and category filters query the database (debounced; up to 500 results).
  - The tingi parent pickers (Add/Edit Item), the duplicate-barcode check, the tingi unpack parent lookup, and the Inventory CSV export all read the full catalog.
  - `InventoryProvider.totalItems`, `lowStockCount` and `search` were removed so the paged list can't be mistaken for the catalog.
- **FIX-14 — Backup** (`DatabaseHelper.createBackupCopy`): runs `PRAGMA wal_checkpoint(TRUNCATE)` before copying. The settings subtitle no longer promises a restore, since there is no restore flow yet.
- **FIX-15 — Report count:** `COUNT(DISTINCT COALESCE(transaction_id, id))`. Seeded demo sales now get their own `transaction_id`, so they appear in Sales History.
- **Tests:** 3 more regression tests, plus updated customer-delete and migration (v3 → v6) tests. **101/101 tests pass.**


### Open

- **ML-01:** `google_mlkit_object_detection` / `_text_recognition` are on 0.17.x, and 1.0.3 is available. The text-recognition package is pinned to an exact version. Upgrade together and re-test on a device.
- **ML-02:** Set `dev.steenbakker.mobile_scanner.useUnbundled=true` in `android/gradle.properties` to use the Play services barcode model, and distribute split-ABI APKs or an app bundle.

---

## 🔧 Maintenance & Upstream Tooling

### AGP 9.1+ Built-in Kotlin Migration & Gradle 10 Forward Compatibility (BLD-02)
- **Priority**: **P3 (Deferred / Monitoring)**
- **Issue**: Gradle logs deprecation warning: `The option setting 'android.builtInKotlin=false' is deprecated...`.
- **Status**: Non-breaking (builds succeed with exit code 0). Upstream plugins (`mobile_scanner`, `camera`, `sqflite`) are actively migrating to Kotlin DSL and Built-in Kotlin. Monitor plugin updates and toggle `android.builtInKotlin=true` once all transitive dependencies declare compatibility.

---

## 📜 Completed Foundation Archive (Phases 0–6)

All items from the v2.0 baseline have been fully implemented, verified, and backed by automated regression tests:

- [x] **Phase 0: Critical Bug Fixes & Safe Upgrades**
  - PRT-01: Non-breaking upgrade protocol & pre-migration SQLite snapshot (`tindatrack_pre_migration.db`).
  - BUG-01: SQLite migration adding `cost_total` column to `sales` table with self-healing integrity check.
  - BUG-02: Fixed record tuple compilation signature in `test/repositories_test.dart`.
  - BLD-01: Upgraded `mobile_scanner: ^7.4.2` to eliminate KGP build deprecation warnings.
- [x] **Phase 1: Performance & Camera Optimizations**
  - PERF-01: Restricted barcode scanner formats to retail 1D, added tap-to-focus and zero teardown overhead.
  - PERF-02: Medium camera preset (480p on Android; raised to 720p `high` in SCAN-03), ML Kit pipeline decoupling, NMS IoU > 0.35 containment filtering.
  - PERF-03: Paginated catalog queries (`LIMIT / OFFSET`, 50 items/page).
- [x] **Phase 2: UI / UX Overhaul & Theme Persistence**
  - UI-01 & UI-02: Modernized dark theme palette (`#18181B` AppBar, `#121212` Scaffold, `#1E222B` Cards).
  - UI-03: ThemeMode setting (System / Light / Dark) persisted in SQLite `app_settings` table.
- [x] **Phase 3: Functional Requirements Alignment**
  - REQ-01: Camera restock scan mode (`AiPhotoScanMode.restock`) and `RestockScanScreen`.
  - REQ-02: On-device Gradient Boosted Decision Tree (GBDT) regression engine in pure Dart (<2ms).
  - REQ-03: Retained 100% offline-first architecture with local SQLite backup sharing.
- [x] **Phase 4: Sari-Sari Store Specializations**
  - BIZ-01: Wholesale-to-retail *Tingi* unpack breakdown (`UnpackTingiDialog`, dual stock audit entries).
  - BIZ-02: Senior Citizen / PWD 20% statutory discount engine and proportional centavo allocation.
  - BIZ-03: Bluetooth ESC/POS 58mm/80mm binary thermal receipt generation & Android share sheet integration.
  - BIZ-04: Full stock movements audit trail (`StockMovementsScreen`).
- [x] **Phase 5: Architecture & Modularization**
  - Extracted sheets and dialogs (`CheckoutSheet`, `QuickItemSheet`, `CustomerPickerSheet`, `ReceiptDialog`).
  - Split monolith into 4 domain DAOs (`ItemDao`, `SalesDao`, `CustomerDao`, `StockMovementDao`).
  - Shared formatters and validators (`AppFormatters`, `AppValidators`).
  - 86/86 automated unit and regression tests passing at the time (`flutter test`); 101 as of Phase 9.
- [x] **Phase 6: Developer Tooling & DevOps**
  - Git repository initialized on `main` branch with clean `.gitignore`.
