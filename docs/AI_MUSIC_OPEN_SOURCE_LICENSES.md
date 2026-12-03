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

## On-device architecture

1. QVAC AudioGen with ACE-Step 1.5 Turbo Q4 runs through the native Android runtime on the user's phone.
2. Qwen3 1.7B Q4 provides on-device AI lyrics drafting; users can also write or paste their own lyrics.
3. My Finance / Studio keeps the creation workflow, separate AI Music database, consent records, job history, media catalogue and Content ID fingerprint handoff.
4. Saraiki intelligence is developed as an on-device prompt and language layer: dialect-aware lyric drafting, Shahmukhi script, phonetic normalization, pronunciation evaluation, prosody checks and feedback from rights-cleared recordings.
5. Additional on-device open-source tools may be added for stems, MIDI, mastering and analysis only after their code, weights, datasets and commercial terms pass the same review.
6. No cloud generation gateway, remote inference server, hosted demo website or external browser generation flow is part of the product architecture.

## Cost boundary

The selected on-device models have no per-generation provider API fee. This does **not** make device compute, electricity, internet downloads, storage or app distribution free. No paid API, remote GPU server or mandatory paid subscription is allowed in the generation path.

The current i5 laptop with 4 GB system RAM is not a realistic full-song inference host. System RAM is not GPU VRAM. ACE-Step's own guide recommends a GPU-aware configuration; even its low-VRAM mode assumes a compatible GPU and can disable the language-model planner. The Mac Pro model, RAM and GPU must be identified before selecting a local deployment profile.

## Voice and rights safeguards

- Built-in profiles describe broad original vocal characteristics; they are not celebrity voice clones.
- Custom voice conditioning requires explicit, revocable permission covering AI generation and commercial release.
- Training/fine-tuning data must be owned, public-domain, or explicitly licensed for commercial AI training.
- No copyrighted song, artist master, isolated vocal or private recording may be used as training data merely because it can be downloaded.
- A clean fingerprint result is not a guarantee of composition originality or copyright ownership.
