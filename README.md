# My Finance

A local-first personal and business management app built with **Flutter**, **Dart**, **SQLite** and native Android integrations. It combines finance, business modules, personal files, agreements, music production and rights-management tools.

The Android app is the active development and testing target. This README inventories the functionality represented in the current repository, including the Studio and AI Music work added since the previous README update. Code integration, a visible screen and successful automated tests do not by themselves prove end-to-end operation on a physical device; pending validation is identified separately.

## Project Status

- **Development status:** Active development and testing.
- **Primary platform:** Android.
- **Data model:** Local-first; finance records are stored on the device.
- **Testing data:** Disposable. The current test app is not a production data-preservation release.
- **Studio / AI Music:** Core screens, services and native integrations are present in code; full physical-device workflows remain under validation.
- **Release readiness:** Full regression testing, device validation and production hardening remain outstanding.

## Current Code Organization

The current source tree separates app-wide infrastructure, shared capabilities and domain modules:

- `lib/app/` — app shell, startup-facing screens and primary navigation.
- `lib/core/` — shared database, platform, preferences, localization, security, startup and theme infrastructure.
- `lib/modules/` — domain modules: `finance`, `parties`, `committee`, `installments`, `partners`, `properties`, `space`, `staff`, `stock`, `studio` and `vehicles`.
- `lib/features/` — app-wide capabilities such as dashboard, backup/restore information, notifications, Recycle Bin, search, security and settings.
- `lib/shared/` — reusable UI and shared helpers.
- `test/` — centralized automated tests. All test files are directly inside this folder; there are no module-specific test subfolders.

The finance database connection is shared through `DatabaseManager` and currently opens the version-1 `finance.db` schema for fresh test installs. My Space keeps its separate local content database and managed file storage. My Space Content ID maintains its media, fingerprint and processing data layer; Studio AI Music has its own local project/generation database, separate from Content ID.

## Main Navigation

The main bottom navigation currently contains:

1. Home
2. Assets
3. Budgets
4. Goals
5. Loans
6. Stats
7. Txns
8. Wallets

The central **+** action provides shortcuts for creating **Income, Expense, Transfer, Loan, Asset, Budget and Goal** records. Each action opens its corresponding entry form in the shared action sheet.

## Implemented Application Features

### 1. Home Dashboard

- Financial snapshot for assets, receivables and payables.
- Income and expense overview.
- Wallet balance and multi-currency summaries.
- Base-currency consolidated values.
- Overview shortcuts for assets, loans, budgets, goals and recurring transactions.
- Personalized dashboard heading and balance-visibility support.

### 2. Wallets

- Create, edit, archive, restore and delete wallets.
- Multiple wallet types, custom wallet types, icons and currencies.
- Opening balances and live balance updates.
- Manual balance adjustments recorded in transaction history.
- Exclude selected wallets from consolidated totals.
- Wallet-wise transaction history and balance summaries.
- Bank-card style wallet presentation and supported card catalogue data.

### 3. Transactions

- Record Income, Expense and Transfer transactions.
- Transfer between wallets, including different-currency transfers.
- Optional transfer fees.
- Currency conversion details retained with supported transactions so historical records keep their original conversion context.
- Transaction date, time, category, notes and supported attachments.
- Edit, delete and inspect transaction details.
- Transaction filters and wallet balance updates when records are changed.
- Balance-adjustment entries.

### 4. Categories

- Separate income and expense categories.
- Create, edit and delete custom categories.
- Category icons and ordering.
- Category selection in transaction forms and finance views.

### 5. Loans and Parties

- Record **Loan Given** and **Loan Taken**.
- Create and manage party profiles and contact details.
- Link loans to parties.
- Record partial and full repayments.
- Track outstanding amounts, repayment progress and entry history.
- View party ledgers and supported loan attachments.
- Receivable/payable summaries and loan analytics.
- Centralized party management is provided through the separate Parties module and shared by relevant modules.

### 6. Assets

- Add, edit and delete assets.
- Record asset purchases and sales.
- Link supported purchase and sale payments to wallets or loans.
- Update current asset valuation.
- Track purchase value, current value and sale results.
- Manage asset-related repayments and outstanding amounts.
- Asset details, attachments and portfolio analytics.
- Consolidated-balance inclusion control for supported assets.

