# AI Music implementation and engine requirements

## Application structure
- AI Music is a dedicated Studio workspace with Create, Studio, Library and Voices areas.
- The AI Music visual hero reuses the Studio dashboard gradient palette.
- AI Music owns an independent SQLite database named `ai_music.db`; it does not share the Studio catalogue database.
- Fresh schema version: V1. No migration or legacy-data compatibility layer is included.

## Implemented local workflows
- Save song projects with language, genre, mood, model target, duration (up to eight minutes), instrumental mode, vocal range, creativity controls, style influence, excluded styles and selected voice profile.
- Seed original synthetic vocal-style profiles for Saraiki folk/Sufi, Pakistani ghazal/classical/pop, Punjabi folk and qawwali. These are style descriptions, not celebrity voice clones.
- Add custom voice samples only with explicit owner permission; record grant/revoke events and detach revoked profiles from projects.
- Import a finished master into the existing Studio media catalogue. The existing Content ID audio fingerprint pipeline is then run, followed by a first-pass scan against the Studio audio library.
- Save the first-pass originality report in the AI Music database. The report records audio fingerprint matches and exact-lyrics duplicates, and clearly marks its analysis limits.

## Important originality boundary
Audio fingerprints detect matching or similar recordings; exact-lyrics comparison detects exact repeated lyric text. Neither proves that a melody, chord progression, rhythm, arrangement or paraphrased lyric is original. Production-grade melody/rhythm/arrangement and semantic lyric analysis requires dedicated analysis models and a curated reference catalogue. A clean first-pass report must not be presented as a copyright guarantee.

## Generation and production engine still requiring external infrastructure
The project creation interface is implemented, but it does not synthesize audio. Before enabling real generation, configure a licensed music-generation provider or deploy owned generation models behind authenticated Firebase Cloud Functions. Store provider credentials only in server-side Secret Manager. The backend must provide:
- Prompt/lyrics generation and lyric editing with Saraiki dialect, pronunciation and prosody evaluation.
- Vocal and instrumental synthesis, authorized voice conditioning and multi-singer output.
- Audio generation, extend/cover/replace-section and controlled regeneration.
- Stem separation, multitrack arrangement, MIDI transcription/generation and a production DSP engine.
- Effects, automation, synth/plugin hosting, mastering and exports.
- Job queue, progress, cancellation, retries, storage quotas and output lifecycle.
- Rights/consent enforcement, audit logs and provider usage controls.

Do not mark a generation job completed until the backend returns a real audio asset and the app verifies that asset. Do not enable real-person voice cloning without explicit, revocable permission and identity/ownership checks.

## Content ID handoff
Final audio is copied into Studio-managed storage and registered as an imported audio media item. Studio's existing fingerprint job is then executed. The AI Music project stores the linked Studio media ID and managed audio path. The existing fingerprint matcher is used for a first-pass recording-level comparison with the Studio catalogue; deeper musical-composition similarity remains a separate model integration.
