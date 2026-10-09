# TindaTrack v2 — Engineering & Feature Roadmap

This document serves as the master backlog, defect tracker, and engineering roadmap for **TindaTrack v2**. It incorporates findings from the system audit, critical stability bug fixes, camera and ML inference speed optimizations, dark mode design upgrades, academic requirement compliance, and safe non-breaking upgrade protocols.

---

## 📊 Status Matrix & Issue Tracker

| ID | Phase | Component | Priority | Status | Description |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **PRT-01** | Phase 0 | QA / Protocol | **P0 (Critical)** | 🟢 Done | Safe dependency & non-breaking upgrade protocol |
| **BUG-01** | Phase 0 | Database / SQLite | **P0 (Blocker)** | 🟢 Done | Missing `cost_total` column migration in `_upgradeDB` |
| **BUG-02** | Phase 0 | Automated Testing | **P0 (Blocker)** | 🟢 Done | Tuple signature mismatch in `test/repositories_test.dart` |
| **BLD-01** | Phase 0 | Build / Gradle | **P0 (Critical)** | 🟢 Done | Resolve KGP Built-in Kotlin warning (`mobile_scanner ^7.4.2`) |
| **PERF-01** | Phase 1 | Scanner / Camera | **P1 (High)** | 🟢 Done | Barcode autofocus, format filtering & `scanWindow` ROI |
| **PERF-02** | Phase 1 | AI Vision / ML | **P1 (High)** | 🟢 Done | 720p resolution preset & decoupled multi-model pipeline |
| **PERF-03** | Phase 1 | Database / UI | **P1 (High)** | 🟢 Done | Catalog pagination (`LIMIT / OFFSET`) for 1,000+ items |
| **UI-01** | Phase 2 | Design / Dark Mode | **P1 (High)** | 🟢 Done | Replace hardcoded dark text (`black54`, etc.) with theme tokens |
| **UI-02** | Phase 2 | Design / Theme | **P1 (High)** | 🟢 Done | Modernize dark AppBar (`#18181B`) and surface palette |
| **UI-03** | Phase 2 | Design / Contrast | **P1 (High)** | 🟢 Done | Harmonize high-contrast banners and card surfaces |
| **REQ-01** | Phase 3 | Inventory / Camera | **P2 (Medium)** | ⚪ Planned | Camera photo scan-to-restock workflow |
| **REQ-02** | Phase 3 | ML Analytics | **P2 (Medium)** | ⚪ Planned | Align Gradient Boosting model vs. rolling average |
| **REQ-03** | Phase 3 | Cloud / Sync | **P2 (Medium)** | ⚪ Planned | Offline-first sync with queue & connectivity listeners |
| **BIZ-01** | Phase 4 | Sari-Sari Retail | **P3 (Feature)** | ⚪ Planned | Multi-unit *Tingi* bulk-to-piece unpack breakdown |
| **BIZ-02** | Phase 4 | Sari-Sari Retail | **P3 (Feature)** | ⚪ Planned | Senior Citizen/PWD discounts & promotions engine |
| **BIZ-03** | Phase 4 | POS Hardware | **P3 (Feature)** | ⚪ Planned | Bluetooth ESC/POS thermal printing |

---

## 🧭 Phasing & Priority Overview

