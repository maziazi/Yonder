import express from "express";
import { config } from "./config.js";
import { merchantRouter } from "./merchant.js";
import { cardsRouter } from "./cardsRouter.js";
import { paymentMethodsRouter } from "./paymentMethodsRouter.js";
import { startPokemonSync } from "./pokemonSync.js";
import { startFlow, completeFlow, getFlow } from "./sessionStore.js";
import { registerDeviceToken } from "./deviceTokenStore.js";
import { logEvent } from "./logger.js";

const app = express();
app.use(express.json());

app.use("/merchant", merchantRouter);
app.use("/api/cards", cardsRouter);
app.use("/api/payment-methods", paymentMethodsRouter);

interface ShippingAddressBody {
  recipientName: string;
  line1: string;
  line2?: string;
  city: string;
  state: string;
  postalCode: string;
  country: string;
}

interface CreateFlowBody {
  itemName: string;
  /** Decimal string, e.g. "320.00" — the client formats this per-currency. */
  amount: string;
  currency: string;
  merchantName: string;
  sellerHandle: string;
  /** Optional — real Prava card_id the user picked in PaymentMethodsView. */
  cardId?: string;
  /** Optional — the address picked in ShippingAddressesView. Previously
   *  selected in the UI but never sent anywhere; now threaded through to
   *  the merchant order (see merchant.ts). */
  address?: ShippingAddressBody;
  /** Device's Keychain-stored id (DeviceIdentity.swift) — no login, but each install is its own Prava customer. */
  customerId?: string;
}

app.post("/api/checkout/sessions", async (req, res) => {
  const body = req.body as Partial<CreateFlowBody>;
  if (!body.itemName || !body.amount || !body.currency || !body.merchantName || !body.sellerHandle) {
    res.status(400).json({ error: "itemName, amount, currency, merchantName, sellerHandle are required" });
    return;
  }

  try {
    const record = await startFlow({
      itemName: body.itemName,
      amount: body.amount,
      currency: body.currency,
      merchantName: body.merchantName,
      merchantUrl: "https://yonder-demo-store.example",
      merchantCountryIso2: "US",
      sellerHandle: body.sellerHandle,
      productRef: body.itemName.toLowerCase().replace(/[^a-z0-9]+/g, "-").slice(0, 50),
      cardId: body.cardId,
      address: body.address,
      customerId: body.customerId,
    });
    res.status(201).json({ id: record.id, iframeUrl: record.iframeUrl, callbackUrl: config.callbackUrl });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    await logEvent("createFlow.error", { message });
    // Real failure — never fall back to a fake session. This is exactly the
    // "sandbox unreachable" case documented against Prava's current 500s.
    res.status(502).json({ error: "prava_create_session_failed", message });
  }
});

app.post("/api/checkout/sessions/:id/complete", (req, res) => {
  try {
    const record = completeFlow(req.params.id);
    res.status(202).json({ status: record.status });
  } catch (err) {
    res.status(404).json({ error: err instanceof Error ? err.message : String(err) });
  }
});

app.get("/api/checkout/sessions/:id/status", (req, res) => {
  const record = getFlow(req.params.id);
  if (!record) {
    res.status(404).json({ error: "unknown session" });
    return;
  }
  res.json({
    status: record.status,
    steps: record.steps,
    error: record.error,
    receipt: record.receipt,
  });
});

app.post("/api/devices/register", (req, res) => {
  const deviceToken = (req.body as { deviceToken?: string }).deviceToken;
  if (!deviceToken) {
    res.status(400).json({ error: "deviceToken is required" });
    return;
  }
  registerDeviceToken(deviceToken);
  res.status(204).send();
});

app.listen(config.port, () => {
  console.log(`Yonder backend (real Prava sandbox client) listening on http://127.0.0.1:${config.port}`);
  console.log(`Prava base URL: ${config.prava.baseUrl}`);
  void startPokemonSync();
});
