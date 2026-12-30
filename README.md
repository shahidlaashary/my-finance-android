# My Finance

My Finance is a Flutter-based personal and business finance application. It combines day-to-day financial management with optional business modules and a dedicated Workspace for music, catalog, rights, content identification, documents and agreements.

## Finance

The primary Finance area has eight navigation destinations:

- **Home** — financial dashboard and snapshot.
- **Assets** — record and manage owned assets.
- **Budgets** — create and monitor budgets.
- **Goals** — track savings and financial goals.
- **Loans** — manage loans, repayments and related activity.
- **Stats** — review financial statistics and visual reports.
- **Txns** — view and manage financial transactions.
- **Wallets** — manage wallets and balances.

The central **+ Add** action opens a tabbed entry sheet for:

- **Income**
- **Expense**
- **Transfer**
- **Loan**
- **Asset**

Finance also includes supporting workflows for categories, recurring schedules, exchange rates, transaction details, attachments, receipts and reports.

## App Modules

The **App Modules** screen provides access to enabled top-level modules. Its AppBar settings icon opens **Manage Modules**, where optional modules can be enabled or disabled. The module cards and settings list are displayed alphabetically.

The optional modules currently defined in the app are:

- **Committee** — committee members and contribution records.
- **Installments** — installment plans and payment schedules.
- **My Partners** — partner details and shared records.
- **Parties** — centralized party and contact records.
- **Properties** — properties, tenants, contracts and related records.
- **Staff** — staff details and related records.
- **Stock** — inventory, purchases and stock levels.
- **Vehicles** — vehicle records and related expenses.
- **Workspace** — agreements and documents in one place, with its additional business and creative work areas.

**Exchange Rates** is also available from the App Modules screen independently of the optional-module switches. **Recycle Bin** is accessed from the main Settings screen.

## Workspace

Workspace is a top-level app module with six tabs:

- **AI Music** — music creation, lyrics, projects, recording and audio-production tools.
- **Catalog** — manage artists/creators, compositions, releases, tracks, royalties, stores and distribution platforms.
- **C-ID** — Content ID media library and audio/video identification workflows, including fingerprinting, matching and processing.
- **Rights** — manage rights holders, ownership, licenses, claims, territories and rights reports.
- **Docs** — manage documents and their attachments.
- **Work** — manage General and E-Stamp agreements and related vendor-stamp records.

Workspace also includes shared search and an Operations Center. Its add actions provide shortcuts for supported document, agreement and Catalog-record workflows.

## App-wide Features

- **Settings** — language, appearance, base currency, backup and restore, security, payment account/QR setup, notifications and reminders, font management and other app preferences.
- **Backup & Restore** — local data backup and restoration for supported app data.
- **Recycle Bin** — review supported deleted records, restore them or permanently delete them.
- **Notifications & Reminders** — local reminders and notification scheduling.
- **App Lock & Security** — available device security and app-lock options.
- **Shared UI** — reusable form, bottom-sheet, navigation, attachment and other common components.

Feature availability can vary by module and platform. Descriptions here identify application areas; they do not imply that every workflow is available on every platform.

## Data Storage

The app uses local databases with separate ownership boundaries:

- **Finance** — `finance.db`.
- **Workspace** — `workspace.db`, including Workspace documents, agreements, Catalog and Content ID data.
- **AI Music** — `ai_music.db` for AI Music projects, recordings and generation-related data.

Local preferences and protected values use platform storage services such as Shared Preferences and Flutter Secure Storage. App-managed files and media are stored through the relevant file and attachment services.

Local Backup & Restore is available for supported app data. Complete production cloud synchronization is not currently available.

## Technology

- **Flutter / Dart** for the application.
- **SQLite** through `sqflite` and `sqflite_common_ffi` for local databases.
- **Shared Preferences** and **Flutter Secure Storage** for preferences and protected local values.
- Firebase packages for configured authentication and callable-function integrations.
- PDF generation, printing, file selection, image handling and attachments.
- Audio/video playback and processing packages for media workflows.
- Native Android integration for supported AI Music runtime capabilities.

The dependency manifest in [`pubspec.yaml`](pubspec.yaml) is the source of truth for package versions and dependencies.

## Development

Android is the active development and APK-testing target. Install Flutter and the Android toolchain, then run these commands from the repository root:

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

Other platform builds and workflows require their own toolchain and validation. A configured CI workflow alone does not establish release readiness.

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