```
Phase 0: Critical Bug Fixes, Safe Upgrades & Non-Breaking Migration (P0 — Immediate Action)
  ├── Safe Dependency & Plugin Upgrade Protocol (zero conflicts / zero breaks)
  ├── Fix missing SQLite migration for `cost_total` in `sales` table
  ├── Fix compilation errors in `test/repositories_test.dart`
  └── Resolve Flutter Built-in Kotlin / KGP deprecation warning in `mobile_scanner`

Phase 1: Performance & Scanner Latency Optimization (P1)
  ├── Eliminate barcode scanner multi-second latency (autofocus, formats, scanWindow)
  ├── Accelerate AI photo scanner (720p resolution tuning & ML pipeline decoupling)
  └── Paginate inventory database queries (`LIMIT / OFFSET`)

Phase 2: UI / UX Overhaul & Dark Mode Modernization (P1)
  ├── Replace hardcoded black/gray text colors with theme-adaptive tokens
  ├── Redesign dark theme palette (eliminate murky brown AppBar, refine charcoal/slate)
  └── Harmonize high-contrast banners and card surfaces in dark mode

Phase 3: Functional Requirements Alignment (P2)
  ├── Camera photo product capture for inventory restocking
  ├── ML predictive analytics alignment (Gradient Boosting / Seasonal Moving Average)
  └── [OMITTED] Cloud synchronization (Retained 100% offline-first local SQLite architecture)

Phase 4: Sari-Sari Store Specializations & Advanced Features (P3)
  ├── Bulk-to-retail unit breakdown (Tingi unpack mechanics) [COMPLETE]
  ├── Discounts & promotions engine (Senior/PWD & custom markdowns) [COMPLETE]
  ├── Bluetooth ESC/POS thermal printing & receipt sharing (58mm/80mm) [COMPLETE]
  ├── Stock-in movements audit history logs [COMPLETE]
  └── Customizable Light/Dark/System Theme Mode [COMPLETE]

Phase 5: Architecture, Separation of Concerns & Modularization (Tech Debt)
  ├── Screen & business logic decoupling (Extract modal sheets & controllers)
  ├── Consolidate duplicated logic & shared formatters/validators
  ├── Database DAO decomposition (ItemDao, SalesDao, CustomerDao, StockMovementDao)
  └── Edge-case regression test suite & unhandled boundary condition tests (TST-01)

Phase 6: Developer Tooling, Version Control & DevOps
  └── Git repository initialization & clean .gitignore setup [COMPLETE]
```

---

## 🚨 Phase 0: Critical Bug Fixes, Safe Upgrades & Non-Breaking Migration (P0)

- [x] **Safe Dependency & Plugin Upgrade Protocol (Zero-Conflict / Zero-Break Verification)**
  - **Objective**: Ensure that when upgrading plugins (e.g., `mobile_scanner`), build tools (Gradle, Kotlin, AGP), or internal schemas, changes are introduced seamlessly without build failures, runtime conflicts, API signature breaks, or user data corruption.
  - **Verification Checklist**:
    1. **Dependency Compatibility Matrix & Lockfile Auditing**:
       - Verify that bumped versions (e.g., `mobile_scanner: ^7.4.2`) do not conflict with CameraX transitive dependencies used by `camera: ^0.12.0+2` or ML Kit libraries (`google_mlkit_*`).
       - Ensure Gradle JVM compatibility (`JavaVersion.VERSION_17`) and Kotlin versioning (`org.jetbrains.kotlin.android: 2.4.0`) remain unified across all Android subprojects.
    2. **Automated Non-Breaking Database Migration Test**:
       - Create an automated test that boots test databases seeded with v1, v2, and v3 schemas, applies `_upgradeDB()`, and verifies that 100% of existing items, sales history, customer records, and debt logs remain intact with zero crashes or column errors.
       - Implement automatic pre-migration SQLite snapshots (`tindatrack_pre_migration.db`) before any DDL script runs, enabling instant rollback if an unexpected error occurs during schema evolution.
    3. **Continuous Compilation & Interface Contract Checks**:
       - Enforce `flutter analyze` and `flutter test` as blocking verification steps before merging or deploying any changes, preventing type/record signature mismatches (like the `processCheckout` tuple compilation error) from ever reaching production.
    4. **Hardware & Camera Bridge Validation**:
       - Perform real-device smoke tests after plugin updates to verify camera permission handling, barcode detection callbacks, torch toggling, and memory deallocation on Android API 21+ hardware.

- [x] **Fix Missing SQLite Migration for `cost_total` in `sales` Table**
  - **Issue**: Devices upgrading from database versions 1, 2, or 3 crash with `DatabaseException: no such column: cost_total` when completing a sale, viewing dashboard profit, or loading monthly reports.
  - **Root Cause**: `DatabaseHelper._upgradeDB` handles version 4 by adding `cost_price` and `expiration_date` to `items`, but omits `ALTER TABLE sales ADD COLUMN cost_total REAL DEFAULT 0.0`.
  - **Remediation**:
    - Add `ALTER TABLE sales ADD COLUMN cost_total REAL DEFAULT 0.0;` inside `_upgradeDB` for `oldVersion < 4`.
    - Implement a defensive self-healing schema check in `DatabaseHelper` on startup (verify columns via `PRAGMA table_info(sales)` and append missing columns if absent).