### 7. Budgets

- Create and manage budgets with category, currency, amount and period.
- Track spending against budget limits.
- View progress and limit indicators.
- Enable, pause and delete budgets.

### 8. Savings Goals

- Create goals with target amounts and dates.
- Optionally link goals to wallets.
- Record contributions and withdrawals.
- Track saved amounts, progress and contribution history.
- View goal totals by currency.

### 9. Recurring Transactions and Schedules

- Create recurring Income, Expense and Transfer schedules.
- Configure frequency, start date and optional end date.
- Pause, resume, edit and delete schedules.
- Add supported attachments to schedules.
- Process due schedules through the app's recurring-transaction service.

### 10. Statistics, Reports and Analytics

- Income, expense and net cash-flow summaries.
- Monthly trends and category breakdowns.
- Wallet and currency-wise summaries.
- Date-range and period filters.
- PDF report export and shareable PDF statements.
- Asset and loan analytics, including status and currency breakdowns.

### 11. Multi-Currency and Exchange Rates

- Assign currencies to wallets and supported finance records.
- Select a base currency for consolidated totals.
- View currency-wise balances without treating different currencies as one amount.
- Refresh exchange rates online where the configured provider is available.
- Manually manage exchange rates and view conversion information, alongside provider-supplied automatic rates where available.
- Use the app-wide base currency for consolidated reporting rather than assigning a separate base currency to each wallet.
- Continue using locally saved exchange-rate information when an online refresh is unavailable; rates may become outdated while offline.
- Store the applicable rate and conversion context with supported transactions; changing a rate later does not rewrite completed transaction history.
- Change wallet currencies with the exchange-rate information required by the currency conversion flow.

#### First-Install Base Currency Selection

- Suggest a base currency during first-time setup using device country signals.
- Detection priority: mobile network country, SIM country, device timezone, then device region/locale.
- Use USD as the fallback when no detected country maps to a supported currency.
- Country detection is designed to work without an internet connection.
- Save the selected base currency after setup; it is not automatically re-detected on subsequent launches.
- Allow the user to select a different base currency manually during setup or later in Settings.

### 12. My Space

My Space is the app's personal file and record area. Its current bottom-navigation order is:

- **Books** — PDF books with an in-app PDF reader.
- **Docs** — document records and related files.
- **+ Add** — the central action for adding books, documents, agreements and Catalog records.
- **Catalog** — the business music catalogue for artists, labels, companies, publishers, distributors, releases, compositions and royalty records.
- **Content ID** — audio/video matching, media comparison, fingerprint library and processing management.
- **Studio** — AI Music and recording workspace.
- **Work** — agreement workspace for agreement records, parties, dates, terms, clauses and attachments.

Catalog is owned by My Space under `lib/modules/space/catalog/`; it is not a second Studio catalogue. Content ID is owned by My Space under `lib/modules/space/content_id/`. Catalog can select/reference files from Content ID's Media Library when a release needs audio. The Catalog at a Glance overview provides direct sections for Artists, Labels, Companies, Publishers, Distributors, Releases, Compositions, Royalties, Holders, Ownerships, Licenses and Claims; section navigation stays inside Catalog.

**Business Catalog**
- Manage artist profiles and their contact, biography, social and streaming-profile information.
- Manage labels, companies, publishers and distributors, and link catalogue records to the relevant business entities.
- Manage releases and track-level metadata, including release type, artwork, UPC, ISRC and associated audio files.
- Register compositions, composition types, original-work details and contributor/credit roles.
- Maintain royalty records for relevant catalogue assets, including reporting, deductions, payment status and wallet-linked receipt workflows where supported.
- Import and export catalogue data and review royalty reports.

**Catalog Rights Management**
- **Holders:** maintain individual or organization rights-holder records.
- **Ownerships:** link a rights holder to a catalogue asset and record ownership shares, asset type and territory.
- **Licenses:** record licensor/licensee permissions, scope and status for catalogue assets.
- **Claims:** record ownership, copyright, licensing or content-match claims and their supporting details/evidence.
- Review rights summaries and recent claim evidence in Rights Reports. Submitted claims are protected from ordinary editing.

