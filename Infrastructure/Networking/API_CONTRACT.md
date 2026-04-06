# SpeakUp Proxy API Contract

## Auth

### `POST /v1/auth/dev`
Request JSON (dev only):
```json
{
  "deviceName": "Tariq Simulator",
  "email": "optional@example.com"
}
```

Response: same shape as `/v1/auth/apple`.

### `POST /v1/auth/apple`
Request JSON:
```json
{
  "identityToken": "...",
  "authorizationCode": "...",
  "userIdentifier": "...",
  "email": "user@example.com"
}
```

Response JSON:
```json
{
  "accessToken": "...",
  "refreshToken": "...",
  "expiresAt": "2026-02-19T16:30:00Z",
  "user": {
    "id": "usr_...",
    "appleUserId": "apple_...",
    "email": "user@example.com",
    "createdAt": "2026-02-19T15:30:00Z",
    "subscriptionTier": "free",
    "status": "active"
  }
}
```

### `POST /v1/auth/refresh`
Request JSON:
```json
{ "refreshToken": "..." }
```

Response: same shape as `/v1/auth/apple`.

### `POST /v1/auth/logout`
Response JSON:
```json
{ "ok": true }
```

### `DELETE /v1/account`
Response JSON:
```json
{ "ok": true }
```

## Subscription

### `GET /v1/subscriptions/products`
Response JSON:
```json
{
  "products": [
    {
      "id": "speakup.monthly",
      "title": "SpeakUp Pro Monthly",
      "priceDisplay": "$9.99",
      "billingPeriod": "per month",
      "isTrialEligible": true
    }
  ]
}
```

### `GET /v1/subscriptions/entitlement`
### `POST /v1/subscriptions/purchase`
### `POST /v1/subscriptions/restore`
Response JSON:
```json
{
  "entitlement": {
    "isActive": true,
    "planId": "speakup.monthly",
    "expiresAt": "2026-03-21T10:00:00Z",
    "gracePeriod": false,
    "source": "backend"
  }
}
```

## Sessions (cloud sync)

### `POST /v1/sessions/sync`
Request JSON:
```json
{
  "upserts": [
    {
      "id": "...",
      "topicId": "...",
      "topicTitle": "Job Interview",
      "createdAt": "2026-02-19T15:00:00Z",
      "durationSec": 95,
      "audioFileName": "practice-uuid.m4a",
      "transcript": "...",
      "analysis": null,
      "status": "transcribed"
    }
  ],
  "deletedSessionIds": ["..."]
}
```

Response JSON:
```json
{ "sessions": [/* normalized sessions */] }
```

### `GET /v1/sessions`
Response JSON:
```json
{ "sessions": [/* normalized sessions */] }
```

## Compliance

### `GET /v1/compliance/export`
Response JSON:
```json
{ "exportJSON": "{...}" }
```

### `DELETE /v1/compliance/data`
Response JSON:
```json
{ "ok": true }
```

## AI Endpoints

Provider split for MVP:
- `/v1/transcriptions`: OpenAI Whisper
- `/v1/analysis`: Anthropic Claude


### `POST /v1/transcriptions`
Content-Type: `multipart/form-data`
- `file`: `audio/m4a`

Response 200:
```json
{
  "transcript": "...",
  "wordTimestamps": [
    { "word": "hello", "startSec": 0.1, "endSec": 0.4 }
  ]
}
```

### `POST /v1/analysis`
Content-Type: `application/json`
```json
{
  "topicTitle": "Job Interview",
  "durationSec": 120,
  "transcript": "..."
}
```

Response 200:
```json
{
  "pace": { "score": 8.2, "feedback": "...", "wpm": 145 },
  "fillerWords": { "score": 7.0, "feedback": "...", "breakdown": { "um": 4, "uh": 2, "like": 1 } },
  "content": { "score": 8.1, "feedback": "..." },
  "confidence": { "score": 7.9, "feedback": "..." },
  "grammarSuggestions": ["..."],
  "wordChoiceSuggestions": ["..."],
  "overallScore": 7.8,
  "encouragement": "..."
}
```

## Error envelope

Non-2xx responses:
```json
{
  "code": "UPSTREAM_TIMEOUT",
  "message": "Provider timeout",
  "retryable": true
}
```