- [x] **Fix Compile Errors in `test/repositories_test.dart`**
  - **Issue**: Automated tests fail to compile: `A value of type '({Item item, int quantitySold})' can't be assigned to a variable of type '({Item? item, int quantitySold, String? quickLabel, double unitCost, double unitPrice})'`.
  - **Root Cause**: `SalesRepository.processCheckout` signature was expanded to support ad-hoc quick items and profit tracking, but unit tests were not updated to supply `quickLabel`, `unitCost`, and `unitPrice`.
  - **Remediation**: Update test invocations in `test/repositories_test.dart` (lines 123, 139, 189, 218) to match the new record type and restore CI/test green status.

- [x] **Upgrade `mobile_scanner` for Flutter Built-in Kotlin Support**
  - **Issue**: Build warning appears: `WARNING: Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP): mobile_scanner. Future versions of Flutter will fail to build...`
  - **Root Cause**: Cached `mobile_scanner: 7.4.0` manually applies the legacy Kotlin Gradle Plugin (`apply plugin: 'kotlin-android'`) instead of leveraging Flutter's built-in Kotlin compilation.
  - **Remediation**:
    - Update `pubspec.yaml` to `mobile_scanner: ^7.4.2` (or latest).
    - Run `flutter pub upgrade mobile_scanner` to pull the version migrated to Kotlin DSL and Built-in Kotlin.

- [ ] **AGP 9.1+ Built-in Kotlin Migration & Gradle 10 Forward Compatibility (BLD-02)**
  - **Issue**: Gradle 9.3 logs deprecation warnings across all 13 Android plugins: `WARNING: The option setting 'android.builtInKotlin=false' is deprecated. The current default is 'true'. It will be removed in version 10.0 of the Android Gradle plugin.`
  - **Risk Analysis**: Not currently breaking builds (verification confirmed `gradlew :app:assembleDebug` succeeds with code 0). However, future Gradle 10 / AGP 10 updates will reject `android.builtInKotlin=false` and legacy `org.jetbrains.kotlin.android` plugin declarations.
  - **Remediation**:
    - Audit all third-party Android plugin subprojects for AGP 9+ built-in Kotlin compatibility.
    - Transition `android.builtInKotlin=true` in `gradle.properties` when plugin dependencies support native Built-in Kotlin compilation.

---

## ⚡ Phase 1: Performance & Scanner Latency Optimization (P1)

- [x] **Eliminate Barcode Scanner Latency & Multi-Second Recognition Delay**
  - **Issue**: Pointing the camera at a product barcode takes several seconds to recognize or fails to scan promptly.
  - **Root Causes**:
    1. **Unfiltered Barcode Formats**: In `ScannerScreen`, `MobileScannerController()` is initialized with no format restrictions, forcing ML Kit to search every frame for all 13+ 1D/2D formats (QR, Aztec, Data Matrix, PDF417, Codabar, Code 39, Code 93, Code 128, EAN-8, EAN-13, ITF, UPC-A, UPC-E). This significantly increases per-frame inference time.
    2. **Autofocus Hunting at Close Range**: Holding a phone 10–20 cm from a small barcode causes camera focus hunting on budget/mid-range devices. No auto-focus tap or macro/zoom configuration exists on the controller.
    3. **Missing `scanWindow` Region-of-Interest (ROI)**: While the UI draws a yellow visual framing box (`250x150`), `MobileScanner` does not configure `scanWindow`. ML Kit scans the entire high-res viewfinder rather than cropping inference strictly to the center box.
    4. **Inconsistent Formats Between Screens**: In `EditItemScreen`, `_BarcodeSheet` restricts formats *only* to `[BarcodeFormat.ean13]`, which completely fails on items with UPC-A or Code 128 barcodes.
    5. **Camera Teardown Loop (`stop()` / `start()`)**: On scan detection, calling `await scannerController.stop()` and `start()` tears down the Android camera HAL, introducing frame freezes and stutter between scans.
  - **Remediation**:
    - Restrict `MobileScannerController.formats` to common retail 1D formats (`[BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE, BarcodeFormat.code128]`).
    - Provide a calibrated `scanWindow: Rect` corresponding to the HUD viewfinder so ML Kit processes only the center crop, drastically reducing pixel processing area.
    - Set `detectionSpeed: DetectionSpeed.normal` or `noDuplicates`.
    - Enable tap-to-focus on the camera preview to lock immediately on close-up barcodes.
    - Keep `scannerController` running continuously without `stop()`/`start()` hardware teardowns, debouncing in memory.

