# SpeakUp Proxy Backend

Node/Express backend for SpeakUp iOS MVP launch.

## What it now handles

- AI proxy:
  - `POST /v1/transcriptions` (OpenAI Whisper)
  - `POST /v1/analysis` (Anthropic Claude)
- Auth/session:
  - `POST /v1/auth/dev` (simulator/dev only)
  - `POST /v1/auth/apple`
  - `POST /v1/auth/refresh`
  - `POST /v1/auth/logout`
  - `DELETE /v1/account`
- Subscription:
  - `GET /v1/subscriptions/products`
  - `GET /v1/subscriptions/entitlement`
  - `POST /v1/subscriptions/purchase`
  - `POST /v1/subscriptions/restore`
- Cloud sync:
  - `POST /v1/sessions/sync`
  - `GET /v1/sessions`
- Compliance/export:
  - `GET /v1/compliance/export`
  - `DELETE /v1/compliance/data`

The backend keeps provider keys server-side and returns the app error envelope:

```json
{
  "code": "UPSTREAM_TIMEOUT",
  "message": "Upstream provider timed out.",
  "retryable": true
}
```

## Quick start

```bash
cd /Users/tariqarian/Desktop/SpeakUp/backend
npm install
cp .env.example .env
npm run start
```

Health check:

```bash
curl http://localhost:8080/health
```

## Required env

- `OPENAI_API_KEY` (transcription)
- `ANTHROPIC_API_KEY` (analysis)

Optional:

Use `whisper-1` if you require word-level timestamps in the transcript response.

- `OPENAI_TRANSCRIPTION_MODEL` (default `gpt-4o-transcribe`)
- `ANTHROPIC_ANALYSIS_MODEL` (default `claude-sonnet-4-20250514`)
- `UPSTREAM_TIMEOUT_MS` (default `30000`)
- `PORT` (default `8080`)
- `ENABLE_DEV_AUTH` (default `false`, set `true` for simulator/dev login)

## iOS connection

In `/Users/tariqarian/Desktop/SpeakUp/Resources/Info.plist`:

- `USE_MOCK_SERVICES` = `false`
- `PROXY_BASE_URL` = backend base URL, e.g. `http://192.168.1.25:8080/`

For a real iPhone, do not use `localhost`; use your Mac LAN IP.
For iOS Simulator, `http://localhost:8080/` is fine when backend runs on the same Mac.

## Notes for production

- Current in-memory auth/subscription/session store is MVP/dev-safe only.
- For production App Store scale, move to persistent DB + secure token/signature verification.
- For real Sign in with Apple validation, verify identity tokens against Apple JWKS on backend.

## Dev Login (no Apple setup)

For local simulator testing before Apple Developer enrollment:

1. Set `ENABLE_DEV_AUTH=true` in `.env`
2. Run backend
3. In app Auth screen, tap `Use Dev Login (Simulator)`

This should never be enabled in production.
