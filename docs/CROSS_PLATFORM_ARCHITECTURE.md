# Cross-platform architecture

## Goal

Maintain one Flutter application and one shared codebase for Android, iOS,
Web and macOS. Reuse domain logic and shared UI where practical, while
isolating platform-specific file, database, media and device behavior behind
appropriate services or adapters.

A shared Flutter codebase does not mean every plugin or workflow is
automatically portable. Each target must pass its own build and functional
validation before being described as supported for release.

## Application layers

- `lib/app/`: application composition, navigation and responsive layout.
- `lib/core/`: shared infrastructure, including database, platform
  capabilities, security, preferences, startup, localization and theme.
- `lib/modules/`: independent business/domain areas and their screens,
  models and services.
- `lib/features/`: app-wide capabilities shared across domain modules.
- `lib/shared/`: reusable UI, common models and utilities.

See [Application Architecture](../lib/README.md) for the current module map
and data ownership.

## Architecture principles

- Keep each shared domain record under one authoritative owner.
- Use the Parties module for shared party records rather than duplicating
  party stores or management screens in other modules.
- Keep platform identification and capability decisions in
  `lib/core/platform/`.
- Keep database selection and platform-specific database setup behind the
  shared database layer.
- Keep file, attachment, notification, app-lock, biometric and media
  integrations behind services where practical.
- Prefer Flutter cross-platform APIs and conditional imports when native
  implementations are required.
- Avoid scattering `dart:io Platform` checks through shared UI and domain
  logic.
- Do not assume a native plugin supported on Android is also supported on
  Web, iOS or desktop.

## Responsive application

Use the shared responsive foundations under `lib/app/`. Preserve the
established mobile navigation and interaction model while progressively
adapting layouts for tablet, browser and desktop sizes. Wider layouts may use
adaptive navigation, keyboard/mouse support and resizable-window constraints
without duplicating business logic.

## Platform status in this repository

- **Android:** active development and APK testing target; the `android/`
  project is committed.
- **iOS:** included in the manually triggered Apple build-check workflow;
  requires macOS/Xcode and platform-specific validation.
- **macOS:** included in the manually triggered Apple build-check workflow;
  requires native validation.
- **Web:** part of the intended shared-codebase direction, but the repository
  does not currently contain a `web/` runner or a dedicated Web build check.
- **Windows:** included in the manually triggered cross-platform build-check
  workflow; it is not currently a primary release target.

The workflow at
`.github/workflows/cross-platform-build-checks.yml` generates Windows,
iOS and macOS runner projects during the CI job and attempts builds. These
temporary CI checks do not add native runner folders to the repository and
do not establish full release readiness. Check the actual workflow result
for the commit under review.

## Development data and schema policy

The current project is in active development and uses disposable test data.
Implement the intended fresh database schema directly.

Do not add database migrations, legacy-record compatibility, fallback schema
paths or old-data preservation code unless the product owner explicitly
requests them. Do not assume development databases contain production
records.

When a schema or data-owner change is needed, update the relevant schema,
models and services together, then add or update focused tests. Keep database
ownership clear between Finance (`finance.db`), Workspace (`workspace.db`) and
AI Music (`ai_music.db`).

## Validation and delivery

1. Review plugin and native API support for the target platform.
2. Keep shared domain logic independent from platform-specific UI and APIs.
3. Run `flutter pub get`, `flutter analyze` and `flutter test`.
4. Build the target using its supported native toolchain.
5. Test device-dependent workflows on real hardware, not only in CI.
6. Update [Developer Guide](DEVELOPER_GUIDE.md) and the focused platform
   documentation when support status or architecture changes.

Android is the current regression baseline. Additional platforms should be
marked release-ready only after their build, storage, database, media,
notifications and other required workflows have been validated on that
platform.
