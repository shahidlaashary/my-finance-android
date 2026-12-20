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

- AI Music project, voice-consent, generation-job and originality data are stored in AI Music's `ai_music.db` database.
- Project, voice-consent, generation-job and originality-report records are stored locally.
- Final audio import already connects to the shared managed-media library and the Content ID fingerprint pipeline.
- First-pass originality checks compare audio fingerprints and exact lyric text. They do not yet assess melody, rhythm, arrangement or semantic lyric similarity.
- Built-in voice profiles currently provide original style descriptions; they are not trained singer models.
- Authorized custom voice-reference samples are connected to ACE-Step `referenceAudio` timbre conditioning. This is reference-guided generation, not an exact voice clone; per-speaker LoRA training and RVC-style conversion remain outstanding.
- The Flutter service routes song and lyrics generation through the native on-device runtime only. There is no hosted demo button, external browser redirect, remote generation provider or cloud generation endpoint.

## Integrated native inference runtime

The selected and wired native runtime is QVAC AudioGen with ACE-Step 1.5:
- QVAC documents Android arm64 support, native CPU inference and Vulkan GPU acceleration.
- The app now includes a Kotlin-to-Flutter bridge using the QVAC Android Media Kotlin SDK, its isolated Android worker service and typed audio-generation API.
- AI Lyrics is wired to a separate Qwen3 1.7B Q4 on-device language model; users can generate editable lyrics or provide their own.
- ACE-Step's mobile Turbo Q4 model set is approximately 3.3 GB on first download. The app also exposes optional Turbo Q8 and SFT Q8 variants; conservative memory gates keep these high-memory profiles off low-RAM phones. Get AI models checks each QVAC catalog asset first and downloads only missing/incomplete files; cached assets are never deliberately replaced or downloaded again. 22 GB-class models are excluded and a strict 2 GiB per-asset ceiling blocks any individual catalog asset at or above 2 GiB. The full ACE-Step pack may exceed 2 GiB in aggregate because it consists of multiple separate assets; the limit is per individual asset.
- QVAC's Kotlin SDK is currently preview, is distributed as a versioned Android Maven archive rather than Maven Central, and requires Android API 29+ / arm64-v8a. This must be pinned, checksum-verified and tested before production adoption.
- QVAC AudioGen package code is Apache-2.0. ACE-Step weights and all encoder/model artifacts require their own license checks; the QVAC package license does not replace model licenses.

Reference documentation:
- https://docs.qvac.tether.io/sdk/ai-capabilities/music-generation/
- https://docs.qvac.tether.io/sdk/kotlin-sdk/
- https://docs.qvac.tether.io/sdk/platform-support/
- https://github.com/tetherto/qvac/tree/main/packages/audiogen-ggml

## Mobile runtime implementation sequence

1. [x] Add a native Kotlin Android bridge and keep Flutter as the app UI.
2. [x] Integrate QVAC Android Media v0.25.2; pin the archive and verify its SHA-256 in CI.
3. [partial] Use the QVAC registry/cache for first-run model downloads and progress; a dedicated pause/resume/delete/version manager remains outstanding.
4. [partial] Check Android API 29+, ARM64, 5 GB free storage and minimum available-memory headroom. A RAM-aware compatibility/balanced/performance profile selects GPU use, inference steps and a recommended duration; model-specific fit prediction remains outstanding.
5. [x] Wire ACE-Step Turbo Q4 as the default generation profile and expose optional Turbo Q8 / SFT Q8 variants with conservative device-memory gates.
6. [x] Save the generated PCM master as a local WAV and connect it to the shared managed-media library and Content ID fingerprinting.
7. [partial] Persist generation job state and live progress; queued/running jobs left after process death are marked failed with a retry message when AI Music opens. Automatic continuation of an interrupted inference stream remains outstanding.
8. [ ] Verify airplane-mode generation, output quality and fingerprinting on supported physical Android phones.

## Device compatibility

The native candidate currently targets physical Android arm64 devices on Android 10 / API 29 or newer. This is not a promise that every phone can run full-song generation. The model set is multi-gigabyte and peak working memory varies by model, song duration and backend. The app now applies a conservative RAM-tier profile, a minimum available-memory guard and a shorter recommended duration on low-memory devices; these heuristics are not a substitute for a model-specific fit assessment or physical-device validation.

Low-memory or older phones should still be able to use project writing, lyric editing, recordings, manual editing, library, fingerprinting and other non-generation AI Music workflows. They must not be offered an on-device generation mode that is likely to crash.

## Mobile DAW and Saraiki roadmap

The DAW currently supports multitrack mixing, effects, trim/split, cached waveform thumbnails generated locally by FFmpeg, touch-based track reordering, piecewise volume automation rendered into WAV mixdown, MIDI note editing/export, six lightweight synthesized instrument presets, and on-device replacement-section clip generation that adds a new editable track without overwriting the master. Freeform waveform clip dragging/placement and a full SoundFont/sample-based instrument engine remain outstanding. True vocal/drums/bass stem separation, per-speaker voice training/conversion, Saraiki-specific pronunciation/prosody adaptation and composition-level melody/rhythm/arrangement originality analysis still require separately licensed models, rights-cleared data and device validation. They are not considered implemented merely because their UI cards exist.

Saraiki model adaptation requires rights-cleared Saraiki lyrics and recordings with dialect, phonetic, pronunciation, prosody and native-speaker review annotations. Famous singers' exact voices must not be cloned without authorization. Built-in profiles should remain original style profiles unless an authorized model is separately trained.

## Release acceptance

- [x] No external generation endpoint or browser-based generator is part of the app generation flow.
- [ ] Model download can resume and every file is SHA-256 verified.
- [ ] Runtime refuses a model when the device-fit check fails.
- [ ] Generation works in airplane mode after model download.
- [ ] Generated master is saved locally and survives app restart.
- [ ] Content ID fingerprint is created from the local master without network access.
- [partial] Generation cancellation is wired; queued/running jobs are recovered as failed after app restart and can be retried from the Library. Automatic mid-song resume after process death, low-memory termination and phone restart is not implemented.
- [ ] Validate backgrounding, low-storage and repeated long-generation behavior on supported physical devices.
- [ ] Every shipped model, encoder, runtime and dataset has a documented commercial-use license.
