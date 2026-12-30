<div align="center">
  <img src="logo.png" alt="Makima logo" width="180">
  <h1>Makima</h1>
  <p>An iPhone assistant that talks, runs your server and asks before doing anything dangerous.</p>
  <p>
    <img src="https://img.shields.io/badge/iOS-SwiftUI-orange" alt="iOS with SwiftUI">
    <img src="https://img.shields.io/badge/backend-FastAPI-009688" alt="FastAPI backend">
    <img src="https://img.shields.io/badge/models-Claude%20%7C%20Codex%20%7C%20OpenCode-black" alt="Claude, Codex and OpenCode">
    <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license">
  </p>
</div>

<p align="center">
  <img src="docs/images/call.gif" alt="A call with Makima: her portrait drawn in characters, speaking over a red aurora" width="300">
</p>

## What is Makima?

Makima is a personal assistant for iPhone, backed by a server you host. You write or call, and an agent on your server does the work: it answers, edits code, checks your VPS, runs tasks on a schedule and saves events in your calendar. Each chat runs on Claude, Codex or OpenCode, or lets the server pick the model.

> **What is in this repository:** the complete iOS app, and an [older Ollama server](docs/ollama-server.md) that covers only part of it. The server the app is built for is private; [The server it needs](#the-server-it-needs) lists what to implement.

The app is a **modified derivative of [SwiftChat](https://github.com/sachaservan/SwiftChat)** by Sacha Servan-Schreiber, not endorsed by its author.

## Features

### Talk

- **Chat:** streaming answers, history, images and documents, and steps that show what the agent is doing.
- **Camera:** take a photo from a bottom sheet, without leaving the chat.
- **Voice calls:** hands-free, with a portrait drawn in characters whose mouth moves while Makima speaks, a live transcript and sound waves over a red aurora. The lock screen and Dynamic Island show a timer, mute and hang up.
- **Dictation:** transcribed on the iPhone, in Spanish and English.
- **Models:** pick Claude, Codex or OpenCode in Settings. A chat stays with one engine and can switch between its models at any time. **Automático** lets the server pick a model for each message, by what you ask. Calls always use it.
- **Charts:** line, area, bar and pie charts drawn by the app from the answer.
- **PDFs:** the agent hands you a PDF from its workspace. Open it in the chat, then share or save it.
- **Memory:** Engram keeps selected memories apart from the chat history. Every engine shares them, along with the latest messages of your other chats. Temporary chats stay out.

<p align="center">
  <img src="docs/images/charts.png" alt="An area chart of CPU use and a bar chart of network traffic, drawn by the app" width="720">
  <br><sub>Charts drawn by the app, with sample data.</sub>
</p>

### Work without you

- **Answers with the app closed:** the server keeps working and a notification brings the answer. Opening the app shows it finished, without replaying the process.
- **Scheduled tasks:** "every day at 8, check my servers". The result arrives as a notification with its own chat.
- **Deployments:** a notice when one starts and another when it is live.
- **Server alerts:** a container goes down, a deployment fails, or the disk or memory fills up. The alert brings a diagnosis and a button to fix it.
- **Calendar and Reminders:** ask for an event or a reminder and the app saves it on the iPhone. It only creates; it does not read, change or delete what is there.

<p align="center">
  <img src="docs/images/calendar.png" alt="Card of a dentist appointment, saved in Calendar" width="370">
</p>

### Ask first

When the agent is about to do something dangerous, the command waits on the server until you answer. The request looks like the call notification, with **Aprobar** and **Declinar**. Approving on a locked iPhone needs Face ID or the passcode. Without an answer in eight minutes, nothing runs.

<p align="center">
  <img src="docs/images/approval.png" alt="Request to restart a container, with the buttons Declinar and Aprobar" width="370">
</p>

```mermaid
sequenceDiagram
    actor You
    participant App as iPhone
    participant Gateway
    participant Gate as Approval gate
    participant Server
    Gate->>Gate: Is this command dangerous?
    Gate->>Gateway: Ask for approval
    Gateway->>App: Show the request
    App->>You: Aprobar or Declinar
    alt You approve
        You->>App: Aprobar
        App->>Gateway: Approved
        Gateway-->>Gate: Approved
        Gate->>Server: Run the command
    else You decline, or 8 minutes pass
        Gateway-->>Gate: Not approved
        Gate->>Gate: Run nothing
    end
```

| Mode | What needs your approval |
| --- | --- |
| Normal | Commands known to be dangerous: delete, restart, stop, firewall, access, databases. Deploying an app only sends a notice when it starts and when it ends |
| Strict | Every change to the server or GitHub. Only looking is free |

Strict mode is off by default. Turn it on in **Configuración → Seguridad**. Both modes protect from mistakes, not from an attacker: the agent has a shell.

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

## How it works

```mermaid
flowchart LR
    App["iPhone app<br>SwiftUI"] -->|"HTTPS + token"| Gateway["Gateway<br>FastAPI"]
    Gateway --> Runner["Agent runner"]
    Runner --> Engines["Claude Code<br>Codex<br>OpenCode"]
    Runner --> Gate{"Approval<br>gate"}
    Gate --> Targets["Your servers<br>GitHub"]
    Gateway --> Memory[("Engram<br>memory")]
    Gateway --> Data[("SQLite<br>answers, notices, tasks")]
    Gateway -.->|optional| Voice["ElevenLabs<br>call voice"]
```

### Notifications with the app closed

Answers keep going on the server when the app closes. A background download ends when there is something new, wakes the app and shows the notification.

```mermaid
flowchart LR
    Answer["Finished answer"] --> Gateway
    Task["Scheduled task"] --> Gateway
    Alert["Server alert"] --> Gateway
    Approval["Approval request"] --> Gateway
    Gateway --> Key{"APNs key<br>on the server?"}
    Key -->|Yes| Push["Apple push<br>immediate"]
    Key -->|No| Download["Background download<br>iOS may delay it"]
    Push --> Phone["Your iPhone"]
    Download --> Phone
```

If you leave while an answer is on its way, the lock screen shows that Makima is working:

<p align="center">
  <img src="docs/images/working.png" alt="Lock screen notification: Makima está trabajando" width="370">
</p>

Two limits come from iOS:

- Swiping the app away in the app switcher stops these downloads. Everything loads when the app opens again.
- iOS can delay them while the app stays closed. The app also registers for Apple push notifications, which are immediate, but the server needs an APNs key to send them.

The gateway token is stored in the iOS Keychain. Self-hosting does **not** make every feature private: Claude, Codex, OpenCode's provider, cloud voices and web search all receive data.

## Run the app

You need Xcode 27, an iPhone with iOS 26.6 and a paid Apple Developer membership for push notifications. Without the membership, remove `CODE_SIGN_ENTITLEMENTS` from the `SwiftChat` target.

1. Open `SwiftChat/SwiftChat.xcodeproj` and let the Swift packages resolve.
2. Choose your development team for the `SwiftChat` and `MakimaCallActivity` targets.
3. Run the `SwiftChat` scheme on your iPhone.
4. Enter your gateway's domain **without** `https://`, and its token.
5. Allow microphone and notifications. Calendar and Reminders ask the first time they are used.

The [app's README](SwiftChat/README.md) explains the code.

## The server it needs

Every request carries `Authorization: Bearer <token>`. The older server here has chat, transcription, speech, history and response recovery. The rest needs:

| Feature | Endpoint or behavior |
| --- | --- |
| Engines and models | `GET /v1/models` and a runner for each engine |
| Skills in the `/` list | `GET /v1/skills` |
| `/btw` and `/compact` | `metadata.mode` in `POST /v1/responses` |
| `/clear` on the server | `DELETE /v1/history/{chat}?keep=true` |
| Cloud voice in calls | `POST /v1/audio/call-speech` |
| Notification with the answer | `GET /v1/responses/{turn}?wait=true`, which finishes when the answer does |
| Approvals, alerts and task results | `GET /v1/inbox?after=N&wait=true`, which finishes when there is news |
| Answer to an approval | `POST /v1/inbox/{id}/decision` with `{"approved": true}` |
| Strict mode | `GET` and `PUT /v1/inbox/settings` with `{"strict": true}` |
| Apple push | `POST /v1/inbox/devices` registers the tokens |
| Calendar and Reminders | ` ```calendar ` blocks in answers, when `metadata.caps` includes `calendar` |

## Options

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

## Project layout

| Path | Contents |
| --- | --- |
| `SwiftChat/` | The iOS app, its Live Activities and tests |
| `docs/images/` | Pictures of this page, rendered from the app's own views |
| `.github/workflows/` | TestFlight upload |
| `gateway/`, `config/`, `engram/`, `whisper/`, `opencode/`, `scripts/`, `docker-compose*.yml` | The [older Ollama server](docs/ollama-server.md) |

## Security

- Never commit tokens, `.env`, private profiles or your server's address. Rotate anything that was ever published: deleting it does not revoke it.
- The agent can have root on your server. Review its permissions, the approval rules and the exposed ports before using it.
- This is a personal project for one user, not a hardened multi-user service.

## Fan project notice

Makima is an unofficial fan project inspired by the character Makima from [*Chainsaw Man*](https://www.viz.com/chainsaw-man), created by Tatsuki Fujimoto. This project is not affiliated with, endorsed by, or sponsored by the creator or rights holders. The character and related intellectual property belong to their respective rights holders. This notice does not grant permission to use or redistribute protected material.

## Acknowledgments

Makima uses [Engram](https://github.com/Gentleman-Programming/engram), the persistent memory project built by [Alan Buscaglia (Gentleman Programming)](https://github.com/Gentleman-Programming). See the [Engram documentation](https://github.com/Gentleman-Programming/engram/blob/main/DOCS.md) and its [license](https://github.com/Gentleman-Programming/engram/blob/main/LICENSE) for more information. Engram is an independent project; its use does not imply endorsement of Makima.

## License

Makima project contributions are made available under the [MIT License](LICENSE). The iOS app derives from [SwiftChat by Sacha Servan-Schreiber](https://github.com/sachaservan/SwiftChat); its upstream licensing and notices must be verified before distribution. Third-party code, fonts, models and assets remain subject to their own licenses and permissions; the MIT license here does not override those terms.

The optional **Awakenning Personal Use** font by Billy Argel Fonts is not distributed with the project. Its [original terms](SwiftChat/SwiftChat/Resources/AWAKENNING-LICENSE.txt) restrict it to personal use and require a separate license for commercial or other non-personal uses; they do not grant the MIT rights described above. The font is available from its [author's listing](https://www.dafont.com/awakenning.font).

## Star history

[![Star history chart](https://api.star-history.com/chart?repos=Maximoff19/makima&type=date&legend=top-left)](https://www.star-history.com/?repos=Maximoff19%2Fmakima&type=date&legend=top-left)
