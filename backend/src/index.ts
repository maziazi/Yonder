import express from "express";
import { config } from "./config.js";
import * as prava from "./prava.js";
import { rememberSession, recallSession } from "./sessionStore.js";
import {
  registerMandate,
  reserveCharge,
  recordChargeResult,
  alreadyCharged,
  centsToApiAmount,
} from "./mandateStore.js";

/// Yonder backend — the only thing in the whole system that holds
/// PRAVA_SECRET_KEY (see Yonder/Core/PravaClient.swift: "the iOS app never
/// talks to Prava directly"). It is also, per AGENTS.md, "our own
/// storefront": it receives the token + dynamic_cvv issued by Prava and
/// calls report-status directly instead of handing the card to a payment
/// processor. No feature beyond what TripViewModel.swift's PravaClient
/// protocol needs.

const app = express();
app.use(express.json());

app.get("/health", async (_req, res) => {
  try {
    const r = await fetch(`${config.pravaBaseUrl}/health`);
    res.status(r.ok ? 200 : 502).json({ prava: r.ok ? "up" : "down" });
  } catch (err) {
    res.status(502).json({ prava: "unreachable", error: String(err) });
  }
});

/// POST /v1/approval — mirrors PravaClient.requestApproval(total:merchantName:)
/// Creates the Prava session and hands back the URL the app opens in
/// ASWebAuthenticationSession.
app.post("/v1/approval", async (req, res) => {
  const { totalAmount, merchantName, lineItems, maxCharges } = req.body ?? {};
  if (!totalAmount || !merchantName) {
    res.status(400).json({ error: "totalAmount and merchantName are required" });
    return;
  }

  try {
    const items = Array.isArray(lineItems) && lineItems.length > 0
      ? lineItems
      : [{ description: merchantName, unitPrice: totalAmount, quantity: 1 }];

    const { sessionId, iframeUrl } = await prava.createSession({
      totalAmount,
      merchantName,
      lineItems: items,
      maxCharges: typeof maxCharges === "number" ? maxCharges : 5,
    });

    rememberSession(sessionId, { totalAmount, merchantName });
    res.json({ sessionId, iframeUrl });
  } catch (err) {
    res.status(502).json({ error: String(err) });
  }
});

/// GET /v1/approval/:sessionId — mirrors PravaClient.confirmApproval(sessionID:)
/// By the time the app calls this, the traveller has already finished the
/// WebAuthn/Face ID round trip in ASWebAuthenticationSession, so this polls
/// briefly rather than requiring the client to implement its own retry loop.
/// This is also where "our storefront completes checkout": once Prava says
/// awaiting_result, this calls report-status itself — see AGENTS.md's "Three
/// Stage status model" and "report-status IS the settlement step."
app.get("/v1/approval/:sessionId", async (req, res) => {
  const { sessionId } = req.params;
  const pendingInfo = recallSession(sessionId);
  if (!pendingInfo) {
    res.status(404).json({ status: "failed", reason: "Unknown session — was it created via POST /v1/approval?" });
    return;
  }

  const maxAttempts = 15;
  const delayMs = 1000;

  try {
    for (let attempt = 0; attempt < maxAttempts; attempt++) {
      const result = await prava.getPaymentResult(sessionId);
      const status = result?.status;

      if (status === "awaiting_result") {
        const txnRefId = prava.findTxnRefId(result);
        if (!txnRefId) {
          res.status(502).json({ status: "failed", reason: "awaiting_result with no txn_ref_id" });
          return;
        }

        await prava.reportStatus(sessionId, "APPROVED", txnRefId);
        const settled = await prava.getPaymentResult(sessionId);

        if (settled?.status !== "completed") {
          res.status(502).json({ status: "failed", reason: `Expected completed, got ${settled?.status}` });
          return;
        }

        const mandateId = prava.findMandateId(settled) ?? prava.findMandateId(result);
        if (!mandateId) {
          res.status(502).json({ status: "failed", reason: "completed with no mandate_id in response" });
          return;
        }

        registerMandate(mandateId, pendingInfo.totalAmount, pendingInfo.merchantName);
        res.json({
          status: "active",
          mandateId,
          cap: pendingInfo.totalAmount,
          remaining: pendingInfo.totalAmount,
          merchantName: pendingInfo.merchantName,
        });
        return;
      }

      if (status === "completed") {
        // Already settled by an earlier call — shouldn't normally happen
        // since we register the mandate above, but handle it idempotently.
        const mandateId = prava.findMandateId(result);
        if (mandateId) {
          res.json({
            status: "active",
            mandateId,
            cap: pendingInfo.totalAmount,
            remaining: pendingInfo.totalAmount,
            merchantName: pendingInfo.merchantName,
          });
          return;
        }
      }

      if (status === "failed" || status === "revoked" || status === "expired") {
        const txnRefId = prava.findTxnRefId(result);
        if (txnRefId) {
          // Documented procedure: report DECLINED before starting a new session.
          await prava.reportStatus(sessionId, "DECLINED", txnRefId).catch(() => undefined);
        }
        res.status(200).json({ status: "failed", reason: `Prava session status: ${status}` });
        return;
      }

      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }

    res.status(202).json({ status: "pending" });
  } catch (err) {
    res.status(502).json({ status: "failed", reason: String(err) });
  }
});

/// POST /v1/charge — mirrors PravaClient.charge(mandateID:amount:reference:description:)
/// The cap check happens here, before Prava is even called, so the "refused:
/// exceeds the approved cap" guardrail is reliable regardless of whether
/// Prava's own charge endpoint enforces it server-side.
app.post("/v1/charge", async (req, res) => {
  const { mandateId, amount, reference } = req.body ?? {};
  if (!mandateId || !amount || !reference) {
    res.status(400).json({ error: "mandateId, amount and reference are required" });
    return;
  }

  const already = alreadyCharged(reference);
  if (already) {
    res.json({ status: already.status, transactionId: already.transactionId, remaining: centsToApiAmount(already.remaining) });
    return;
  }

  const reservation = reserveCharge(mandateId, amount, reference);
  if (!reservation.allowed) {
    if (reservation.reason === "mandate_not_found") {
      res.status(404).json({ error: "mandate not found" });
      return;
    }
    // Network-level refusal: never call Prava, no credential is minted.
    const remainingCents = recordChargeResult(mandateId, "0.00", reference, { status: "refused" });
    res.json({ status: "refused", reason: "exceeds_mandate_cap", remaining: centsToApiAmount(remainingCents) });
    return;
  }

  try {
    const outcome = await prava.chargeMandate(mandateId, amount, reference);
    const approved = outcome.status?.toLowerCase() === "approved" || outcome.status?.toLowerCase() === "completed";
    const remainingCents = recordChargeResult(mandateId, amount, reference, {
      status: approved ? "approved" : "refused",
      transactionId: outcome.transactionId,
    });

    if (approved) {
      res.json({ status: "approved", transactionId: outcome.transactionId, remaining: centsToApiAmount(remainingCents) });
    } else {
      res.json({ status: "refused", reason: outcome.status ?? "declined", remaining: centsToApiAmount(remainingCents) });
    }
  } catch (err) {
    res.status(502).json({ error: String(err) });
  }
});

app.listen(config.port, () => {
  console.log(`Yonder backend listening on :${config.port} (Prava base: ${config.pravaBaseUrl})`);
});
