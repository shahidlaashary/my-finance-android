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

## Selected no-fee open-source generation engine
The initial engine is ACE-Step 1.5, self-hosted through its REST API. Its official model card identifies the weights as MIT-licensed and explicitly permits commercial use. The initial model targets are `acestep-v15-turbo`, `acestep-v15-sft` and `acestep-v15-base`. This avoids paid generation APIs and per-song provider fees. The exact model revision and bundled dependencies must still be pinned and license-checked before deployment. See [AI Music open-source model and license policy](AI_MUSIC_OPEN_SOURCE_LICENSES.md).

The model API is asynchronous: submit a task, poll its task ID, then retrieve the completed audio. The app supports two paths: direct local/LAN communication with the user's own ACE-Step server, or an optional authenticated Firebase gateway. The local URL and optional API key are stored in platform secure storage, not in the AI Music SQLite database. ACE-Step's API documents `/release_task`, `/query_result`, `/v1/models`, `/health` and `/v1/audio`.

### Self-hosted gateway configuration
1. Deploy ACE-Step 1.5 on a machine with a compatible GPU and expose its REST API over HTTPS.
2. Enable ACE-Step API-key authentication on that server.
3. Set the Firebase Functions secrets from the deployment environment:
   `firebase functions:secrets:set ACE_STEP_BASE_URL`
   `firebase functions:secrets:set ACE_STEP_API_KEY`
4. Deploy the Functions code and ensure the Firebase project has Cloud Storage configured.
5. Keep the ACE-Step server private behind HTTPS/firewall rules; only the authenticated callable functions should reach it.

The callable backend validates the installation identity, restricts the model allowlist, submits an asynchronous job, polls the provider, copies the completed master into the user's Firebase Storage area and returns a temporary download URL. It also checks that the returned audio URL belongs to the configured ACE-Step host.

**Billing reality:** the model license and per-generation API fee are zero, but Firebase Functions/Storage, a public HTTPS endpoint, GPU hosting, bandwidth and electricity may still have costs. Firebase Functions deployment may require a billing-enabled Firebase plan. Keep usage within free quotas and disable cloud hosting if the project must incur absolutely no monetary charges. A fully zero-cash setup requires running the engine and gateway on hardware/network you already own; availability and speed then depend on that hardware.

**Local/LAN generation adapter is now implemented, but production offline generation is not yet certified.** In AI Music, open the Ethernet/settings icon and enter the ACE-Step computer's private LAN URL (for example `http://192.168.1.20:8001`) and optional API key, then use Save & test. When a local URL is configured, generation goes directly to that host and never silently switches to Firebase. If no local URL is configured, the optional Firebase self-hosted route is used. The local adapter has not yet passed an end-to-end device test, interrupted-job recovery test, or airplane-mode acceptance test. The current 4 GB RAM laptop is not a suitable full-song host; system RAM is not GPU VRAM, and the Mac Pro specifications must be checked before choosing a local deployment profile.

The broader engine roadmap still requires:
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


## Offline-first requirement
See [AI Music Offline Deployment and Release Checklist](AI_MUSIC_OFFLINE_DEPLOYMENT.md). The current Firebase callable path is not offline-capable. A direct local-device/LAN engine adapter, local job queue/resume, downloaded model management, and airplane-mode acceptance tests are required before claiming offline generation.

The current Flutter generation gateway must not be treated as the final architecture. It remains legacy optional online code until the mobile-native inference runtime is integrated and tested. The mobile-only release must disable remote generation by default and must not silently fall back to a remote service.
