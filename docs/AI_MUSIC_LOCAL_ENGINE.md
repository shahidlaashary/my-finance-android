# AI Music local ACE-Step connection

## What is implemented

The Android app can connect directly to an ACE-Step 1.5 API server on the same private Wi-Fi/LAN. The app uses the documented native API:
- `GET /v1/models` to test the connection;
- `POST /release_task` to start a generation;
- `POST /query_result` to poll the task;
- `GET /v1/audio?path=...` to retrieve the generated master.

The local engine URL and optional API key are stored in Android secure storage. The generation job is recorded in the separate `ai_music.db`, and the downloaded master is imported into Studio's Content ID fingerprint pipeline.

## Set up your own engine computer

1. Install ACE-Step 1.5 and its dependencies on a compatible computer. Download the required model checkpoints while internet is available.
2. Start its API bound to the LAN interface, not just loopback. For example, configure:
   ```bash
   export ACESTEP_API_HOST=0.0.0.0
   export ACESTEP_API_PORT=8001
   export ACESTEP_API_KEY='choose-a-long-random-secret'
   uv run acestep-api
   ```
   Use the equivalent environment-variable syntax in Windows PowerShell if running on Windows.
3. Keep the computer and Android phone on the same trusted private Wi-Fi network.
4. Allow inbound TCP port 8001 only from the private LAN in the computer's firewall. Do not port-forward it to the public internet.
5. In AI Music, tap the Ethernet/settings icon, enter the computer's private IP and port (for example `http://192.168.1.20:8001`), enter the same API key, and tap **Save & test**.
6. Generate a short test song. Keep the engine computer powered on until the song has finished and the app has imported the master.

## Security and cost

- Unencrypted HTTP is accepted only for private IP ranges, localhost, and `.local` hostnames. Use HTTPS for remote hosts.
- Do not use a public Wi-Fi network for an HTTP connection. A local API key protects access but does not encrypt HTTP traffic.
- The local route sends audio-generation requests directly from the phone to your computer. It does not call Firebase or a paid generation API.
- Model downloads, electricity, and hardware are still required. A no-fee model license does not make compute hardware free.
- When a local engine URL is configured, a connection failure is shown to the user; the app does not silently fall back to a cloud route.

## Current limitations

- Model checkpoint download, checksum verification, and model selection/readiness management are not yet implemented in the app.
- A running ACE-Step task is not yet resumed after the app or phone process is terminated.
- Full on-device Android inference is not implemented; the current local route means a separate computer on the LAN.
- Voice samples are not yet used for actual voice conditioning/training. Built-in profiles currently contribute descriptive prompt text only.
- Saraiki dialect, phonetic, prosody and native-speaker quality evaluation packs are not yet implemented.
- End-to-end Android/LAN and airplane-mode acceptance tests are still required.
