# AI Music open-source model and license policy

Last reviewed: 2026-12-03

## Approved first generation engine

| Component | Selected project | License evidence | Commercial use |
|---|---|---|---|
| Full-song generation | ACE-Step 1.5 | Model card and repository identify MIT | Allowed under MIT, subject to retaining notices and complying with third-party asset/input rights |
| Engine source | ACE-Step 1.5 | Official repository identifies MIT | Allowed to self-host, modify and integrate commercially under MIT terms |

Primary references:
- Model card: https://huggingface.co/ACE-Music/Ace-Step1.5
- Official source: https://github.com/ACE-Music/ACE-Step-1.5
- REST API guide: https://github.com/ACE-Music/ACE-Step-1.5/blob/main/docs/en/API.md

The model card identifies the model as MIT-licensed, states commercial use of generated music is permitted, and describes a training mix of licensed, royalty-free/public-domain and synthetic music. Those are statements by the model publisher, not a guarantee against every third-party claim. Keep the exact model revision, license copy, generation metadata, seed and source-data provenance for each release.

## Model selection policy

- Default model: `acestep-v15-turbo` for a practical first deployment.
- Optional quality model: `acestep-v15-sft`.
- Optional base/editing model: `acestep-v15-base`.
- Only expose a model after checking the exact downloaded weights, model card, repository license and any bundled component licenses at the pinned revision.
- Do not silently substitute a model with a different license.

## Explicitly excluded from the commercial generation path

- Meta MusicGen / AudioCraft pretrained weights: the official MusicGen model card lists CC-BY-NC 4.0 for weights. The code license does not override the non-commercial weights license.
- YuE2 weights: published terms identify CC-BY-NC 4.0 weights and company commercial use requires separate licensing.
- Stable Audio Open: its Community License is conditional and has a revenue threshold/registration requirements; it is not part of the initial no-fee permissive stack.
- Hosted generation websites or APIs: not used as the app's generation backend. A free website plan is not equivalent to an open-source, self-hostable API.

## Hybrid architecture

1. ACE-Step 1.5 provides the base text/lyrics-to-song generation engine, self-hosted on hardware we control.
2. My Finance / Studio keeps the user-facing creation workflow, project database, consent records, job history, media catalogue and Content ID fingerprint handoff.
3. A secure backend gateway submits jobs to the self-hosted ACE-Step REST API. Model credentials and the private engine URL must never be embedded in the Flutter app.
4. Saraiki intelligence is developed as our own layer: dialect-aware lyric drafting, phonetic normalization, pronunciation evaluation, prosody checks, Saraiki folk/Sufi style conditioning and feedback from rights-cleared recordings.
5. Additional open-source tools may be added for stems, MIDI, mastering and analysis only after their code, weights, datasets and commercial terms pass the same review.

## Cost boundary

The selected model has no per-generation license fee under its MIT license. This does **not** make compute, electricity, internet, storage, backups or server hosting free. The first deployment should use hardware we own or a genuinely free compute resource where its terms permit this use. No paid API or mandatory paid subscription is allowed in the generation path. Free cloud GPU quotas are temporary and must never be treated as guaranteed production capacity.

The current i5 laptop with 4 GB system RAM is not a realistic full-song inference host. System RAM is not GPU VRAM. ACE-Step's own guide recommends a GPU-aware configuration; even its low-VRAM mode assumes a compatible GPU and can disable the language-model planner. The Mac Pro model, RAM and GPU must be identified before selecting a local deployment profile.

## Voice and rights safeguards

- Built-in profiles describe broad original vocal characteristics; they are not celebrity voice clones.
- Custom voice conditioning requires explicit, revocable permission covering AI generation and commercial release.
- Training/fine-tuning data must be owned, public-domain, or explicitly licensed for commercial AI training.
- No copyrighted song, artist master, isolated vocal or private recording may be used as training data merely because it can be downloaded.
- A clean fingerprint result is not a guarantee of composition originality or copyright ownership.