- [x] **Accelerate AI Photo Scanner (Resolution & Multi-Model Inferences)**
  - **Issue**: Capturing a photo takes 2–5 seconds on budget and mid-range devices before findings appear.
  - **Root Cause**:
    - Camera initializes at `ResolutionPreset.high` (1080p/4K), causing large memory footprints and slow disk JPEG encoding.
    - `_captureAndAnalyze` runs three heavy ML models concurrently via `Future.wait`: Object Detection + Image Labeling + Latin OCR on the multi-megapixel image.
  - **Remediation**:
    - Change camera resolution preset to `ResolutionPreset.medium` (720p), which is optimal for OCR and mobile labeling while drastically cutting inference latency.
    - Optimize inference sequence: run lightweight Object Detection and OCR first; only trigger Image Labeler if OCR yields low-confidence text matches.
    - Avoid full disk roundtrips where streaming camera image frames or in-memory buffers can be passed directly.

- [x] **Fix AI Photo Scanner Overcounting & Multi-Item False Positives**
  - **Issue**: Scanning a single physical product consistently generated multiple detected items or inflated quantities (e.g. 1 can mistaken as 3 cans, or 1 noodle pack matching multiple sibling flavor variants).
  - **Root Causes**:
    1. **ML Kit Object Detector Over-Segmentation**: Without spatial filtering, ML Kit generated 2–4 sub-bounding boxes per item (outer packaging, logos, labels, caps), inflating `detectedObjects.length` and setting quantity > 1.
    2. **Ubiquitous Packaging Stop-Words**: Words like "sachet", "instant", "powder", "noodles", "bottle" qualified as solo tokens, matching unrelated items store-wide.
    3. **Lack of Dominant Match Pruning**: When OCR returned product keywords, all items meeting minimum threshold were returned regardless of whether one candidate had a dominant score.
    4. **Unselective Cart Commit**: The review dialog only had an "ADD ALL" button with no individual item selection or quantity adjustment.
  - **Remediation**:
    - Implemented `ObjectDetectionService.filterDistinctBoxes`: minimum area filtering, containment suppression (>50% area overlap inside larger parent), and IoU NMS (>0.35).
    - Added `_genericGroceryStopWords` in `item_matcher.dart` prohibiting ubiquitous packaging terms from triggering solo matches.
    - Implemented dominant match pruning in `matchItemsToKeywords`: if top match score $\ge 2$, strictly lower-scoring runner-ups are dropped, ranking ties by name token coverage ratio.
    - Upgraded review card in `AiPhotoScanner` with interactive quantity steppers (`-` / `+`) and per-item "+ Add" buttons alongside "Confirm Add" / "Add All".

- [x] **Catalog Database Pagination & Virtualization**
  - **Issue**: `getAllItems()` in `DatabaseHelper` loads all catalog rows into memory at once.
  - **Remediation**: Migrate from full in-memory list loads to paginated queries (`LIMIT / OFFSET` or cursor-based scrolling) in `InventoryScreen` to guarantee 60 FPS when store inventories scale past 1,000 SKUs.

---

## 🎨 Phase 2: UI / UX Overhaul & Dark Mode Modernization (P1)

- [x] **Eliminate Hardcoded Dark Text in Dark Mode**
  - **Issue**: Text rendered with hardcoded `Colors.black54`, `Colors.black87`, or `Colors.black26` is illegible against dark backgrounds (`#121212` / `#1A1A1A`).
  - **Affected Files**:
    - `lib/widgets/empty_state.dart` (subtitle hint text)
    - `lib/screens/dashboard_screen.dart` (empty state cards, chart axis labels)
    - `lib/screens/customers_screen.dart` (phone numbers, debt notes, timestamps, empty state icons)
    - `lib/screens/scanner_screen.dart` (quick item sheets, checkout totals, cashier line items)
    - `lib/screens/inventory_screen.dart` (item subtitles)
  - **Remediation**: Replace all hardcoded black/gray text styles with `Theme.of(context).colorScheme.onSurfaceVariant` or `textTheme.bodyMedium`.

