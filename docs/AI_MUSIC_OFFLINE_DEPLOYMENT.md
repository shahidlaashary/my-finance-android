# AI Music: Mobile-only on-device engine

## Non-negotiable product direction

AI Music is a phone-first product. Music generation, voice workflows, audio editing, model management and Content ID work must run inside the Android app on the phone itself.

The released app must not require:
- a computer or Mac;
- a LAN host or companion machine;
- a self-hosted web server;
- Firebase Functions or another cloud generation service;
- a paid generation API or per-song credits.

Internet is optional for downloading model packs, receiving updates and user-enabled synchronization. Once model packs are installed, supported phones must generate songs offline.

## Existing app work

- AI Music has its own `ai_music.db` database, separate from the Studio database.
- Project, voice-consent, generation-job and originality-report records are stored locally.
- Final audio import already connects to Studio Media Library and the Content ID fingerprint pipeline.
- First-pass originality checks compare audio fingerprints and exact lyric text. They do not yet assess melody, rhythm, arrangement or semantic lyric similarity.
- Built-in voice profiles currently provide original style descriptions; they are not trained singer models.
- Custom voice consent records exist, but actual on-device voice conditioning and training are not yet integrated.
- Remote generation has been disabled in the Flutter service while the native phone runtime is being integrated. No generation request should be sent to an external service.

## Candidate native inference runtime

The leading technical candidate is QVAC AudioGen with ACE-Step 1.5:
- QVAC documents Android arm64 support, native CPU inference and Vulkan GPU acceleration.
- The QVAC Android Media Kotlin SDK provides an Android service-hosted runtime and a typed audio-generation API.
- ACE-Step's mobile Turbo model set is approximately 3.3 GB on first download. Model files are stored on the phone.
- QVAC's Kotlin SDK is currently preview, is distributed as a versioned Android Maven archive rather than Maven Central, and requires Android API 29+ / arm64-v8a. This must be pinned, checksum-verified and tested before production adoption.
- QVAC AudioGen package code is Apache-2.0. ACE-Step weights and all encoder/model artifacts require their own license checks; the QVAC package license does not replace model licenses.

Reference documentation:
- https://docs.qvac.tether.io/sdk/ai-capabilities/music-generation/
- https://docs.qvac.tether.io/sdk/kotlin-sdk/
- https://docs.qvac.tether.io/sdk/platform-support/
- https://github.com/tetherto/qvac/tree/main/packages/audiogen-ggml

## Mobile runtime implementation sequence

1. Add a native Kotlin Android bridge and keep Flutter as the app UI.
2. Integrate the QVAC Android Media runtime behind a small native interface; pin the exact release archive and SHA-256.
3. Implement model download manager: resumable downloads, SHA-256 verification, manifest/version checks, free-space preflight, pause/resume, delete and update.
4. Implement device capability preflight using Android ABI, API level, available RAM, storage and runtime model-fit checks. Do not load a model that does not fit.
5. Start with ACE-Step Turbo Q4 as the low-memory full-song profile; offer higher-quality variants only when device-fit checks pass.
6. Generate on-device, save the PCM master locally, import it into Studio and run the existing fingerprint/originality pipeline.
7. Persist task state and recover safely after app backgrounding, process death, low-memory termination and phone restart.
8. Test airplane mode from model loading through completed master and Content ID fingerprint creation.

## Device compatibility

The native candidate currently targets physical Android arm64 devices on Android 10 / API 29 or newer. This is not a promise that every phone can run full-song generation. The model set is multi-gigabyte and peak working memory varies by model, song duration and backend. The app must use a real runtime fit check and explain unsupported hardware clearly.

Low-memory or older phones should still be able to use project writing, lyric editing, recordings, manual editing, library, fingerprinting and other non-generation Studio workflows. They must not be offered an on-device generation mode that is likely to crash.

## Mobile DAW and Saraiki roadmap

Full multitrack editing, MIDI/piano roll, instruments, automation, effects, stem separation, section replacement, voice conditioning and Saraiki-specific pronunciation/prosody require separate native modules and model/data work. They are not considered implemented merely because their UI cards exist.

Saraiki model adaptation requires rights-cleared Saraiki lyrics and recordings with dialect, phonetic, pronunciation, prosody and native-speaker review annotations. Famous singers' exact voices must not be cloned without authorization. Built-in profiles should remain original style profiles unless an authorized model is separately trained.

## Release acceptance

- [ ] No external generation endpoint is called.
- [ ] Model download can resume and every file is SHA-256 verified.
- [ ] Runtime refuses a model when the device-fit check fails.
- [ ] Generation works in airplane mode after model download.
- [ ] Generated master is saved locally and survives app restart.
- [ ] Content ID fingerprint is created from the local master without network access.
- [ ] Backgrounding, process death, cancellation and low storage are handled safely.
- [ ] Every shipped model, encoder, runtime and dataset has a documented commercial-use license.
