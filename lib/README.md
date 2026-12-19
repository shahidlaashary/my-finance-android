# Application Architecture

This directory contains the Flutter application source code, organized into application infrastructure, domain modules and app-wide features.

## Project Structure

- `main.dart` — application entry point and startup initialization.
- `app/` — root app configuration, navigation shell, app-level screens and responsive layout.
- `core/` — shared infrastructure such as database access, localization, platform capabilities, security, attachments, preferences, startup and theme.
- `modules/` — independent business/domain areas with their own screens, models and services.
- `features/` — app-wide capabilities used across modules or throughout the application.
- `shared/` — reusable widgets and UI helpers.

## Domain Modules

- `modules/finance/` — wallets, transactions, categories, loans, assets, budgets, goals, recurring schedules, statistics, reports, exchange rates and WhatsApp automation.
- `modules/parties/` — centralized party management and party records shared by Finance and other current or future modules.
- `modules/committee/` — committee cycles, members, installments and payouts.
- `modules/installments/` — installment contracts and payments.
- `modules/partners/` — partner profiles and linked financial records.
- `modules/space/` — My Space, including Docs, Work (Agreements), the Business Catalog, Content ID and AI Music. Content ID database tables are stored in My Space's `space.db`.
- `modules/space/ai_music/` — AI Music creative tools, generation, recording and audio production.
- `modules/space/content_id/` — Content ID domain schema, media library, audio/video fingerprinting and matching, reference library, processing queue and fingerprint management; its database connection is owned by `MySpaceService`.
- `modules/space/catalog/` — Business Catalog and rights-management domain code. The Business Catalog UI and catalog services are owned by My Space.
- `modules/staff/` — staff profiles, attendance and salary records.
- `modules/stock/` — stock and inventory management.
- `modules/vehicles/` — vehicle records, fuel, expenses and related reports.
- `modules/properties/` — property records, tenants, contracts and property-related services.

The Parties module is the shared source for party-management screens and party operations. Other modules should integrate with it rather than creating separate party records or duplicate party-management systems.

## App-wide Features

- `features/dashboard/` — home dashboard and financial snapshot.
- `features/backup_restore/` — Backup & Restore information screen; actual backup and restore are disabled during testing.
- `features/notifications/` — reminders and local notification scheduling.
- `features/recycle_bin/` — supported deleted-record archive and restore flows.
- `features/search/` — global record search.
- `features/security/` — app-lock user interface and security flows.
- `features/settings/` — language, base currency, general preferences and sound settings.

## App Layer

- `app/my_finance_app.dart` — root Material application, routes, theme and app-lock gate.
- `app/screens/main_screen.dart` — primary bottom navigation and central create-action sheet.
- `app/screens/app_modules.dart` — App Modules navigation.
- `app/screens/app_settings_screen.dart` — settings and appearance entry points.

## Automated Test Organization

The repository-root `test/` directory contains the centralized automated test suite. Keep test files in this shared location rather than creating test folders inside individual modules. Use descriptive filenames ending in `_test.dart`; test contents should import the production module they exercise.

## Core Foundations

- `core/database/` — local SQLite database and database platform setup.
- `core/platform/` — platform capability abstractions.
- `core/security/` — secure local app-lock and installation-related services.
- `core/services/` — shared attachment and app-refresh services.
- `core/preferences/` — local preferences and sound/language settings.
- `core/startup/` — startup initialization and coordination.
- `core/theme/` — application appearance and theme settings.

## Data and Platform Boundaries

- Android is the active development and APK testing target.
- Finance uses the shared `DatabaseManager` connection and local `finance.db`.
- My Space owns `space.db`, including Docs, Agreements, Catalog and all Content ID tables.
- AI Music is part of My Space and uses its own `studio.db` for AI Music projects and recordings.
- Database migrations, legacy-schema compatibility and fallback paths are not part of the current development setup unless explicitly requested.
- Cloud synchronization is not currently a complete production feature.
- Backup and Restore are disabled during testing; test data is disposable. Recycle Bin remains an active app feature.
- All automated tests are centralized directly under the repository-root `test/` folder.
- Use package imports (`package:my_finance/...`) to keep file references stable.
- Keep platform/plugin interactions within appropriate core services where practical.

For setup commands, testing, CI workflows, current platform status and development policies, see the [Developer Guide](../docs/DEVELOPER_GUIDE.md). For cross-platform boundaries and validation strategy, see [Cross-platform Architecture](../docs/CROSS_PLATFORM_ARCHITECTURE.md).
