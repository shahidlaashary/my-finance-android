# My Finance

My Finance is a Flutter application for personal and business finance, with a modular Workspace for documents, music, catalog and rights workflows.

## Finance

The main Finance navigation provides:

- **Home** — financial overview and dashboard.
- **Assets** — view and manage assets.
- **Budgets** — create and track budgets.
- **Goals** — manage savings goals.
- **Loans** — manage loans and repayment activity.
- **Stats** — financial statistics and reports.
- **Txns** — review and manage financial transactions.
- **Wallets** — manage wallets and balances.
- **+ Add** — open the shared add sheet for **Income**, **Expense**, **Transfer**, **Loan** and **Asset** entries.

## Workspace

Workspace is an optional top-level app module and is enabled by default. It contains six main tabs:

- **AI Music** — music creation, lyrics, projects, recording and audio-production workflows.
- **Catalog** — manage Creators, compositions, releases, tracks, royalties, stores and distribution platforms.
- **C-ID** — Content ID media library and related audio/video identification, fingerprinting, matching and processing workflows.
- **Rights** — manage rights holders, ownership, licenses, claims, territories and rights reports.
- **Docs** — manage documents and their attachments.
- **Work** — manage General and E-Stamp agreements, agreement records and related vendor-stamp workflows.

Workspace also provides shared search and an Operations Center. Its add menu provides shortcuts to add a document, create an agreement or add a Catalog record.

## Optional App Modules

Open **App Modules** to access enabled modules. Optional modules can be enabled or disabled in **Settings → App Modules**:

- **Workspace** — documents, agreements and music-business workflows. Enabled by default.
- **Properties Manager** — properties, tenants, contracts and related records.
- **Staff Manager** — staff details and related records.
- **Stock Manager** — inventory, purchases and stock levels.
- **Vehicle Manager** — vehicles and related expenses.
- **Installment Manager** — installment plans and payment schedules.
- **Committee** — committee members and contribution records.
- **My Partners** — partner details and shared records.
- **Manage Parties** — centralized party and contact records.

**Exchange Rates** and **Recycle Bin** are available from App Modules independently of the optional-module switches.

## Shared App Features

- Global navigation and shared search.
- App settings, language and appearance preferences.
- Local database-backed records and app-managed files.
- Backup and Restore for app data.
- Recycle Bin for supported deleted records.
- Shared create/edit bottom-sheet infrastructure for supported forms.
- App-wide notifications and security features where supported.

## Technology

- **Flutter / Dart** application.
- **SQLite** local storage using `sqflite`.
- **Shared Preferences** and **Flutter Secure Storage** for local preferences and protected values.
- Firebase packages for the app's configured authentication and callable-function integrations.
- PDF generation, file selection, printing and attachment handling.
- Audio/video processing and playback packages for media workflows.
- Android native integration for supported AI Music runtime capabilities.

The dependency manifest in [`pubspec.yaml`](pubspec.yaml) is the source of truth for package versions and dependencies.

## Development

Requirements and platform setup depend on the target platform. For the current development target, install Flutter and the Android toolchain, then run these commands from the repository root:

```bash
flutter pub get
flutter run
```

Run static analysis and automated tests:

```bash
flutter analyze
flutter test
```

Build a release APK:

```bash
flutter build apk --release --no-tree-shake-icons
```

Android is the active development and APK-testing target. Other platform builds and workflows require their own toolchain and validation; a configured CI workflow alone does not establish release readiness.

## Developer Documentation

- [Developer Guide](docs/DEVELOPER_GUIDE.md) — setup, source organization, tests, CI and platform status.
- [Cross-platform Architecture](docs/CROSS_PLATFORM_ARCHITECTURE.md) — shared-codebase principles and platform validation.
- [Application Architecture](lib/README.md) — source structure, module ownership and data boundaries.
- [AI Music engine setup](docs/AI_MUSIC_ENGINE_SETUP.md) — AI Music runtime and setup notes.
- [All technical documents](docs/)

## Repository

https://github.com/shahidlaashary/my-finance-android

## License

Private personal finance project. All rights reserved by Shahid Laashary.