Content ID is a dedicated My Space bottom-navigation tab, immediately to the right of the central Add button. It includes Audio Match, Composition Match, Visual Match, Media Comparison, Media Library, Reference Library, fingerprint storage, the processing queue, library-wide fingerprinting, system health and reports. Audio/video fingerprints are persistent reference records; Composition Match stores polyphonic note-event transcriptions and scan history in the existing My Space `space.db`, alongside its verified Basic Pitch ONNX model cache. Media Comparison is comparison-only and does not create/register Audio Match reference fingerprints. Composition Match performs on-device 22.05 kHz polyphonic note transcription, detecting overlapping pitches with note timing and confidence, then compares pitch-class activity with transposition tolerance and dynamic time warping. The model is downloaded and verified on first use, then inference works offline. Results are similarity leads, not legal proof of ownership or infringement; dense mixes and unusual instruments can affect transcription accuracy.

Additional My Space capabilities include:

- Add PDF books using the device file picker.
- Search and filter supported items.
- Organize books using folders and collections.
- View storage information and manage content.
- Store document details such as category, document number, issue date, expiry date, notes and favorites.
- Add supported document attachments.
- Use the dedicated in-app PDF reader.
- Manage agreement records in the Work area, including Draft, Active, Expired and Terminated states.
- Create and edit General and E-Stamp agreements using staged forms and configurable agreement fields.
- Maintain agreement parties and roles, applicant/stamp details, agreement dates, terms, tracks, territories, witnesses, signatures and supporting attachments where applicable.
- Terminate agreements with a recorded date and reason, and reinstate eligible terminated agreements.
- Generate, preview and share agreement PDFs using the selected page size and saved format.
- Configure General and E-Stamp layouts and field visibility, with live/sample PDF previews.
- Maintain reason-based agreement clauses/templates and reuse the relevant clause content in agreements.
- Import and export Business Catalog records and review royalty reports from Catalog.
- Browse agreement template categories such as music-rights, construction and split sheets.
- Manage territory selections using grouped territory data.

### 13. Studio — Music Production Workspace

Studio is a dedicated music production and creative workspace. It owns AI Music and recording tools. My Space separately owns the Business Catalog and Content ID systems.

**Studio navigation**
- Selecting Studio in My Space opens AI Music directly in a full-screen route.
- AI Music retains its own navigation, creation, recording, library and production tools.

**Recording**
- Studio recordings and AI Music data are stored in Studio's separate SQLite database (`recordings` in `studio.db`).
- Sending a Studio recording to Content ID creates a metadata record in My Space's `space.db` that references the original AI Music audio file; it does not copy the audio.
- Content ID deletion removes its registration and generated fingerprints but preserves the shared Studio source. A Studio recording linked to Content ID must be unlinked there before its source can be deleted.

Studio screens and services exist in the repository. Physical-device validation is still needed for recording and AI Music workflows.

### 14. AI Music — On-Device Song and Lyrics Generation

AI Music is part of Studio and uses a dedicated local project/generation database, separate from the My Space Content ID database.

