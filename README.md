# SpeakUp iOS MVP (iOS 16)

SpeakUp now includes the MVP launch architecture for:

- Offline recording + local history/progress
- Backend-proxied transcription/analysis
- Sign in with Apple session flow
- Subscription paywall + entitlement gating
- Cloud session sync scaffolding
- Data export / deletion compliance flows

## Current implementation status

Implemented in app:
- Home -> Topic -> Recording -> Results -> History
- Core Data local persistence
- Waveform recording UI + reminders + settings
- Auth gate with Apple sign-in flow integration
- Paywall screen and entitlement-aware gating
- Transcript search/highlight + downloadable transcript export
- Compliance hooks: export data, delete data/account flow

Implemented in backend:
- AI proxy endpoints (`/v1/transcriptions`, `/v1/analysis`)
- Auth endpoints (`/v1/auth/*`, `/v1/account`)
- Subscription endpoints (`/v1/subscriptions/*`)
- Cloud sync endpoints (`/v1/sessions*`)
- Compliance endpoints (`/v1/compliance/*`)

## Run in Xcode

Open:
- `/Users/tariqarian/Desktop/SpeakUp/SpeakUp.xcodeproj`

Then build/run with iOS 16+ simulator or device.

## Backend connection

`/Users/tariqarian/Desktop/SpeakUp/Resources/Info.plist` is set for non-mock mode:
- `USE_MOCK_SERVICES = false`
- `PROXY_BASE_URL = https://api.yourdomain.com/`

Before running against your backend, update `PROXY_BASE_URL` to your real URL.

## Important launch notes

- Sign in with Apple backend token verification is scaffolded and should be hardened before production release.
- Subscription flow is wired through backend contracts; for App Store launch, complete final StoreKit/RevenueCat production configuration and App Store Connect products.
- Backend storage in current repo is in-memory and must be replaced with persistent DB for production.
