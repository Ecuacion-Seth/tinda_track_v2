# TindaTrack v2

Offline-first point-of-sale and inventory app for Philippine *sari-sari* stores, built with Flutter. Everything is stored on the device in SQLite. There is no server and no account.

## Features

- **Cashier / POS:** barcode scanning (`mobile_scanner`), quick ad-hoc items, cash tender with change, Senior/PWD and custom discounts, and thermal receipts (ESC/POS 58/80 mm).
- **AI photo scanner:** on-device ML Kit object detection (counts products, up to 5 per photo) and text recognition (matches packaging text against the full catalog). It works for checkout and for restock.
- **Inventory:** products, barcodes, cost and sell prices, low-stock and expiry alerts, *tingi* (box-to-piece) unpacking, and a full stock-movement audit trail.
- **Utang ledger:** customer accounts, credit sales charged in the same database transaction as the sale, payments, and automatic debt reversal when a sale is voided.
- **Sales:** receipt history with void and stock restore, a dashboard, monthly reports, and seasonal restock suggestions.
- **Data:** CSV export and full `.db` backup through the share sheet.

## Requirements

| Tool | Version |
| :--- | :--- |
| Flutter | 3.50.x stable (Dart ≥ 3.13; `pubspec.yaml` requires `sdk: ^3.13.0`) |
| Android SDK | Platform 37, Build-Tools 36, Platform-Tools, Command-line Tools |
| Java | The JDK bundled with Android Studio |

The app targets **Android**. Its camera and ML Kit plugins are mobile-only, so web and Windows desktop builds are not supported.

## Getting started

```powershell
flutter pub get
flutter doctor            # the Android toolchain should show ✓
flutter devices           # a phone with USB debugging enabled should be listed
flutter run
```

Use a real phone rather than an emulator. Barcode scanning and the AI photo scanner need a real camera.

On first launch the database is seeded with demo items and 90 days of sample sales. To start fresh with real store data, use **Settings → Clear All Store Data**.

## Tests

```powershell
flutter test
flutter analyze
```

The tests use `sqflite_common_ffi` with an in-memory database, so they run on the desktop without a device.

## Release builds

```powershell
flutter build apk --split-per-abi   # one smaller APK per CPU architecture
flutter build appbundle             # for Play Store distribution
```

## Project layout

```
lib/
  db/            SQLite schema, migrations, seeding (database_helper.dart) and DAOs
  models/        Plain data classes (Item, CartItem, Customer, DebtLog, ...)
  repositories/  ItemRepository, SalesRepository (map rows to models, build checkouts)
  providers/     ChangeNotifier state (Cart, Inventory, Transactions, Theme)
  services/      ML Kit object detection, receipt printing, CSV export, sales predictor
  screens/       Top-level pages
  widgets/       Sheets, dialogs, scanner and POS components
  utils/         Formatters, validators, CSV helpers, OCR keyword matcher
test/            Unit, repository, migration and regression tests
docs/            System analysis & design document
```

## Documentation

- [docs/SYSTEM_ANALYSIS_AND_DESIGN.md](docs/SYSTEM_ANALYSIS_AND_DESIGN.md): actors, use cases, class model, and UI design.
- [IMPROVEMENT_ROADMAP.md](IMPROVEMENT_ROADMAP.md): backlog, defect tracker, and completed work.
