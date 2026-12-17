# Developer Guide

This guide contains the project setup, source layout, technology, testing and platform notes that are intentionally kept out of the user-facing root README. It describes the repository as it currently exists; it does not imply that every feature or platform has passed production acceptance.

## Project status

- Active development target: Android.
- The project is a Flutter/Dart application with a shared-codebase direction for Android, iOS, Web and macOS.
- Android is the only native platform project currently committed at the repository root.
- The repository includes automated Flutter tests and GitHub Actions workflows. Passing selected tests or compiling a target does not by itself prove complete end-to-end operation on a physical device.
- Treat current builds and local records as development/testing artifacts, not production releases or the only copy of important information.

## Requirements

- Flutter SDK with a Dart SDK satisfying the constraint in `pubspec.yaml` (`>=3.12.0 <4.0.0`).
- Git.
- Android Studio / Android SDK for Android development.
- JDK 21 for the Android CI build configuration.
- Platform-specific toolchains for additional targets: Xcode on macOS for iOS/macOS, and the Windows desktop toolchain for Windows checks.

Check the local toolchain before building:

```bash
flutter doctor -v
```

## Getting started

From the repository root:

```bash
flutter pub get
flutter run
```

Run static analysis and the automated Flutter tests:

```bash
flutter analyze
flutter test
```

Build an Android release APK:

```bash
flutter build apk --release --no-tree-shake-icons
```

The pull-request verification workflow applies repository-specific Android configuration before building. A normal local build may require the Android SDK, accepted Android licenses and a connected device or emulator.

## Source code organization

The main application source is under `lib/`:

- `lib/main.dart` — application entry point and startup.
- `lib/app/` — root app composition, navigation, app-level screens and responsive layout.
- `lib/core/` — shared infrastructure such as database access, platform capabilities, security, preferences, startup, localization and theme.
- `lib/modules/` — business/domain modules and their screens, models and services.
- `lib/features/` — app-wide capabilities shared across modules.
- `lib/shared/` — reusable UI and helpers.

Important domain areas include Finance, Parties, My Space, Studio, Properties, Staff, Stock, Vehicles, Installments, Committee and Partners. The detailed module map and ownership boundaries are maintained in [Application Architecture](../lib/README.md).

Keep shared domain records under one authoritative owner. For example, use the Parties module for shared party records instead of creating duplicate party-management stores in other modules.

## Technology overview

The dependency manifest in `pubspec.yaml` is the source of truth. The current application uses:

- Flutter and Dart for the shared application.
- SQLite through `sqflite` and `sqflite_common_ffi` for local data.
- Shared Preferences and Flutter Secure Storage for local settings and protected values.
- Local authentication and local notifications for device capabilities.
- PDF, printing, file-picker and path utilities for documents and attachments.
- Audio/video packages and FFmpeg integration for media workflows.
- Native Android Kotlin integration with QVAC for the on-device AI Music runtime.
- ONNX Runtime-based workflows for supported imported models.

Do not treat this summary as a substitute for checking package versions, platform support or licenses in `pubspec.yaml`, native project files and the relevant feature documentation.

## Data ownership and development-data policy

The current local data ownership is separated by domain:

- Finance uses the shared `DatabaseManager` connection and the local `finance.db` database.
- My Space owns `space.db`, including Books, Docs, Agreements, Catalog and Content ID database tables.
- Studio owns `studio.db` for Studio recordings and AI Music project/generation data.
- Media files and generated assets are stored through the relevant app-managed storage services.

Development data is disposable. Backup and Restore are currently disabled, and complete production cloud synchronization is not available.

**Schema and compatibility rule for this project:** during the current development phase, implement the intended fresh schema directly. Do not add database migrations, legacy-record compatibility, fallback schema paths or old-data preservation code unless the product owner explicitly requests it. Do not assume that a development database contains production records.

## Automated tests and CI

- Flutter test files are centralized directly in the repository-root `test/` directory.
- The current root test directory contains 38 `*_test.dart` files covering selected Finance, agreement PDF, My Space, Catalog/Rights, Content ID, storage, platform and Studio/AI Music services.
- Run the suite with `flutter test`. Coverage is selective and does not replace device-level or full workflow testing.

Relevant GitHub Actions workflows:

- `.github/workflows/pr-flutter-verification.yml` — runs `flutter test` and builds a release APK for pull requests targeting `main`.
- `.github/workflows/build-apk.yml` — Android APK build workflow.
- `.github/workflows/cross-platform-build-checks.yml` — manually triggered Windows, iOS and macOS build checks; it generates the platform runner projects during the workflow.
- `.github/workflows/flutter-architecture-checks.yml` and `.github/workflows/ai-music-backend-checks.yml` — additional repository checks.

A workflow being present does not mean that every target has passed or is a supported release. Check the actual workflow run and its logs for the commit being reviewed.

## Platform status and cross-platform direction

The intended direction is one Flutter codebase for Android, iOS, Web and macOS, with shared business logic and platform-specific adapters only where required.

- **Android:** active development and APK testing target; `android/` is committed.
- **iOS:** included in the manual Apple build-check workflow; requires macOS/Xcode validation and any required signing/configuration before release.
- **macOS:** included in the manual Apple build-check workflow; requires physical/native validation before release.
- **Web:** part of the intended cross-platform direction, but a `web/` runner and dedicated Web build verification are not currently present in the repository.
- **Windows:** included in the manual cross-platform build-check workflow; not part of the currently stated primary release targets.

Native file access, audio/video, database and device integrations must be audited individually for each target. Keep platform-specific behavior behind shared services/adapters where practical; do not assume an Android plugin works unchanged on Web or desktop.

See [Cross-platform Architecture](CROSS_PLATFORM_ARCHITECTURE.md) for the architecture and validation approach.

## Feature ownership and scope boundaries

- The Business Catalog and Catalog Rights Management belong to My Space; they are not a separate Studio catalogue.
- My Space Content ID owns media-library registration, fingerprints, matching, processing and reports. Studio owns its recording and AI Music creation workflows and hands media to Content ID through the defined integration.
- Debt Payoff Planner and Asset Depreciation are not part of the current application scope.
- Do not reintroduce removed or relocated feature screens under a different module without confirming the intended ownership.

## Current limitations and acceptance gates

- Android CI compilation and automated tests are useful checks, but physical-device regression is still required for device-dependent features.
- AI Music model download, offline generation, memory behavior, audio persistence and Content ID handoff require acceptance testing on supported physical Android devices. See the [AI Music engine setup](AI_MUSIC_ENGINE_SETUP.md) and [offline deployment notes](AI_MUSIC_OFFLINE_DEPLOYMENT.md).
- Firebase/WhatsApp documentation describes setup and backend scaffolding; it must not be interpreted as proof that a production WhatsApp Business integration is deployed and verified.
- Backup/Restore and complete cloud synchronization are not currently production-ready.
- Additional platform builds require plugin compatibility review and platform-specific end-to-end validation.

## Documentation maintenance

When implementation changes affect architecture, setup commands, database ownership, platform support, test organization or release acceptance, update this guide and the relevant focused document in the same change. Keep the root [README](../README.md) focused on app modules and user-facing capabilities.