**Integrated in code**
- Flutter AI Music screen and service layer.
- Native Kotlin bridge to the QVAC Android Media runtime.
- ACE-Step 1.5 Turbo Q4 connected as the full-song generation engine.
- Qwen3 1.7B Q4 connected as the on-device AI lyrics model.
- AI Lyrics and My Lyrics workflows: generate lyrics from an idea or provide the user's own lyrics.
- Generated lyrics can be edited before song generation.
- Local AI Music project and generation workflow records, including persisted job state and live progress.
- Interrupted queued/running jobs are marked failed on the next AI Music open and can be retried from the Library; mid-song inference does not automatically resume.
- Adaptive RAM-tier performance profiles select the generation configuration, GPU/CPU path and recommended song-length limit for the device.
- QVAC native AudioGen and llama.cpp memory-fit checks run before model downloads; measured does-not-fit results block the download, while unknown remains inconclusive.
- Low available-memory preflight guard to reduce low-memory worker failures.
- Weirdness, style influence and saved section order are passed as creative guidance in the generation caption.
- Saved draft/failed projects can be generated or retried from the Library.
- Generated PCM audio is written as a local WAV master.
- Generated audio is handed off to My Space Content ID Media Library and its fingerprint workflow, and can be previewed directly from the AI Music Library.
- Multitrack DAW: import audio tracks, arrange track gain/pan/offset, mute/solo, trim and split regions, apply track effects, use volume automation, and export a WAV mix.
- MIDI piano-roll editing with General MIDI SoundFont instruments and percussion, saved note data, audio preview and Standard MIDI (.mid) export.
- Offline AI stem-separation workflow in the DAW using the Demucs v4.1 `htdemucs_6s` model to extract vocals, drums, bass and other stems from a selected audio track.
- RVC voice-conversion workflow in the DAW using user-imported synthesizer, HuBERT and RMVPE ONNX models, with explicit permission confirmation before conversion.
- Local voice-consent records and authorized ACE-Step reference-audio conditioning for generated vocal timbre; these are separate from RVC conversion.
- Saraiki and Urdu language instructions in the lyrics workflow.

**Mobile-first and offline design**
- Song and lyrics inference are intended to run on the Android phone itself.
- No Suno API, paid per-song generation API, hosted demo, browser redirect, LAN host or remote generation server is part of the intended generation path.
- Internet is needed to download model files and app updates. Supported devices are intended to generate offline after the required models are downloaded.
- Android 11+ shared model-cache target: Documents/MyFinance/AIModels, subject to the required storage permission.
- Android 10 uses app-private model-cache behavior.
- The ACE-Step mobile Turbo model set is approximately 3.3 GB in total across separate assets. AI Music blocks any individual model asset at or above 2 GiB; the aggregate pack size can therefore exceed 2 GiB. Actual storage and memory needs depend on the device and runtime.
- The QVAC Android Media runtime is pinned in the native integration and its CI dependency is checksum-verified.

**Language and voice boundaries**
- Saraiki lyrics target natural Saraiki vocabulary and Shahmukhi script.
- Urdu lyrics target native Urdu/Perso-Arabic script.
- Built-in vocal profiles describe original vocal styles; they are not trained copies of famous singers.
- Authorized voice-reference samples guide ACE-Step vocal timbre during generation with explicit, revocable consent.
- RVC conversion is a separate DAW workflow that requires the user to import a compatible, already-trained ONNX model pack and confirm permission to use the voice. The app does not train RVC models on-device.
- Exact voice cloning, per-speaker LoRA training and unauthorized voice use are not supported.
- Dedicated Saraiki dialect fine-tuning and comprehensive phonetic/prosody evaluation require further data/model work and native-speaker validation.
- A real person's voice must not be cloned without explicit authorization.

**Still awaiting physical-device validation**
- Model download and persistent cache behavior across app restarts/reinstall scenarios.
- Full-song generation on supported physical Android phones.
- Offline AI lyrics and full-song generation after model download.
- Real model-memory fit, long-generation stability, cancellation and process-death recovery on physical devices; job-state recovery is implemented, but interrupted inference cannot resume automatically.
- Saraiki pronunciation, dialect quality and vocal output quality.
- End-to-end generated WAV persistence and Content ID fingerprinting on a physical device.
- Demucs stem separation and RVC conversion performance, model compatibility, memory use and output quality across supported physical Android devices.

AI Music is therefore **integrated in code and under device validation**, not yet a fully production-verified generation service. Detailed technical documents:
- [AI Music engine setup and current status](docs/AI_MUSIC_ENGINE_SETUP.md)
- [Mobile-only offline deployment](docs/AI_MUSIC_OFFLINE_DEPLOYMENT.md)
- [Open-source hybrid architecture](docs/AI_MUSIC_OPEN_SOURCE_HYBRID.md)
- [Model and commercial-use license policy](docs/AI_MUSIC_OPEN_SOURCE_LICENSES.md)

### 15. Staff Manager

- Create and manage staff profiles.
- Store contact, job, joining-date and salary details.
- Record salary payments.
- Track attendance.

### 16. Stock Manager

