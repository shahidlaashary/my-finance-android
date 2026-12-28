# AI Music engine status

AI Music is being built as a mobile-only, offline-capable Android product. The phone itself will download, load and run the music-generation models. No computer, Mac, LAN engine, external server, Firebase Function or paid generation API is part of the required generation architecture.

## Current implementation

- AI Music uses its own `ai_music.db` database (fresh schema V1), which stores projects, recordings and generation data.
- A native Kotlin bridge connects Flutter to a custom minimal QVAC Android runtime (v0.25.2), built from the pinned upstream source for only the AudioGen and LLM completion capabilities. It runs through QVAC's isolated Android worker service; diffusion, OCR, translation, speech and unrelated addons are not packaged.
- The connected song-generation path supports ACE-Step 1.5 Turbo Q4 (default), Turbo Q8 (higher precision) and SFT Q8 (quality-focused). Only the selected profile's catalog assets are checked/downloaded. Existing cached model files are retained; Q8 profiles are blocked unless conservative device-memory thresholds are met. No 22 GB model is offered or downloaded.
- AI Lyrics uses a separate on-device Qwen3 1.7B Q4 language model through the QVAC LLM completion capability in the same minimal runtime as ACE-Step AudioGen. LLM model loading has a bounded 10-minute timeout and keeps downloaded model files when a load fails. Users can generate lyrics from a song idea or enter their own lyrics; generated lyrics remain editable before song generation.
- Generation returns a local PCM-derived WAV master, which is imported into the shared managed-media library and sent through the existing Content ID fingerprint workflow.
- Runtime preflight checks Android 10+, ARM64, at least 5 GB free storage and 768 MB available-memory headroom. A RAM-aware compatibility/balanced/performance profile selects GPU use and inference steps; low-memory devices receive a shorter recommended song-length limit. QVAC's native AudioGen and llama.cpp model-fit assessments now run before downloads; a measured does-not-fit verdict blocks download, while unknown remains explicitly inconclusive.
- Song projects and voice consent records are stored locally.
- Original Pakistani/Saraiki-inspired voice-style descriptions are available; these are not trained singer voices.
- Authorized custom voice-reference recordings are saved with consent/revocation records and passed to ACE-Step `referenceAudio` for timbre conditioning during generation. This guides vocal timbre/style; it is not exact voice cloning or per-speaker LoRA training.
- Final audio import to the shared managed-media library, fingerprinting and first-pass originality reporting are implemented.
- The DAW now supports audio-track import, per-track gain/pan/offset, mute/solo, non-destructive trim metadata applied during WAV mixdown, destructive split-to-two-WAV segments, track reordering, effects during mixdown, WAV export and project-persisted Standard MIDI note data/export.
- DAW import/split/export staging files are cleaned up on failures; MIDI and trim persistence/validation have automated database tests.
- AI engine actions are mutually exclusive in the Create UI, and the active native coroutine can be cancelled.
- Device capability is shown on the Create screen. Low-memory phones use a compatibility profile (CPU path where applicable, fewer inference steps and a shorter duration ceiling); the UI warns users rather than claiming unsupported hardware can run full-length generation.
- Generation jobs and live progress are persisted in `generation_jobs`. Queued/running jobs left by process termination are marked failed with a retry explanation when AI Music is opened again; generation itself does not automatically resume mid-song.
- Weirdness, style influence and the saved song-section order are included as explicit creative guidance in the generation caption.
- Get AI models checks QVAC catalog cache metadata for every required ACE-Step component and the Qwen3 lyrics model. Fully cached assets are skipped; only missing or incomplete assets are downloaded (QVAC resumes partial downloads). No cache delete/replace operation is used. Only the three allowlisted ACE-Step profiles are accepted; 22 GB-class models such as MiniMax Music 3 are excluded, with a strict 2 GiB per-asset download ceiling. The total model pack can exceed 2 GiB because it is made of multiple separate assets, but no individual asset at or above 2 GiB is downloaded.
- No hosted demo, browser-based generator, Suno API, paid generation API, Firebase Function, LAN host or external generation server is used. Prompts, AI lyrics, model inference and generated audio stay on the phone.

## On-device engine candidate

QVAC AudioGen with ACE-Step 1.5 is the current candidate because its documentation describes Android arm64 support, CPU inference and Vulkan GPU acceleration. The mobile Turbo model set is about 3.3 GB on first download. The QVAC Kotlin SDK is in preview and distributed through versioned Maven archives. CI downloads the pinned v0.25.2 Android Media archive and verifies SHA-256 before Gradle resolves it. Its Android runtime requires API 29+ and ARM64. CI compilation and real-phone inference are separate acceptance gates.

See [AI Music mobile-only runtime plan](AI_MUSIC_OFFLINE_DEPLOYMENT.md) for implementation and acceptance requirements.

## Not yet implemented / not yet physically verified

- A dedicated model-management screen for pause/resume, explicit cache deletion, model version history and storage cleanup (the QVAC registry currently owns model downloads/cache). A read-only cache inventory now shows the selected cache path, file count and total stored bytes; downloaded models are intentionally preserved and cannot be deleted from this screen.
- Physical-device calibration of QVAC `assessModelFit` verdicts and generation stability; the native fitter is advisory and cannot guarantee speed or prevent every runtime allocation failure.
- Physical-device verification of offline full-song generation, long-duration stability, GPU/CPU fallback and process-death recovery behavior. Automated recovery records interrupted jobs but cannot resume an interrupted inference stream.
- Per-speaker LoRA voice training and exact RVC-style voice conversion.
- Saraiki dialect, phonetic, pronunciation and prosody adaptation.
- A complete visual DAW arrangement editor (waveform timeline, touch drag/drop, clip cut/loop/section editing) and a full SoundFont/sample-based virtual-instrument engine. The MIDI piano roll now has a lightweight local synthesized preview and Standard MIDI export; this is not a full instrument library.
- True vocal/drums/bass stem separation; the current DAW does not claim to separate stems.
- Advanced originality analysis beyond the existing audio/lyrics first-pass checks.

Do not describe any on-device generation release as production-verified until a supported physical Android phone has completed model download, airplane-mode generation, local WAV persistence and Content ID fingerprinting.
