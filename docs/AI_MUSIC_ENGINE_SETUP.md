# AI Music engine status

AI Music is being built as a mobile-only, offline-capable Android product. The phone itself will download, load and run the music-generation models. No computer, Mac, LAN engine, external server, Firebase Function or paid generation API is part of the required generation architecture.

## Current implementation

- AI Music uses its own `ai_music.db` database (fresh schema V1).
- Song projects and voice consent records are stored locally.
- Original Pakistani/Saraiki-inspired voice-style descriptions are available; these are not trained singer voices.
- Custom voice sample consent/revocation records are stored, but on-device voice conditioning is not yet connected.
- Final audio import to Studio Media Library, fingerprinting and first-pass originality reporting are implemented.
- Remote generation calls have been disabled. The generation button will remain unavailable until the native on-device runtime is integrated; it must not send prompts or lyrics to a remote generation service.

## On-device engine candidate

QVAC AudioGen with ACE-Step 1.5 is the current candidate because its documentation describes Android arm64 support, CPU inference and Vulkan GPU acceleration. The mobile Turbo model set is about 3.3 GB on first download. The QVAC Kotlin SDK is in preview and distributed through versioned Maven archives, so the exact release, checksum, API 29+ requirement and Android integration must be verified in CI and on physical phones before release.

See [AI Music mobile-only runtime plan](AI_MUSIC_OFFLINE_DEPLOYMENT.md) for implementation and acceptance requirements.

## Not yet implemented

- Native Android inference bridge and on-device model manager.
- Resumable model downloads, checksum validation and memory-fit checks.
- Offline full-song generation and process-death recovery.
- Actual custom voice conditioning/training.
- Saraiki dialect, phonetic, pronunciation and prosody adaptation.
- Full multitrack DAW, MIDI, synth/effects, stem separation and advanced originality analysis.

Do not describe these roadmap items as completed until they are implemented and tested on physical Android devices.