- [x] **Refine Dark Theme Color Palette**
  - **Issue**: The dark `AppBarTheme` uses `backgroundColor: const Color(0xFF1C1600)`, which displays as a muddy, greenish-yellow brown.
  - **Remediation**:
    - Redesign `_buildDarkTheme()` in `lib/main.dart`:
      - App bar: Deep charcoal/slate (`#18181B` or `#1E1E1E`) with vibrant amber accents (`Colors.amber.shade400`).
      - Scaffold background: True OLED/Material dark (`#121212` or `#0F172A`).
      - Cards: Elevated dark slate (`#1E222B` / `#1E1E1E`) with subtle 1px border outlines (`Border.all(color: Colors.white12)`).

- [x] **Harmonize Dark Mode Banners and Cards**
  - **Issue**: `MonthlyReportScreen` displays a bright `Colors.amber.shade700` container banner directly underneath the dark app bar, creating an abrasive visual clash.
  - **Remediation**: Use adaptive primary container colors (`colorScheme.primaryContainer`) with corresponding `onPrimaryContainer` text across all screen headers.

- [x] **Customizable Light / Dark / System Theme Mode in Settings**
  - **Requirement**: Allow store owners to explicitly choose their preferred display mode (**System Default**, **Light Mode**, or **Dark Mode**) in the Settings menu rather than exclusively mirroring device system state.
  - **Implementation**:
    - Implemented `ThemeProvider` backed by SQLite key-value settings (`app_settings` table) ensuring persistence across cold starts without external plugins.
    - Added clean **"Appearance"** `SegmentedButton<ThemeMode>` in `SettingsScreen` supporting System, Light, and Dark modes.
    - Bound `themeMode` to `MaterialApp` in `lib/main.dart`.
    - Modernized section headers with adaptive colors (`Theme.of(context).colorScheme.primary`).

---

## 📦 Phase 3: Functional Requirements Alignment (P2)

- [x] **Camera Photo Product Capture for Inventory Restock**
  - **Requirement**: Allow store owners to update inventory by capturing a product photo using the camera.
  - **Implementation**:
    - Upgraded `AiPhotoScanner` with `AiPhotoScanMode.restock`, interactive count steppers, audit trail integration, and out-of-stock recognition.
    - Added full-screen camera restocking via `RestockScanScreen` accessible directly from `InventoryScreen` ("Scan to Restock") and `EditItemScreen` ("Count with camera").
    - Restock updates atomically increment catalog quantities and record audit entries in the `stock_movements` table.

- [x] **Predictive ML Model Alignment (Gradient Boosting vs. Rolling Average)**
  - **Requirement**: Analyze sales data using gradient boosting to predict trends and generate restocking recommendations.
  - **Implementation**:
    - Implemented on-device Gradient Boosted Decision Tree (GBDT) regression engine in `lib/services/sales_predictor.dart` (100% offline, zero external dependencies, fits in <2ms).
    - Features extracted: day-of-week cyclic encodings, payday proximity signals (15th / 30th), 7-day velocity momentum, and moving averages.
    - Integrated with `DashboardScreen` to display forecasted daily projections, growth trend analysis, and prioritized restock recommendations with urgency indicators (Critical, High, Medium).
    - Verified with comprehensive test suite in `test/sales_predictor_test.dart`.

- [x] **[OMITTED] Offline-First Cloud Synchronization Engine**
  - **Decision**: Excluded per direct user requirement.
  - **Rationale**: TindaTrack is architected as a 100% offline-first local SQLite system tailored for Philippine sari-sari stores. Retaining purely local storage guarantees zero cloud subscription costs, privacy, instant sub-millisecond query responses, and reliable operation without mobile data or internet access. Full database backup, migration snapshots, and file sharing are already provided locally via SQLite backup export (`tindatrack_backup.db`).

