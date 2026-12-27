# The older Ollama server

The first Makima server, with models that run on your own hardware. It still provides chat, transcription, speech, history and response recovery, but it does **not** have engines, approvals, alerts, scheduled tasks, strict mode or calendar entries. See [The server it needs](../README.md#the-server-it-needs) for the full list.

It is kept as a starting point and is not the server the app is tested with today.

> The Compose configuration expects an **existing** Coolify/Traefik proxy and an external Docker network named `coolify`. Adapt routing, storage and permissions to your host before exposing it.

```text
 FastAPI gateway ─── Ollama (Qwen 2.5 and Qwen 2.5 VL)
        ├────────── whisper.cpp (speech to text)
        ├────────── Kokoro (text to speech)
        ├────────── Engram (memory)
        ├────────── SQLite (agenda and response data)
        └────────── OpenCode / tools (optional)
```

## Requirements

- Docker Engine and Docker Compose on a server with enough CPU, RAM and disk for the models. Requirements depend on the models selected; the included Compose file allows Ollama up to 23 GB of RAM.
- A domain pointing to the server, with HTTPS configured through the existing Traefik proxy. The included labels expect `http` and `https` entrypoints and a `letsencrypt` certificate resolver.
- Access to the server and permission to configure its firewall, Docker networks, file ownership and secrets.

## 1. Configure the server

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

## 2. Build and start core services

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

## Change the assistant's personality

For Normal and Fast modes, edit [`config/system-prompt.txt`](../config/system-prompt.txt) on the server to describe the assistant's role, tone, language and behavior. For example:

```text
You are a helpful technical assistant. Respond clearly and concisely in English.
Explain tradeoffs and ask for clarification when the request is ambiguous.
```

The gateway reads this file for each response, so an in-place edit normally applies to the next request without rebuilding. If your editor replaces the file rather than editing it in place, recreate the gateway and Engram to refresh the bind mount and shared network namespace: `docker compose up -d --no-deps --force-recreate gateway engram`. Existing memories and the optional private `config/user-profile.txt` are also added as context and may influence responses. Keep personal information and secrets out of the shared prompt.

**Super mode is different:** its personality comes from the OpenCode agent configuration (`opencode.json` in its workspace), not `config/system-prompt.txt`. A generic OpenCode configuration is not yet included; see the next section.

## Optional: OpenCode agent

`docker-compose.opencode.yml` is an additional, more privileged integration, not a prerequisite for the core stack. It requires a separately reviewed OpenCode configuration, an Engram binary at `bin/engram`, writable workspace directories, a shared Engram volume with compatible ownership and `config/vercel_token` (an empty file if Vercel is not used). The existing local agent configuration is intentionally ignored because it contains personal information; a public generic template is not yet provided. Review the overlay, external providers, tool permissions and network exposure before deploying it.

## Checks

```sh
python -m pip install -r gateway/requirements.txt pytest
python -m pytest gateway
```
