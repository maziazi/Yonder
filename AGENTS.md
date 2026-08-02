# Yonder — Agentic Commerce Hackathon (Prava)

Solo builder. Hard deadline: **Aug 2, 15:00 PT** (Aug 3, 05:00 WIB).
Handbook contradicts itself — two places say 19:00 PT. Plan for 15:00 PT.

## What this is

"A group tour for one, run by an agent."

A traveller gives a short brief. An agent plans a 1–2 day itinerary from a small
curated catalogue, a deterministic validator repairs it, the user approves ONCE
with a passkey, and the agent then executes several real Prava sandbox charges
without further approval.

The differentiator is **not** the LLM. It is the deterministic validator and the
honest execution trace.

## Pipeline (in order)

1. **INTAKE** — destination, 1–2 days, budget cap, one preference
2. **RETRIEVAL** — 4–5 hardcoded SKUs (homestay, activity, scooter). No DB.
3. **PLANNER** — OpenAI structured outputs, proposes 2–3 items
4. **VALIDATOR** — deterministic, zero AI. Rejects + repairs. Max 3 iterations.
5. **PREVIEW** — items, per-item reason, total, cap
6. **APPROVAL** — one passkey/Face ID → Prava mandate with hard cap
7. **EXECUTOR** — deterministic, idempotent, charges mandate per item.
   On failure: STOP and report honestly. Never continue silently.
8. **TRACE** — human-readable timeline of decisions and charge outcomes

## Prava facts (verified from docs.prava.space — do not re-derive)

- Base URL: `https://sandbox.api.prava.space` · health: `GET /health`
- Keys: `sk_test_*` / `pk_test_*` only. Secret key is **server-side only**.
- Sessions expire in **15 minutes**.
- Sandbox test cards: CVV in `757`–`999` range but unique per participant (check
  your own hackathon email — do not assume a value), expiry `12/30` (corrected
  by Prava after the kickoff email originally said `12/27`), OTP `456789`