---

## 🛒 Phase 4: Sari-Sari Store Specializations & Future Features (P3)

- [x] **Cost Price & Gross Profit Tracking** *(Implemented in v2.0)*
- [x] **"Utang" / Customer Credit Ledger (*Palista*)** *(Implemented in v2.0)*
- [x] **Quick Custom Item Entry (Unbarcoded Loose Sales)** *(Implemented in v2.0)*
- [x] **Camera Torch / Flashlight Toggle** *(Implemented in v2.0)*
- [x] **Perishable Goods Expiration Date Tracking** *(Implemented in v2.0)*
- [x] **One-Tap Peso Quick Cash Tender Keypad** *(Implemented in v2.0)*
- [x] **Full Local SQLite Database Backup & Sharing** *(Implemented in v2.0)*

- [x] **Multi-Unit / *Tingi* Packaging Breakdown**
  - Support buying wholesale and selling retail (e.g., 1 Box of 10 sachets $\rightarrow$ 10 single sachets).
  - Added `parent_item_id` and `pieces_per_unit` fields to `items` table and models.
  - Implemented atomic `DatabaseHelper.unpackTingiBox` transaction that decrements wholesale box count, increments retail units count, and records two matching audit log entries.
  - Added Tingi configuration in `AddItemScreen` and `EditItemScreen`, Tingi badge in `InventoryScreen`, and one-tap "Unpack Box" dialog with real-time conversion preview.

- [x] **Discounts & Promotions Engine**
  - Cart-level and item-level discounts (percentage or fixed Peso deduction).
  - Added dedicated Senior Citizen / PWD standard 20% statutory discount deduction compliant with Philippine retail standards (RA 9994 / RA 10754).
  - Added quick discount toggle chips (`None`, `Senior / PWD 20%`, `10% Off`, `Custom ₱`) in `_CheckoutSheet` and automatic proportional discount allocation across sale line items during checkout.

- [x] **Stock Movements Audit Trail Logs**
  - Created full `StockMovementsScreen` with real-time search, category filter chips (`All`, `Restocks (+)`, `Sales (-)`, `Tingi Unpack`, `Void Restores`), item details, timestamps, and reason logs.
  - Accessible directly from `SettingsScreen` and the `InventoryScreen` app bar.

- [x] **Bluetooth ESC/POS Thermal Receipt Printing & Sharing**
  - Implemented `ReceiptPrinterService` for standard 58mm / 80mm mini POS thermal printers via binary ESC/POS command generation (text centering, font scaling, line feeds, and partial paper cut commands).
  - Added formatted plain-text receipts with store header, item breakdown, subtotal, discounts, cash tendered, and change.
  - Added post-checkout `_ReceiptDialog` offering one-tap digital receipt sharing (via Android share sheet), clipboard copy, and ESC/POS thermal command generation.

---

## 🏛️ Phase 5: Architecture, Separation of Concerns & Code Modularization (Tech Debt)

- [ ] **Screen & Business Logic Decoupling (MVVM / Controller Pattern)**
  - **Issue**: Several major screen and widget files have grown beyond 500–700+ lines (`customers_screen.dart` [570L], `dashboard_screen.dart` [640L], `scanner_screen.dart` [640L], `inventory_screen.dart` [510L], `ai_photo_scanner.dart` [708L], `database_helper.dart` [977L]), mixing UI rendering, form validation, business calculations, and direct database queries in single files.
  - **Normative Evaluation**: In production Flutter architectures, having single files exceed 400–500 lines is considered technical debt ("Massive Widget" antipattern). The standard industry convention is 150–300 lines per file with clear separation of concerns.
  - **Proposed Architecture**:
    - **Controller / ViewModel Separation**: Extract presentation state and screen operations into dedicated controllers or ChangeNotifier providers (e.g. `CustomersController`, `DashboardController`), leaving screen widgets responsible solely for layout and rendering.
    - **Modal & Sheet Decomposition**: Extract inline bottom sheets (`_CheckoutSheet`, `_TypeDeleteDialog`, `_BarcodeSheet`, debt payment modals) into dedicated widget files under `lib/widgets/sheets/` or feature directories.