- Create and manage stock items.
- Store item identifiers, categories, units and pricing.
- Record stock movements and quantity adjustments.
- Review item movement history and low-stock information.

### 17. Vehicle Manager

- Manage vehicle profiles and details.
- Record fuel logs, odometer readings and vehicle expenses.
- Track vehicle-related service information and reminders.
- View running costs and cost-per-distance summaries.
- Export supported vehicle reports.

### 18. Installment Manager

- Create installment contracts for supported directions.
- Record payments and payment history.
- Track contract and payment progress.
- Link supported payments to wallets.

### 19. Committee Manager

- Create committees with daily, weekly or monthly cycles.
- Add members and manage turn order.
- Record installments and payouts.
- View schedules, balances, history and member ledgers.
- Optionally link supported installments or payouts to a wallet.

### 20. My Partners

- Create and manage partner profiles.
- Link wallets with a partner.
- Record partner-related transactions.
- Review supported partner transaction history and summaries.

### 21. Properties Manager

- Manage property records and owner information.
- Maintain tenant records.
- Create and manage property contracts.
- Record and manage rent payments.
- Track property maintenance items.
- Review property-related reports and summaries.

### 22. Global Search

- Search supported records across the application.
- Filter results by record type.
- Open matching records and supported details.

### 23. Reminders and Notifications

- Create and manage personal reminders.
- Schedule local device notifications for reminder dates and times.
- Delete reminders and cancel their scheduled notifications.
- Vehicle-related reminders are available in Vehicle Manager.

### 24. Settings, Appearance and Sound

- Configure display name and general app preferences.
- Configure date, week-start and number formats.
- Configure default transaction date and remembered wallet preferences.
- Set the base currency and app language.
- Choose available appearance/theme presets.
- Hide balances on supported screens.
- Configure delete confirmation and haptic feedback.
- Control app sound effects and the app-launch sound through Sound Settings.

### 25. App Lock

- Optional PIN-based app lock.
- PIN secret handling using secure storage and salted hashing.
- Biometric unlock when supported and enrolled on the device.
- Configurable automatic lock timeout.
- Temporary lockout after repeated failed PIN attempts.

### 26. Recycle Bin

- Move supported deleted records into the Recycle Bin.
- Review archived record details.
- Restore supported record types.
- Permanently delete records.

## Limited or Not Yet Production-Ready

The following areas should not be considered complete production integrations:

### WhatsApp

- The app includes a WhatsApp Automation settings screen and reminder options.
- The manual send action opens WhatsApp externally with a prepared message where supported.
- Full official WhatsApp Business API onboarding and dependable automated delivery are not currently complete.
- Verified WhatsApp Business account connection and reliable background automatic message delivery are not complete. The screen's connection state should not be treated as proof of an official WhatsApp API connection.

### Backup and Restore

- Backup and Restore are intentionally disabled during the current testing phase.
- The current screen explains that test data is not exported or restored.
- Production-ready local/cloud backup, restore and recovery workflows remain pending.

### Cloud Services and Synchronization

- Firebase packages are present in the dependency configuration, but a complete production cloud account, remote database, file-storage and synchronization workflow is not available.
- Cloud authentication, cloud backup, automatic synchronization and conflict resolution remain future work.

### Localization

- Multiple language options and localization infrastructure are present.
- Complete translation coverage and final language-by-language review remain outstanding.

## Removed or Not Included in the Current Build

- Debt Payoff Planner and Asset Depreciation are not part of the current app.
- The former Studio-side Business Catalog screens, services, forms and royalty catalogue UI have been moved out of Studio; the current business Catalog is maintained by My Space.
- My Space Content ID owns the Media Library, fingerprint catalogue, audio/video matching, processing queue and reports. Catalog owns Rights Management.

## Technology Stack

