# Yonder — Provenance

Agent that verifies a graded trading card (PSA/CGC) is genuine **before** any money moves, then executes the purchase itself through [Prava](https://prava.space).

## The problem

Buyers of graded collectible cards (Pokémon TCG and similar) have no fast way to verify a listing's certificate before paying — checking the photo, cross-referencing the cert number, and reading the seller's description for red flags all take time, and get skipped under "buy now before it's gone" pressure.

## How it works

1. **Watch a card** — pick a card name and a price cap.
2. **Agent finds a listing** at the configured merchant.
3. **Verification runs, fail-fast** — one failure stops the whole pipeline immediately:
   1. OCR the certificate number off the photo
   2. Cross-check that number against the official PSA/CGC database
   3. GPT-4o Vision inspects the actual listing photo for authenticity
   4. Scan the seller's listing text for red-flag phrases ("no returns", "cash only", …)
4. **Passes all four → the agent stops and waits.** It does not buy automatically — it notifies you and asks for one approval.
5. **You approve once (Face ID, on Prava's own hosted page)** → the agent creates a Prava payment session, checks out at the merchant, reports the result back to Prava, and the card ships to your saved address.
6. **Fails at any step → the transaction is blocked entirely.** $0 moves, no Prava session is ever created. This branch is a first-class part of the demo, not an afterthought — a guardrail that refuses a bad transaction is the point, not a bug.

## What's real vs. what's demo-scripted

Being upfront about this matters more than it looks impressive:

| Piece | Status |
|---|---|
| Prava checkout (session → approval → merchant checkout → `report-status`) | **Real.** Real sandbox calls, real one-time virtual card, real merchant endpoint with real card validation. |
| Card data (photos, rarity, prices) | **Real.** Synced from `pokemontcg.io` into our own backend mirror — ~17–20k cards. |
| Step 3 (photo authenticity) | **Real.** Actual GPT-4o Vision call on the actual listing photo; the model's own verdict decides pass/fail. |
| Step 4 (red-flag scan) | **Real.** Deterministic string matching against the actual listing text. |
| Step 1–2 (cert OCR + PSA cross-check) | **Scripted.** No public API exists for PSA/CGC cert lookup, so this is the one deliberately-controlled pass/fail branch that drives the demo. Disclosed, not hidden. |
| Merchant ("DemoStore Card Collectibles") | **Our own**, standing in for a real third-party store (no UCP-compatible TCG merchant exists yet). Still a real HTTP endpoint with real validation — not a function that always returns success. |

## Architecture

```
┌─────────────────────┐        ┌──────────────────────────┐        ┌─────────────────┐
│   iOS App (SwiftUI)  │  HTTPS │  Backend (Node/TS,        │  HTTPS │  Prava sandbox   │
│   Yonder/             │ ─────► │  Express, Railway)        │ ─────► │  OpenAI GPT-4o   │
│                       │        │  Yonder/backend/          │        │  pokemontcg.io   │
└──────────────────────┘        └──────────────────────────┘        └─────────────────┘
```

- **iOS app** — SwiftUI, iOS 26.5+. Never holds a secret key; talks only to our backend.
- **Backend** — Node/TypeScript on Express, deployed on Railway with a persistent volume (card sync survives redeploys). Holds every secret (Prava, OpenAI, Pokémon TCG API keys) so none of them ship inside the app binary.

### iOS app structure (`Yonder/Yonder/`)

| Folder | What's in it |
|---|---|
| `Features/Marketplace` | Browse tab — paginated catalog + live search |
| `Features/Dashboard` | Watch tab — active watchlist + history |
| `Features/Verification` | The 4-step pipeline screens + result modal |
| `Features/Checkout` | Mandate summary, Prava approval, processing, receipt |
| `Features/Audit` | History tab — full event log |
| `Services` | `AppModel` (state), `ProvenanceAgent`, `BackendClient`, `PersistenceStore` |
| `DesignSystem` | Colors, haptics, the "Slab & Seal" visual language |

### Backend structure (`Yonder/backend/src/`)

| File | Responsibility |
|---|---|
| `server.ts` | Route wiring |
| `pravaClient.ts` | Real calls to Prava's sandbox API |
| `merchant.ts` / `merchantClient.ts` | The demo merchant's checkout endpoint |
| `visionClient.ts` | GPT-4o Vision photo inspection |
| `cardStore.ts` / `pokemonSync.ts` / `pokemonClient.ts` | The synced card catalog mirror |
| `sessionStore.ts` | Checkout flow state machine (poll → checkout → report-status) |

## Running it locally

### Backend

```bash
cd backend
npm install
cp ../.env.example ../.env   # fill in the values below
npm run dev                  # http://127.0.0.1:4242
```

Required environment variables (in `Yonder/.env`, one level above `backend/`):

| Variable | Required | Notes |
|---|---|---|
| `PRAVA_SECRET_KEY` | ✅ | Prava sandbox secret key |
| `PRAVA_BASE_URL` | ✅ | `https://sandbox.api.prava.space` |
| `PRAVA_CALLBACK_URL` | ✅ | Must be `https://` — Prava rejects custom schemes |
| `OPENAI_API_KEY` | ✅ | Used for step 3's vision check |
| `POKEMON_TCG_API_KEY` | Optional | Raises the sync rate limit considerably |
| `CACHE_DIR` | Optional | Where the card cache persists — set to a mounted volume path in production |
| `APNS_*` | Optional | Push notifications; skipped gracefully if unset |

### iOS app

1. Open `Yonder.xcodeproj` in Xcode 16+.
2. Set your own team in Signing & Capabilities.
3. Point the app at your backend:
   - **Simulator**: defaults to `http://127.0.0.1:4242` automatically.
   - **Physical device**: launch with `-backendURL http://<your-mac-lan-ip>:4242`, or set `BackendBaseURL` in `Yonder/InfoAdditions.plist` to your deployed backend's HTTPS URL (this is how the shipped build points at Railway).
4. Build & run.

Debug builds accept a `-demoFrame <name>` launch argument to jump straight to any screen for rehearsal — see the header comment in `Services/DemoRouter.swift` for the full list.

## Deploying the backend (Railway)

```bash
cd backend
railway link          # first time only
railway up
```

The service needs a **persistent volume** mounted (e.g. at `/data`, with `CACHE_DIR=/data` set) — without one, every deploy wipes the synced card catalog and forces a 20–35 minute resync from `pokemontcg.io`'s free tier.

## Known limitations

- No real PSA/CGC cert-lookup API exists publicly — steps 1–2 stay scripted until one does.
- The demo merchant is our own, not a real UCP-registered TCG storefront (none exist yet in Prava's merchant ecosystem for this category).
- `pokemontcg.io`'s free tier is intermittently flaky (occasional 500s during sync) — handled with retries and skip-and-continue, not hidden.
