# AI Music: Offline-First Deployment and Completion Plan

## Product requirement

The released Android app must remain usable without internet after the user has downloaded its models and optional language packs. Internet is only for first-time downloads, updates, optional remote compute, and synchronization. The app must never silently fall back to a paid generation API.

## Current repository state

- AI Music projects, voice consent records, generation jobs, and originality reports live in the separate `ai_music.db` database.
- The Flutter app now has a direct local/device-local ACE-Step adapter. It stores the local engine URL and optional API key in platform secure storage, submits `/release_task`, polls `/query_result`, downloads `/v1/audio`, and imports the master into Studio Content ID without Firebase.
- The local adapter is selected whenever a local URL is configured. It does not silently fall back to Firebase if that local service is unreachable. With no local URL configured, the app uses the optional Firebase callable route.
- Firebase Functions call the configured ACE-Step HTTPS endpoint using `ACE_STEP_BASE_URL` and optional `ACE_STEP_API_KEY`.
- Completed audio is imported into Studio Media Library and sent through the existing Content ID fingerprint queue.
- The existing originality report is a first-pass recording fingerprint and exact-lyrics check. It does not prove that a melody, rhythm, arrangement, or lyric meaning is original.
- The Studio production cards are currently roadmap placeholders, not functioning multitrack/MIDI/synth/effects implementations.
- Built-in vocal profiles currently describe original vocal styles. They are not trained singing voices. Custom voice samples are consent-recorded, but conditioning/training against them is not yet implemented.

## Offline architecture required before release

The first local/device-local adapter is now implemented. Remaining work before offline release includes resumable jobs after process death, model download/checksum management, supported-device detection, and end-to-end airplane-mode tests. The architecture has these adapters:

1. **Local device engine**: only enabled on devices for which a compatible model runtime and sufficient RAM/storage/compute are detected.
2. **Local network engine**: optional connection to the user's own phone on the same device-local. The Android device sends requests directly to that host; Firebase must not be in this path.
3. **Self-hosted remote engine**: optional authenticated HTTPS endpoint for users who choose remote compute.
4. **No paid provider adapter**: paid generation APIs are excluded from the product's required execution path.

All generation jobs must be persisted locally and resumable. A network outage must not delete drafts, queued local jobs, downloaded models, recordings, or completed masters. The current device-local adapter records a job before generation, but does not yet resume an interrupted task after app/process termination. When offline, the app must not wait on Firebase callable functions.

## ACE-Step 1.5 engine

ACE-Step 1.5 is the initial self-hosted generation engine candidate. Its upstream project documents Python 3.11–3.12, a recommended CUDA GPU, and support paths for MPS, ROCm, Intel XPU, and CPU. CPU inference is supported but significantly slower; CPU training/LoRA is not recommended.

Upstream quick start (perform while internet is available):

```bash
git clone https://github.com/ACE-Step/ACE-Step-1.5.git
cd ACE-Step-1.5
uv sync
uv run acestep-download --all
uv run acestep-api
```

The upstream API defaults to port 8001. Download and validate all model assets before disconnecting the machine from the internet. Keep model checkpoints on persistent storage. Do not expose an unauthenticated API to the public internet.

For the low-VRAM tier, upstream documents a 2B Turbo DiT-only path with the language model disabled and CPU offload/quantization. A GPU with 4GB VRAM is not equivalent to a phone with 4GB system RAM. The user's previously mentioned 4GB laptop RAM is not sufficient evidence that local generation will be practical.

## Licensing and commercial-use gate

Before bundling or distributing any model, maintain a per-artifact license register for:
- model code and weights;
- text/audio encoders, VAE, vocoders and other dependencies;
- training datasets and any fine-tuning data;
- fonts, samples, loops and sound libraries;
- any downloaded voice sample or custom voice model.

Record the exact upstream URL, revision/hash, license text, attribution obligations, commercial-use permission, redistribution permission, and any restrictions. A permissive code license does not automatically license third-party datasets or every dependency. Do not bundle an artifact until this review passes. No celebrity voice cloning; custom voice use requires explicit, documented authorization and a technically supported consent/revocation workflow.

## Saraiki intelligence workstream

Build a separately versioned Saraiki language/music pack containing:
- dialect and regional vocabulary inventory with speaker-reviewed variants;
- grapheme-to-phoneme/pronunciation lexicon and stress/prosody annotations;
- pronunciation evaluation prompts and human-reviewed reference recordings;
- lyric structure and poetic-form annotations;
- folk rhythm, instrument, and arrangement metadata with rights-cleared examples;
- a correction/feedback workflow that stores user corrections locally and exports opt-in training data.

Do not claim pronunciation accuracy or train a commercial model on scraped/uncleared recordings. Each recording needs documented rights and speaker consent. Have native Saraiki reviewers validate spelling, pronunciation, meter, and generated examples before release.

## Production tools workstream

The following need real local DSP/MIDI implementations and tests before their UI can be marked active:
- multitrack timeline and clip editing;
- stem separation and stem alignment;
- MIDI import/export, piano roll and note editing;
- synth instruments and preset management;
- per-track effects, automation and mastering;
- section replace/extend/remix workflows;
- WAV/FLAC/MP3 export and project recovery.

Do not present placeholder cards as completed tools. Each module must have an offline test fixture and a supported-format/device matrix.

## Content ID and originality

Fingerprint creation must remain local and work offline. Matching against the user's local catalogue can work offline; matching against a global/shared catalogue requires a downloaded catalogue snapshot or later online sync. Fingerprint matches are recording-level evidence, not proof of composition ownership or proof that a new composition is globally unique.

Before publishing a track, show the exact scope and limitations of all checks. Never promise zero similarity to every existing song.

## Release acceptance checklist

- [ ] Fresh install and first-run onboarding tested.
- [ ] Model download, checksum verification, and storage-space checks tested.
- [ ] Airplane-mode launch tested after model download.
- [ ] Song generation completes with network disabled on each supported local hardware tier.
- [ ] Drafts and generation jobs survive app/process restart.
- [ ] Local-network engine works without Firebase access (adapter code is present; integration/airplane-mode acceptance test remains pending).
- [ ] Online self-hosted mode remains optional and uses authenticated HTTPS.
- [ ] No paid API is required or silently invoked.
- [ ] All bundled model/data licenses reviewed for commercial use and redistribution.
- [ ] Saraiki output reviewed by native speakers.
- [ ] Custom voice consent, revocation, deletion and generated-output policy tested.
- [ ] Content ID fingerprinting works offline and limitations are shown.
- [ ] Every Studio production control marked active has working DSP/MIDI behavior and tests.
- [ ] Android APK, static analysis, unit tests and supported-device smoke tests pass.

## Important deployment boundary

Repository changes alone cannot provision the user's phone, install GPU drivers, download multi-gigabyte checkpoints, verify the actual computer Pro GPU, or keep a local service powered on. Those are machine-specific deployment steps. The app can only be certified as fully offline after the local engine is installed and the airplane-mode acceptance tests above pass.

## Mobile runtime research

The QVAC AudioGen native runtime documents ACE-Step support on Android arm64 with CPU and Vulkan GPU backends. Its Android platform package is published separately, and the Kotlin SDK is currently preview; integration must be validated in this Flutter Android project before it is adopted. The QVAC AudioGen package is Apache-2.0; ACE-Step model weights and each encoder's license must be audited independently. The Geode ACE-Step phone conversion is MIT-licensed but uses a different native runtime and model layout; it is a candidate for technical comparison, not yet selected as an app dependency.

