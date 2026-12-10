<img src="assets/icon.png" alt="TindaTrack icon" width="96" align="right">

# TindaTrack v2

Offline-first point-of-sale and inventory app for Philippine *sari-sari* stores, built with Flutter. Everything is stored on the device in SQLite. There is no server and no account.

## Download

Get the latest APK from the [Releases page](https://github.com/Ecuacion-Seth/tinda_track_v2/releases/latest).

| APK | Use it for |
| :--- | :--- |
| `app-arm64-v8a-release.apk` | **Almost every Android phone from the last 6–7 years. Start with this one.** |
| `app-armeabi-v7a-release.apk` | Older or low-end 32-bit phones |
| `app-x86_64-release.apk` | Emulators and Chromebooks |

Open the APK on your phone and allow installing apps from your browser or file manager when Android asks. If a development build (`flutter run`) is already installed, uninstall it first. It is signed with a different key, so Android refuses to install over it. Uninstalling it deletes its data.

Release APKs are signed with the TindaTrack release key. Its SHA-256 certificate fingerprint is:

```
c7:7e:a7:82:88:4b:c9:6c:2f:e7:c7:c5:e2:48:8a:7c:c6:20:17:fd:78:86:ac:5e:a7:d0:fa:76:17:dd:4d:01
```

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
| For release builds | Also Platforms 35 and 36, NDK 28.2.13676358 and CMake 3.22.1. Gradle installs these on the first release build. |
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
flutter build apk --release --split-per-abi   # one smaller APK per CPU architecture
flutter build appbundle                       # for Play Store distribution
```

APKs are written to `build/app/outputs/flutter-apk/`.

### Signing

Release builds are signed with the keystore described in `android/key.properties`:

```properties
storePassword=...
keyPassword=...
keyAlias=tindatrack
storeFile=C:/path/to/tindatrack-release.jks
```

Git ignores this file and all `*.jks` and `*.keystore` files, so **never commit them**. If `key.properties` is missing, release builds fall back to the debug key. That lets a fresh clone still build, but the result can't be installed over an official release.

Keep a backup of the keystore and its password. Every future update must be signed with the same key, or Android will refuse to install it over the existing app.

### R8 rules

`android/app/proguard-rules.pro` tells R8 to ignore the Chinese, Japanese, Korean and Devanagari text recognizers, which `google_mlkit_text_recognition` references but the app doesn't bundle (it reads Latin text only). Without these rules the release build fails with "Missing class".

### Slow or stuck first build

The first release build downloads several hundred MB (the NDK, SDK platforms, CMake and Gradle libraries) from `dl.google.com`. After that, everything is cached and builds take a few minutes. On an unreliable connection:

- **If the build sits on "Installing…" or "Downloading Android CLI…" for more than about 15 minutes**, the SDK installer has frozen. Stop the build, download the package's zip from `https://dl.google.com/android/repository/` with `curl -C -` (which resumes), and extract it into `%LOCALAPPDATA%\Android\Sdk` (for example `ndk\28.2.13676358` or `platforms\android-35`). Then run the build again.
- **If Gradle fails with "Read timed out"**, raise its timeouts and reduce parallel downloads in `%USERPROFILE%\.gradle\gradle.properties`:

  ```properties
  systemProp.org.gradle.internal.http.connectionTimeout=120000
  systemProp.org.gradle.internal.http.socketTimeout=300000
  systemProp.org.gradle.internal.repository.max.retries=10
  org.gradle.workers.max=2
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
tool/            make_icons.py: redraws the app icon (needs Pillow), then run `dart run flutter_launcher_icons`
```

## Documentation

- [docs/SYSTEM_ANALYSIS_AND_DESIGN.md](docs/SYSTEM_ANALYSIS_AND_DESIGN.md): actors, use cases, class model, and UI design.
- [IMPROVEMENT_ROADMAP.md](IMPROVEMENT_ROADMAP.md): backlog, defect tracker, and completed work.
