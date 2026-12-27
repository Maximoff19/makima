<div align="center">
  <img src="logo.png" alt="Makima logo" width="180">
  <h1>Makima</h1>
  <p>A self-hosted AI assistant for iOS, built for conversation, voice and everyday tasks.</p>
  <p>
    <img src="https://img.shields.io/badge/iOS-SwiftUI-orange" alt="iOS with SwiftUI">
    <img src="https://img.shields.io/badge/backend-FastAPI-009688" alt="FastAPI backend">
    <img src="https://img.shields.io/badge/models-Claude%20%7C%20Codex%20%7C%20OpenCode%20%7C%20Ollama-black" alt="Claude, Codex, OpenCode and Ollama models">
    <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license">
  </p>
</div>

## What is Makima?

Makima is an iOS assistant backed by services you host yourself. It combines streaming chat, voice calls, speech transcription, persistent memory and an agent that can use tools. Each chat runs on Claude, Codex or OpenCode, depending on what the gateway offers.

The iOS app is a **modified derivative of [SwiftChat](https://github.com/sachaservan/SwiftChat)** by Sacha Servan-Schreiber, adapted for Makima's self-hosted gateway and features. The server components are maintained separately in this workspace. This description does not imply that the complete Makima workspace is an official GitHub fork or that it is endorsed by SwiftChat's author.

Self-hosting gives you control over where the core services run; it does **not** automatically make every feature private. Optional web search, external model providers, agent tools and deployment integrations can send data to third parties. Review their configuration before enabling them.

## Features

- **Chat:** streaming responses, history, image and document input, and steps that show what the agent is doing.
- **Models:** pick Claude, Codex or OpenCode in Settings. A chat stays with one engine, and you can switch between that engine's models at any time.
- **Slash commands:** type `/` for a list that filters as you write. See [the table below](#slash-commands).
- **Voice calls:** talk hands-free with a portrait drawn in characters whose mouth moves while Makima speaks, a live transcript and sound waves over a red aurora.
- **Call notification:** a Live Activity on the lock screen and in the Dynamic Island with a timer, mute and hang up.
- **Dictation:** record a message and have the server transcribe it.
- **Native charts:** line, area, bar and other charts drawn by the app from the assistant's answer.
- **Memory:** Engram stores selected memories separately from conversation history.
- **Answers with the app closed:** the server keeps working and a notification brings the answer. Opening the app shows it finished, without replaying the process.
- **Approvals:** when the agent wants to run something dangerous, such as deleting data or restarting a service, it waits for you. The request looks like the call notification, with Approve and Decline, and approving on a locked iPhone needs Face ID or the passcode.
- **Server alerts:** a notification when a container goes down, a deployment fails or the disk or memory fills up, with a diagnosis and a button to fix it.
- **Scheduled tasks:** ask for something at a certain time, once or repeatedly, and the result arrives as a notification with its own chat.
- **Calendar and Reminders:** ask for an event or a reminder and the app saves it on the iPhone. It only creates: it does not read, change or delete what is already there.

### Slash commands

| Command | What it does |
| --- | --- |
| `/clear` | Empties the current chat, on the phone and on the server. This cannot be undone |
| `/btw <question>` | Answers a side question without adding it to the chat |
| `/compact [focus]` | Replaces the context with a summary and continues from it |
| `/model` | Lists the models to switch to |
| `/retry` | Answers the last message again |
| `/copy` | Copies the last answer |
| `/call` | Starts a voice call |
| `/config` | Opens Settings |

The server's skills appear in the same list and are sent as `/<skill>`.

### What this repository's server does not include

The app runs against a newer gateway than the one published here. The `gateway/` directory is the original Ollama stack: chat, transcription, speech, history and response recovery. These features need endpoints or behavior that it does not have:

| Feature | Needs |
| --- | --- |
| Claude, Codex and OpenCode engines | `GET /v1/models` and a runner for each engine |
| Skills in the `/` list | `GET /v1/skills` |
| `/btw` and `/compact` | `metadata.mode` in `POST /v1/responses` |
| `/clear` on the server | `DELETE /v1/history/{chat}?keep=true` |
| Cloud voice in calls | `POST /v1/audio/call-speech` |
| Notification with the finished answer | `GET /v1/responses/{turn}?wait=true` |
| Approvals, alerts and scheduled tasks | `/v1/inbox` and a runner that holds commands |
| Calendar and Reminders | `calendar` blocks in answers when the app sends the `calendar` capability |

## How it works

```text
 iOS app (SwiftUI)
        │ HTTPS + bearer token        (public server stack)
        ▼
 FastAPI gateway ─── Ollama (chat / vision models)
        ├────────── whisper.cpp (speech-to-text)
        ├────────── Kokoro (text-to-speech)
        ├────────── Engram (persistent memories)
        ├────────── SQLite (agenda and response data)
        └────────── OpenCode / tools (optional)
```

The app connects to the gateway over HTTPS. The gateway authenticates requests and coordinates the selected services. The server handles model inference and audio processing; the app stores the gateway token in iOS Keychain. Answers keep going on the server with the app closed: a background download ends when the answer is ready, wakes the app and shows it in a notification. Approvals, alerts and task results arrive the same way. Swiping the app away in the app switcher cancels it; everything is then loaded when the app opens. iOS can delay these downloads while the app stays closed, so the app also registers for Apple push notifications, which the server can use once it has an APNs key.

## Technology

| Component | Technology | Purpose |
| --- | --- | --- |
| iOS app | Swift, SwiftUI, ActivityKit, EventKit, Swift Package Manager | Chat, calls, Live Activities, calendar and reminders |
| Gateway | Python, FastAPI, Uvicorn | Authentication, API and service orchestration |
| Models | Ollama, Qwen 2.5 and Qwen 2.5 VL | Text and image understanding |
| Speech | whisper.cpp, Kokoro, FFmpeg | Transcription and voice playback |
| Persistence | [Engram](https://github.com/Gentleman-Programming/engram), SQLite, Docker volumes | Memory, agenda and response state |
| Optional tools | OpenCode, SearXNG, sandbox | Agent workflows, search and command execution |
| Infrastructure | Docker Compose, Traefik / Coolify | Service deployment and HTTPS routing |

## Deployment

> The included Compose configuration targets a server with an **existing** Coolify/Traefik proxy and an external Docker network named `coolify`. It is not a turnkey setup for every host. Review the Compose files and adapt routing, storage and permissions to your environment before exposing the service.

### Requirements

- Docker Engine and Docker Compose on a server with enough CPU, RAM and disk for the models. Requirements depend on the models selected; the included Compose file allows Ollama up to 23 GB of RAM.
- A domain pointing to the server, with HTTPS configured through the existing Traefik proxy. The included labels expect `http` and `https` entrypoints and a `letsencrypt` certificate resolver.
- macOS with Xcode compatible with the project's iOS deployment target, and an iOS device or simulator. Check the target and signing settings in Xcode; the current app target is set to iOS 26.6.
- Access to the server and permission to configure its firewall, Docker networks, file ownership and secrets.

### 1. Configure the server

From the project root, create your local configuration:

```sh
cp config/.env.example .env
cp config/user-profile.txt.example config/user-profile.txt
```

Set `MAKIMA_DOMAIN` in `.env` to your own domain. Customize the profile only if needed and keep it private. Create independent random secrets without printing them:

```sh
umask 077
openssl rand -hex 32 > config/makima_token
openssl rand -hex 32 > config/opencode_password
```

The gateway runs as UID/GID `10001`. Ensure that it can read both secret files and write to `data/history` without making those files publicly readable. On a Linux host where those IDs are appropriate, one way is:

```sh
mkdir -p data/history data/sandbox
sudo chgrp 10001 config/makima_token config/opencode_password
chmod 640 config/makima_token config/opencode_password
sudo chown 10001:10001 data/history
```

Adapt ownership for your Docker setup, particularly with rootless Docker or user namespaces. Do not overwrite existing secrets on an active installation: doing so changes the credentials its clients require.

### 2. Build and start core services

After confirming the external `coolify` network and HTTPS proxy exist:

```sh
docker compose build gateway sandbox whisper engram
docker compose up -d ollama

docker compose exec ollama ollama pull qwen2.5vl:7b-q4_K_M
docker compose exec ollama ollama pull qwen2.5:7b-instruct-q4_K_M
```

Download the Whisper model into the named model volume, then start the services:

```sh
docker compose run --rm --entrypoint /bin/sh whisper \
  /usr/local/bin/download-ggml-model.sh large-v3-turbo /models

docker compose up -d gateway engram whisper kokoro
```

Model downloads may be large. The Whisper service expects `/models/ggml-large-v3-turbo.bin`; if downloading fails because of volume permissions, fix the named volume's ownership for the Whisper container's UID `10002`. Check status and logs:

```sh
docker compose ps
docker compose logs --tail=100 gateway whisper engram
```

The base gateway depends on the sandbox service, so Compose may start it as well. The separate `nginx` service publishes port `8085` and is **not** required for the core commands above. Do not expose it without reviewing access and content.

### 3. Configure the iOS app

1. Open `SwiftChat/SwiftChat.xcodeproj` in Xcode and allow Swift packages to resolve.
2. Select your development team and update signing settings for your own device. The app uses the Push Notifications capability, which needs a paid Apple Developer membership; without one, remove `CODE_SIGN_ENTITLEMENTS` from the `SwiftChat` target.
3. Build and run the `SwiftChat` scheme.
4. At the connection prompt, enter your gateway's HTTPS domain **without** the scheme and the gateway token from `config/makima_token`. The app stores the token in Keychain.
5. Verify chat, transcription and playback. Enable microphone and notification permissions when needed.

### Optional: Awakenning font

The launch screen uses a system font by default. To use **Awakenning Personal Use** by Billy Argel Fonts instead:

1. Read the author's terms and download the font from the [official font listing](https://www.dafont.com/awakenning.font).
2. Extract the archive and copy `AWAKENNING Personal Use.ttf` into `SwiftChat/SwiftChat/Resources/`.
3. Reopen the Xcode project if needed, verify the font is included in the app target, then rebuild the app.

The font file is intentionally excluded from Git. Its personal-use license does not grant the same rights as the project's MIT license; contact the author for commercial or other non-personal use. Do not commit or redistribute it without permission.

### Optional: TestFlight

`.github/workflows/testflight.yml` builds, signs and uploads a tagged commit for internal testers:

```sh
git tag testflight-3 && git push origin testflight-3
```

It needs a paid Apple Developer membership, an App Store Connect app record for the app's bundle ID and four Actions secrets: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (the contents of the `.p8` file). Use a **team** key with the **Admin** role, which cloud signing requires. The build number comes from the workflow run number. Builds from this repository use the system font and ask for the gateway address, because neither is published here.

### Change the assistant's personality

For Normal and Fast modes, edit [`config/system-prompt.txt`](config/system-prompt.txt) on the server to describe the assistant's role, tone, language and behavior. For example:

```text
You are a helpful technical assistant. Respond clearly and concisely in English.
Explain tradeoffs and ask for clarification when the request is ambiguous.
```

The gateway reads this file for each response, so an in-place edit normally applies to the next request without rebuilding. If your editor replaces the file rather than editing it in place, recreate the gateway and Engram to refresh the bind mount and shared network namespace: `docker compose up -d --no-deps --force-recreate gateway engram`. Existing memories and the optional private `config/user-profile.txt` are also added as context and may influence responses. Keep personal information and secrets out of the shared prompt.

**Super mode is different:** its personality comes from the OpenCode agent configuration (`opencode.json` in its workspace), not `config/system-prompt.txt`. A generic OpenCode configuration is not yet included; see the optional agent section below.

### Optional: OpenCode agent

`docker-compose.opencode.yml` is an additional, more privileged integration, not a prerequisite for the core stack. It requires a separately reviewed OpenCode configuration, an Engram binary at `bin/engram`, writable workspace directories, a shared Engram volume with compatible ownership and `config/vercel_token` (an empty file if Vercel is not used). The existing local agent configuration is intentionally ignored because it contains personal information; a public generic template is not yet provided. Review the overlay, external providers, tool permissions and network exposure before deploying it.

## Project layout

```text
SwiftChat/                 iOS application, call Live Activity and tests
gateway/                   FastAPI gateway, tools and Python tests
config/                    Configuration examples and server configuration
engram/                    Engram container definition
whisper/                   whisper.cpp container definition
opencode/                  Optional OpenCode container definition
scripts/                   Operational and verification scripts
docker-compose.yml         Core service definitions
docker-compose.opencode.yml Optional agent overlay
```

## Development and verification

Install the gateway dependencies and pytest in an isolated Python environment, then run:

```sh
python -m pip install -r gateway/requirements.txt pytest
python -m pytest gateway
```

Open the Xcode project to build or run the iOS test schemes. These checks do not replace on-device testing, a security review or a scan of Git history and release artifacts.

## Security and publication

- Never commit `.env`, tokens, private profiles, user data or backups. Ignore rules do not remove files already tracked in Git.
- Rotate any credential that was previously embedded in source code or an app build; removing it from the source does not revoke it.
- Review tracked files, history and remotes before publishing changes.
- The [SwiftChat README](https://github.com/sachaservan/SwiftChat#license) states that SwiftChat is available under MIT, but its linked `LICENSE` file was not available when checked. Verify the applicable upstream license and preserve its copyright and license notices before distributing the derivative. Other assets, models, services and dependencies may have separate licenses.
- Review exposed ports, agent tool permissions and third-party services before deployment. Do not assume the included configuration is hardened for a public multi-user service.

## Fan project notice

Makima is an unofficial fan project inspired by the character Makima from [*Chainsaw Man*](https://www.viz.com/chainsaw-man), created by Tatsuki Fujimoto. This project is not affiliated with, endorsed by, or sponsored by the creator or rights holders. The character and related intellectual property belong to their respective rights holders. This notice does not grant permission to use or redistribute protected material.

## Acknowledgments

Makima uses [Engram](https://github.com/Gentleman-Programming/engram), the persistent memory project built by [Alan Buscaglia (Gentleman Programming)](https://github.com/Gentleman-Programming). See the [Engram documentation](https://github.com/Gentleman-Programming/engram/blob/main/DOCS.md) and its [license](https://github.com/Gentleman-Programming/engram/blob/main/LICENSE) for more information. Engram is an independent project; its use does not imply endorsement of Makima.

## License

Makima project contributions are made available under the [MIT License](LICENSE). The iOS app derives from [SwiftChat by Sacha Servan-Schreiber](https://github.com/sachaservan/SwiftChat); its upstream licensing and notices must be verified before distribution. Third-party code, fonts, models and assets remain subject to their own licenses and permissions; the MIT license here does not override those terms.

The optional **Awakenning Personal Use** font by Billy Argel Fonts is not distributed with the project. Its [original terms](SwiftChat/SwiftChat/Resources/AWAKENNING-LICENSE.txt) restrict it to personal use and require a separate license for commercial or other non-personal uses; they do not grant the MIT rights described above. The font is available from its [author's listing](https://www.dafont.com/awakenning.font).

## Star history

[![Star history chart](https://api.star-history.com/chart?repos=Maximoff19/makima&type=date&legend=top-left)](https://www.star-history.com/?repos=Maximoff19%2Fmakima&type=date&legend=top-left)