- [ ] **Consolidate Duplicated Logic & Shared Formatting Utilities**
  - **Issue**: Redundant helper logic is duplicated across multiple screens:
    - **Currency & Number Formatting**: Handcrafted `₱${amount.toStringAsFixed(2)}` strings and comma separators repeated across 6+ screens instead of a centralized formatter.
    - **Date & Relative Time Helpers**: ISO parsing, `yyyy-MM-dd` date formatting, and "X days ago" calculations re-implemented independently in `DashboardScreen`, `MonthlyReportScreen`, `CustomersScreen`, and `EditItemScreen`.
    - **Form Validation**: Identical validation rules (`validateNotEmpty`, `validatePositiveNumber`, `validateBarcode`) duplicated across item and customer entry forms.
  - **Remediation**:
    - Centralize into `lib/utils/formatters.dart` (`AppFormatters.peso(...)`, `AppFormatters.date(...)`).
    - Create `lib/utils/validators.dart` for reusable form validation functions.
    - Extract common UI primitives (`MetricCard`, `SectionHeader`, `SummaryTile`) to eliminate repetitive container styling.

- [ ] **Database DAO (Data Access Object) Decomposition**
  - **Issue**: `DatabaseHelper` has expanded to 1,142 lines, acting as a "God object" combining connection management, migrations, items CRUD, sales queries, customer ledgers, debt history, and stock movement logs.
  - **Remediation**: Split query methods into focused DAOs:
    - `ItemDao` / `ItemRepository`
    - `SalesDao` / `SalesRepository`
    - `CustomerDao` / `CustomerRepository`
    - `StockMovementDao`
    Keep `DatabaseHelper` strictly responsible for SQLite connection pooling, schema lifecycle, and migrations.

- [ ] **Edge-Case Regression Test Suite & Unaccounted Scenario Testing (`TST-01`)**
  - **Objective**: As screens and databases are modularized, new bugs, unhandled edge cases, and unexpected runtime states must be actively prevented with automated regression tests.
  - **Coverage Areas**:
    1. **Financial & Discount Mathematical Boundary Conditions**:
       - Fixed discount > subtotal (ensure cart total clamps at `₱0.00` and never goes negative).
       - Odd centavo rounding & remainder distributions across 3+ items (verify zero cent drift in total revenue).
       - Applying/clearing Senior Citizen & PWD statutory discounts on empty or zero-value carts.
       - Quick ad-hoc items mixed with regular inventoried items during partial or total discounts.
    2. **Multi-Unit / *Tingi* Packaging Edge Cases**:
       - Attempting to unpack when the wholesale parent box has 0 stock (verify state error handling and user notification).
       - Attempting to unpack when a parent SKU was previously deleted or orphaned.
       - Cyclic parent-child references (preventing item A from being parent to item B while item B is parent to item A).
       - Non-positive or non-numeric pack size inputs.
    3. **Customer Credit / *Utang* Ledger Corner Cases**:
       - Customer payment exceeding existing debt (handling credit balance / negative debt).
       - Attempting to delete a customer who still carries an outstanding debt balance.
       - Rapid sequential transactions and ledger pagination for high-volume customers.
    4. **Formatting, Validation & Input Extreme Values**:
       - Malformed or blank barcodes, non-numeric price tags, extreme decimal precision (`₱12.34567`).
       - Date parsing boundary cases (leap years, month rollovers, timezone boundaries).
    5. **Architecture Refactoring Safety Net**:
       - Enforce that every extracted sheet, controller, and DAO maintains 100% test pass rate (`flutter test`) without regressions.

---

## 🛠️ Phase 6: Developer Tooling, Version Control & DevOps

- [x] **Git Repository Initialization & Clean `.gitignore` Setup (`DEV-01`)**
  - **Objective**: Establish version control for TindaTrack v2 to enable checkpoint commits, history audit, rollbacks, and multi-developer collaboration.
  - **Status**: Completed (`main` branch initialized, `.gitignore` hardened against local SDK properties, gradle caches, and SQLite databases, initial root commit `bb1c144` created across 74 project files).
  - (Optional) Configure remote repository origin (GitHub/GitLab) for cloud source backup whenever desired.