- **Framework:** Flutter
- **Language:** Dart
- **Local database:** SQLite / sqflite
- **Preferences:** Shared Preferences
- **Sensitive local secrets:** Flutter Secure Storage
- **Biometrics:** local_auth
- **Notifications:** Flutter Local Notifications and timezone
- **Files:** File Picker, Image Picker and Path Provider
- **PDF:** PDF generation, viewing and printing utilities
- **Audio/video:** audioplayers, record, audio decoding, video_player and FFmpeg integration
- **AI Music:** QVAC Android Media Kotlin SDK with ACE-Step 1.5 Turbo Q4 and Qwen3 1.7B Q4 integration
- **Audio production:** FFmpeg-based audio processing, Demucs stem separation and ONNX Runtime-based RVC conversion workflows
- **Fingerprinting:** local audio spectral-landmark fingerprint engine, polyphonic composition matching and video fingerprint/matching components

## Data and Testing Notes

- Financial records are stored locally on the device.
- My Space uses its own local content database and app-managed file storage.
- My Space Content ID owns the media/fingerprint data layer; AI Music uses a separate local database.
- Cloud synchronization is not currently available as a complete feature.
- Backup and Restore are disabled during testing.
- Test data is disposable. Uninstalling or resetting the test app may remove local records and files.
- Do not use a testing build as the only copy of important financial or personal records.

## Getting Started

### Requirements

- Flutter SDK
- Dart SDK compatible with the constraint in `pubspec.yaml`
- Android Studio or another compatible Android build environment
- Git

### Install dependencies

```bash
flutter pub get
```

### Run on Android

```bash
flutter run
```

### Build a release APK

```bash
flutter build apk --release
```

## Automated Tests

All automated test files are centralized directly in the repository's root `test/` directory. The current tree contains automated tests covering selected finance services, wallets, assets, categories, installments, staff, Catalog and Rights services, Content ID media/fingerprinting/matching, storage, processing and AI Music services.

Run the suite with:

```bash
flutter test
```

Coverage is partial and does not replace full end-to-end testing on physical Android devices. The recent test-file relocation preserved test contents and checked for relative import/export/part references, but the full `flutter test` suite has not yet been run after that relocation.

## Platform Status

- **Android:** active development and APK testing target. AI Music model download and offline inference still require physical-device acceptance testing.
- **iOS, Windows, macOS and Linux:** not yet validated as complete supported releases.

## Repository

https://github.com/shahidlaashary/my-finance-android

## License

Private personal finance project. All rights reserved by Shahid Laashary.


## AI Music engine status

- **Offline song generation:** QVAC ACE-Step 1.5 runs locally. Model downloads are stored outside the APK and support pause/resume while retaining verified partial data.
- **Interrupted generation recovery:** songs are generated as saved sections. Completed WAV sections are checkpointed under the app's private files and reused after an interrupted run; only missing sections are regenerated. This is section-level recovery, not exact latent-state continuation, so transitions can vary.
- **Sample-based MIDI instruments:** FluidSynth-backed GeneralUser GS SoundFont is downloaded once to `Documents/MyFinance/SoundFonts`. Its license notice is stored beside the bank; the SoundFont is not bundled into the APK.
- **Stem separation:** the native Demucs v4.1 `htdemucs_6s` model separates vocals, drums, bass and other. The verified model is stored at `Documents/MyFinance/AIModels/htdemucs_6s_v4_1.safetensors`, is below the 2 GB per-model limit, and is not bundled into the APK. Android execution uses one CPU thread with optional Vulkan compute; low-memory devices may still be constrained by available RAM.
- **RVC voice conversion:** the DAW can load user-imported synthesizer, HuBERT and RMVPE ONNX models from `Documents/MyFinance/AIModels/RVC` and convert selected vocal tracks offline. Each imported model is limited to 2 GB. The app does not train RVC models on-device; the ONNX pack must already be trained/exported, and the user must have permission to use the voice.
- **Saraiki:** the generation prompt now preserves Saraiki wording and Shahmukhi script and includes pronunciation guidance for Saraiki phonemes. This is language conditioning, not Saraiki model fine-tuning. Genuine fine-tuning still requires a licensed, consented Saraiki singing dataset and a compatible training runtime.
- **Composition originality report:** alongside recording fingerprint and exact-lyrics checks, reports compare heuristic tempo, rhythm envelope, dominant pitch contour, pitch-class distribution, energy and zero-crossing texture against previously analyzed AI Music masters. This is a similarity aid, not legal proof of originality or full polyphonic arrangement analysis.
