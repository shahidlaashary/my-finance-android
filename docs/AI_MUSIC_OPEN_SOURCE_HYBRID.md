# AI Music: zero-license-fee open-source hybrid

## Selection and commercial-use policy

The first generation engine is **ACE-Step 1.5**, self-hosted by us:
- Project and model repository license: MIT.
- The official model card states that generated music may be used commercially.
- No per-song provider API fee or royalty is required when we run the model ourselves.
- Keep the upstream license, model card, version, and attribution notices in the product's third-party notices.

A later secondary adapter may use **YuE original** (not YuE2). Its upstream release describes the model and weights as Apache-2.0 and encourages attribution as “YuE by HKUST/M-A-P”. Re-check the exact checkpoint and all bundled assets before enabling it. YuE2 weights are not part of this free company-use selection because its current terms require companies to contact the authors for a commercial model-weight license.

Do not select a model merely because its source code is open. Review the code license, weight license, dataset terms, output terms, and bundled dependency licenses independently. This is an engineering license review, not a legal opinion.

## Hybrid architecture

1. **Open-source generation layer:** ACE-Step 1.5 Turbo is the default self-hosted engine; ACE-Step Base is selectable for editing-oriented workflows.
2. **Provider gateway:** Firebase callable functions authenticate the app user, validate the request, create a provider task, poll its status, and copy completed audio into the user's Firebase Storage area. Provider credentials stay in Firebase Secret Manager, never in the APK.
3. **Saraiki intelligence layer:** Our own prompts, pronunciation dictionaries, dialect/poetry evaluation, prosody checks, and eventually consent-cleared fine-tuning data are developed independently of the generation engine. These are not yet a trained Saraiki foundation model.
4. **Originality and Content ID:** Generated masters are downloaded into Studio and passed through the existing fingerprint pipeline and first-pass matching report. This does not guarantee melody, rhythm, arrangement, or lyric originality.
5. **Future secondary engine:** Add YuE original only after a reproducible deployment and a fresh license audit. Provider selection must not silently fall back to a model with non-commercial weights.

## Required deployment configuration

The Android UI and callable gateway are committed, but generation will not work until an ACE-Step server and Firebase project are configured.

1. Deploy ACE-Step 1.5 on a machine with a supported GPU and expose its REST API over HTTPS. Do not expose the API server publicly without authentication.
2. Set a strong API key on the ACE-Step server using `ACESTEP_API_KEY`.
3. From the `firebase` directory, set the Firebase secrets:
   - `firebase functions:secrets:set ACE_STEP_BASE_URL` (HTTPS base URL, no trailing slash)
   - `firebase functions:secrets:set ACE_STEP_API_KEY` (same server API key)
4. Ensure the Firebase project's default Cloud Storage bucket is configured.
5. Install and build the Functions package, then deploy the two callables:
   - `npm install`
   - `npm run build`
   - `firebase deploy --only functions:createAiMusicGeneration,functions:getAiMusicGenerationStatus`

Never commit the server URL if it is private, API keys, service-account files, or user voice samples.

## Cost boundary

ACE-Step itself has no per-generation API charge when self-hosted under its open-source license. **Compute is not automatically free**: a cloud GPU instance, bandwidth, Firebase Functions, and Storage may incur infrastructure charges. Do not provision or deploy paid compute without the owner's explicit approval. A local GPU server can avoid rented GPU charges but still uses electricity and must remain online while jobs run.

The previously described Core i5 / 4 GB RAM laptop is not a practical full-song inference host. A Mac Pro may be suitable only after its exact model, RAM, and GPU are checked. Use a supported remote GPU host or a verified local GPU machine; do not promise offline generation on the old laptop.

## Current implementation boundary

- Implemented: authenticated ACE-Step job creation/status gateway; provider key is held as a Firebase secret; output is copied into Firebase Storage; app can poll, download, import the generated master into Studio, and run the existing Content ID fingerprint workflow.
- Not implemented yet: YuE fallback adapter, a trained Saraiki model, Saraiki phoneme/prosody fine-tuning, real custom-voice conditioning/upload, stem separation, MIDI/DAW engine, and composition-level originality analysis.
- Built-in voice choices are descriptive original vocal directions, not a claim that ACE-Step has been fine-tuned to reproduce each voice.
- Do not use unlicensed celebrity voice samples or train on music without the required rights and consent.
