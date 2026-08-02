# Yonder — UI/UX Design Prompt

> "A group tour for one, run by an agent." Solo build, ~25 effective hours, iOS/SwiftUI.
> Ground truth locked in code: city = **Yogyakarta**, currency = **USD**, 5 real SKUs, preferences = Culture/Nature/Food/Slow travel.
> Animation policy (explicit tradeoff vs. AGENTS.md's "no animations" rule): **near-zero motion everywhere, except exactly 3 deliberate beats** — validator reject→repair, the remaining-cap tick-down, and the Face ID result reveal. Every other state change is instant. Haptics fire everywhere regardless (free, invisible in a screenshot, zero motion-code cost).

---

## PART 1 — General app style

**Visual identity in one sentence:** a warm travel journal that turns into a calm, trustworthy receipt — one shared color and type system carried across three screens, each shifting slightly along the same spectrum rather than feeling like three different apps.

**Tone per screen (committed, not hedged):**
- Intake → *warm/organic* (inspiration: Apple Fitness setup flow)
- Plan Preview → *premium/refined* (inspiration: Apple Journal's editorial card layout)
- Execution + Trace → *calm/serene* (inspiration: Apple Fitness "workout in progress")

**Color system**
- Base: warm neutral. Light mode = cream/parchment (aged-paper warmth, not stark white). Dark mode = warm espresso-brown (not pure black — retains warmth, avoids the cold-charcoal AI-slop default).
- One accent, used nowhere else: burnt-terracotta/clay amber (echoes Yogyakarta batik/clay tones). Reserved for: the primary CTA, the running/remaining cap gauge, and success confirmations.
- Semantic color is functional only, never decorative: refusal state uses a restrained amber/red on text + icon, never a background wash.
- **Never** purple/indigo gradients anywhere.

**Typography**
- SF Pro throughout, Dynamic Type semantic styles only (no fixed point sizes) — verify against real string lengths below, not lorem ipsum.
- One deliberate typographic split: `reason` and `localNote` strings render in `.fontDesign(.serif)` — an editorial voice distinct from the rest of the UI's default sans, signaling "this line is curation, not chrome."
- Large money figures (budget cap, remaining cap) use `.fontDesign(.rounded)` at `.largeTitle` or bigger — the one place typography is allowed to feel big and confident.

**Corner radius system (fixed, no exceptions):** 16 cards · 12 buttons/chips · 20 sheets · capsule for gauges/pills.

**Iconography:** SF Symbols only, reusing the exact symbol set already chosen in `TraceEvent.Kind` and `TripBrief.Preference` — don't invent a parallel icon language per screen. Icons are wrapped in a circle **only** when they are a literal status indicator (validator warning badge, trace-kind badge) — never decoratively on rows/cards.

**Glass:** system-default only — the `NavigationStack` bar and the persistent bottom CTA bar (via `.regularMaterial`/glass). Never on item cards, never on trace rows.

**Motion:** everything instant by default. The only three animated moments in the entire app:
1. Validator reject → repair settle (Plan Preview)
2. Remaining-cap number ticking down per charge (Execution + Trace)
3. Face ID result reveal after returning from `WebAuthenticationSession`

**Haptics (fire regardless of the motion-minimalism rule):** `.selection` on taps/toggles/chip picks, `.impact(.medium)` on the validator-reject moment and each successful charge tick (`.impact(.light)`), `.notification(.success/.error)` on approval result and execution completion, `.notification(.warning)` on a refused charge.

**Honesty rule baked into the UI:** `TraceEvent.isSimulated` must be visibly surfaced — any simulated step gets a small, calm "Simulated for demo" caption tag. Never present a mocked step as a real one (hard rule from `AGENTS.md`).

**Explicitly avoided:** icon-in-circle-everywhere, drop-shadow-on-everything, evenly distributed color, linear/`.easeInOut` motion, emoji as UI, glass on content, custom tab bar/back button, primary CTA top-left.

---

## PART 2 — Frame-by-frame UX flow (cold launch → finished)

### Frame 0 — Cold launch
Tap the app icon → system launch screen (matches accent/background, no custom splash — animation budget is spent elsewhere) → lands directly on **Intake**. No onboarding carousel, no login (no accounts, single session).

### Frame 1 — Intake, step 1: Destination (confirm, not ask)
Only one city's catalogue exists (Yogyakarta), so this step **confirms** rather than **asks**: a large "Yogyakarta" headline with one supporting line — *"Our curated catalogue for this trip."* No text field, no keyboard. Tap Continue (or auto-advance) — the point is establishing context in under a second, not collecting input that has only one possible value.

### Frame 2 — Intake, step 2: Days
Question: *"How many days?"* — segmented control, exactly two options: **1 day / 2 days**. Tap → `.selection` haptic → collapses into a chip at the top ("2 days") with the next question sliding in beneath it.

### Frame 3 — Intake, step 3: Budget cap
Question: *"What's your spending cap?"* — numeric field, `$` prefix, live-formats as typed (e.g. "150" → "$150.00"). Anchor expectation: with items ranging $25–$50, a realistic 2–3 item plan lands around $95–$145, so $150 is a sane default to have pre-filled/suggested.

### Frame 4 — Intake, step 4: Preference
Question: *"What matters most to you?"* — four chips, single-select: **Culture** (`building.columns`) · **Nature** (`mountain.2`) · **Food** (`fork.knife`) · **Slow travel** (`figure.walk`). `.selection` haptic per tap. Selecting one enables the bottom CTA — **"Plan my trip"**, bottom/trailing placement for one-handed reach.

### Frame 5 — Transition: planner thinking
Tap CTA → `.impact(.medium)` → push (not modal) into Plan Preview in a loading sub-state: skeleton cards sized exactly like the real 2–3 item cards that will replace them (not generic shimmer blocks), with one status line — *"Composing your plan from Yogyakarta's long-tail spots…"*

### Frame 6 — Plan Preview v1 (first draft — deliberately over cap)
Header shows the running total large ("$155.00") directly above the cap ("$150.00 cap") in smaller type. Three item cards render below: title, kind icon + label (Stay/Activity/Transport), price, time slot, and the planner's one-line reason in serif — e.g. *"Fits your culture preference and leaves the afternoon open."* This state holds briefly before the pipeline auto-advances (no manual "validate" button — validation is automatic).

### Frame 7 — Validator Moment (animated beat #1 — the differentiator)
The offending card gets a single restrained settle-and-lift micro-motion (not a violent shake — this stays premium, not alarming) plus an inline badge: a triangle-exclamation icon **in a circle** (the one legitimate exception to "no icon-in-circle," because this genuinely is a status indicator) next to the exact human-readable message from `ValidationIssue` — e.g. *"Over budget cap by $5.00."* `.impact(.medium)` fires once. A status line reads *"Adjusting your plan…"*, then the repaired plan (v2) settles in: the swapped item appears, and the total number does a numeric content-transition tick from $155.00 → $145.00 with one short spring. `.notification(.success)` fires once it settles. **Critically, the evidence of the repair stays visible, not a toast that vanishes** — a persistent line remains: *"Plan adjusted: swapped Merapi jeep sunrise for Kotagede silver workshop to fit your cap."*

### Frame 8 — Plan Preview v2 (final, ready for approval)
Same layout as Frame 6, now every item fits the cap, reasons shown permanently on every card (not tap-to-expand — trust is a judging axis, keep reasoning visible by default). Bottom CTA carries the number directly: **"Approve — $145.00"** — ties the commitment amount to the action itself rather than making the user hunt for it.

### Frame 9 — Approval sheet (before Face ID)
Tap Approve → `.sheet` (medium detent, not full screen — this is a focused, same-context task). Content: the cap number front and center, large and unambiguous — **"$145.00"** — with a subtext naming the actual items it authorizes: *"This is the most Yonder can spend on your behalf. It will charge Kaliurang homestay, Kotagede silver workshop, and Scooter rental — one at a time."* One button: **"Authorize with Face ID"** (`faceid` symbol). Small print beneath: *"One-time approval. Yonder cannot spend beyond this amount."*

### Frame 10 — Face ID / WebAuthenticationSession handoff
Tap the button → `WebAuthenticationSession` opens Prava's own hosted approval page. **This UI is entirely outside our design system** — Apple/Prava's chrome, not ours — and the WebAuthn/Face ID prompt is genuine (confirmed in `AGENTS.md`: real sandbox WebAuthn, not a mock). User approves → redirected back into Yonder via custom URL scheme.

### Frame 11 — Approval result (animated beat #2)
Back in-app, on the same Preview screen: a checkmark-seal icon and "Approved" settle in with one short scale/fade — `.notification(.success)`. On cancel/failure: an inline retry state appears instead with the real failure reason and a "Try again" CTA — `.notification(.error)`. Success state auto-advances (push) into Execution + Trace after ~0.6–1s dwell — enough to register, not long enough to feel stuck.

### Frame 12 — Execution + Trace: initial state
Header: **"Cap remaining"**, large rounded number, starts at $145.00. Below it, a full-width capsule gauge, accent-filled. The trace list begins with one entry already present: *"Mandate created · $145.00 cap · Yonder Storefront"* (`lock.shield`).

### Frame 13 — Charge 1: Kaliurang homestay
New trace row: *"Charging Kaliurang homestay…"* with a small inline indicator on that row only (never a full-screen spinner). Resolves quickly → row updates in place: **"Kaliurang homestay · $40.00 · one-time · merchant-scoped · ✓"** (`checkmark.circle`). Cap ticks $145.00 → $105.00 (animated beat #3, one of the sanctioned three) with `.impact(.light)`; the gauge capsule shortens to match.

### Frame 14 — Charge 2: Kotagede silver workshop
Same pattern: row resolves to **"Kotagede silver workshop · $25.00 · one-time · merchant-scoped · ✓"**, cap ticks $105.00 → $80.00.

### Frame 15 — Charge 3: Scooter rental — the deliberate refusal moment
This is the required "guardrail visibly blocks something" beat. Row resolves not to success but to refusal: **"Scooter rental · $30.00 · ⚠ Refused"** (`hand.raised`, plain icon, restrained amber/red text — not a red circle of alarm), with the exact `RefusalReason` message shown as detail (e.g. *"Exceeds the approved spending cap"*). Cap number does **not** move — nothing was charged. `.notification(.warning)` fires once. If this scenario is simulated for demo purposes, a small calm *"Simulated for demo"* caption tag appears next to it (per the isSimulated honesty rule). A line beneath explains the stop condition plainly: *"Yonder stopped here and did not attempt further charges."*

### Frame 16 — Execution finished
Final trace row: *"Trip secured · 2 of 3 items purchased"* (`flag.checkered`). A summary card at top recaps the confirmed items and amount actually spent. The full trace stays visible and scrollable beneath it — this list doubles as the demo's proof reel, not a hidden log.

---

## States that must exist beyond the happy path above
- **Empty:** planner can't fit anything in the cap → honest copy + "Adjust budget" CTA, not a silent dead end.
- **Repeated-rejection failure:** validator still failing after 3 repair iterations (the model's own cap) → distinct honest failure state, not an infinite retry spinner.
- **Network/backend error** (as opposed to a business refusal): a visibly different state from Frame 15 — this is a bug, not the guardrail working.
- **Dark mode:** tested at both extremes — the warm espresso base must not collapse into flat black; the terracotta accent must stay legible.
- **Dynamic Type:** verified at the largest accessibility size against the longest real string in the catalogue (`localNote` sentences run 15–20 words — check wrapping, not truncation).
- **Touch targets:** ≥44×44pt everywhere, including trace-row tap targets if they're interactive.