- Card entry is served from `sandbox.collect.prava.space` (Prava's own hosted page)
- Sandbox uses **real WebAuthn** — Face ID / Touch ID prompts are genuine
- **Prava does NOT provide a test merchant.** We operate our own storefront.
- `purchase_context` is a single-entry array (no multi-merchant sessions).
  `product_details` inside it may hold multiple line items — `total_amount`
  does **not** need to equal their sum (it can include tax/shipping/fees).
  A hosted checkout page showing fewer items than were sent is not
  necessarily a request bug; ask support to confirm if it matters.
- Three-stage status model, confirmed from `concepts/checkout-flow`:
  **session created** (iframe exists, no action yet) → **authorized**
  (`awaiting_result`, credentials issued, outcome unknown) → **completed**
  (only after *we* call `report-status` AND Prava confirms it — this is the
  step that actually closes the loop, not session creation).
- **If a checkout fails, the documented procedure is to call `report-status`
  with `DECLINED` before starting a new session** — we were skipping this and
  just abandoning failed sessions. Do this going forward.
- `VISA_CONFIRMATION_FAILED` (502) — "Card-network confirmation failed," is a
  documented, known sandbox failure mode. Official remedy: retry, then
  contact support. "Tokenization failures during card processing" is also a
  named troubleshooting category — a generic "we couldn't process your card"
  decline is a recognized class of sandbox flakiness, not necessarily our bug.
- Docs FAQ notes sessions expiring **mid-transaction can surface as confusing
  auth-like errors** rather than a clear "expired" message — this is the more
  likely explanation for the "session already used"/"session revoked" errors
  we hit, more than any client-side link-preview prefetch theory.

### Endpoints

| Purpose | Call |
|---|---|
| Create session | `POST /v1/sessions` (pins merchant + amount) |
| Poll result | `GET /v1/sessions/{sessionId}/payment-result` |
| Settle | `POST /v1/sessions/{sessionId}/report-status` |
| Charge mandate | `POST /v1/mandates/{mandateId}/charge` |

### The flow

`POST /v1/sessions` → open `iframe_url` → test card + OTP + passkey →
poll `payment-result` until `awaiting_result` → line items now carry
`token` + `dynamic_cvv` → use at merchant checkout →
`POST report-status` (APPROVED/DECLINED) → status becomes `completed`/`failed`.

**`report-status` IS the settlement step with the card network in sandbox.**
Our storefront needs no payment processor. It receives `token` + `dynamic_cvv`
and calls `report-status` instead of calling Stripe. This is Prava's own
documented sandbox flow, not a workaround.

### Mandates

One mandate is scoped to ONE merchant (`scope: "listed"`). `scope: "any"` is
forced to `one_time` and expires within 7 days. **Never build cross-merchant
chains.** This is why all SKUs are sold through a single storefront we operate.

## Hard rules

1. **Sandbox test card limit is 30 transactions/day. Retries count.**
   Build against `MockPravaClient`. Hit the live sandbox only when a flow is complete.
2. **Never commit secrets.** `.env` is gitignored. Never print a key to stdout,
   never let one appear in demo output.
3. **The validator contains zero AI.** Pure functions, unit tested.
4. **The planner may only emit SKU ids from the catalogue** — lock `sku_id` as a
   JSON-schema `enum`. Structured outputs `strict: true` does not support
   `minItems`/`maxItems`, so item-count rules live in the validator, not the schema.
5. **Never present a mocked payment as a real transaction.** If a step is
   simulated, the trace must say so.

## Architecture

```
lib/prava/client.ts     PravaClient interface
lib/prava/mock.ts       MockPravaClient   ← build against this
lib/prava/live.ts       LivePravaClient
lib/catalogue.ts        4–5 SKUs, hardcoded
lib/planner.ts          OpenAI structured outputs
lib/validator.ts        deterministic, unit tested
lib/executor.ts         sequential mandate charges, idempotency keys
lib/trace.ts            append-only event log
```

Everything above the `PravaClient` interface must be written against the
interface, never against the live implementation. This keeps us unblocked while
sandbox behaviour is still unverified.

Backend must be **non-serverless** — it holds the Prava secret key and runs a
charge sequence that can exceed serverless timeouts.

## Build order (by risk, not by layer)

Spike first. No feature code until S1–S5 pass.

- **S1** `POST /v1/sessions` via curl, get `iframe_url`
- **S2** Open `iframe_url` on a physical iPhone → test card → OTP `456789` →
  confirm Face ID actually fires ← unverified
- **S3** Poll `payment-result`, confirm `token` + `dynamic_cvv`
- **S4** `POST report-status` APPROVED → confirm status becomes `completed` ← unverified
- **S5** Create mandate, then `POST /v1/mandates/{id}/charge` **twice** with no
  fresh passkey ← **unverified, and the whole product depends on it**

If S5 fails: fall back to one approval per item, and reposition the pitch around
the validator rather than the mandate.

Then: PravaClient interface → validator + tests → planner → plan loop →
executor → storefront routes → UI → live integration → demo video.

## Known risks

- **Judge access.** TestFlight is cut, so judges cannot run a native iOS build.
  Submission requires "a repository or judge-access link". If the iOS app stays,
  there must be another way for a judge to exercise the flow.
- **Own storefront.** The handbook's merchant-discovery section implies real
  merchants are expected. Our single-storefront choice is defensible (it follows
  Prava's documented one-merchant mandate model) but must be stated explicitly
  in the submission, not hidden.

## Out of scope — do not build

TestFlight, ActivityKit, on-device Foundation Models, App Intents/Siri, MapKit
travel-time, multi-day itineraries, cross-merchant saga logic, user accounts,
any database, animations, analytics.

## Judging criteria (7)

end-to-end functionality · creativity · user value · **Prava implementation
(meaningful, reliable, central)** · track implementation · product experience ·
what happens next.

Called out as NOT standing out: generic chat wrapper, mocked payment presented as
a transaction, partner tech added only to qualify for a track.

## OpenAI track

Qualifies via "OpenAI APIs meaningfully **in the product**" — the planner.
Evidence = `lib/planner.ts`, the JSON schema, and the validator rejecting a plan
on camera. Chat transcripts from planning do not count.
