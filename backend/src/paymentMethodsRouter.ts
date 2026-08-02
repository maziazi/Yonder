import { Router } from "express";
import { listCards } from "./pravaClient.js";
import { config } from "./config.js";
import { logEvent } from "./logger.js";

/**
 * Proxies Prava's real GET /v1/listCards. The client never holds the Prava
 * secret key — this is the only path it has to "which cards does this
 * account have".
 *
 * customerId comes from the device's Keychain-stored id (DeviceIdentity.swift)
 * — no login, but each install is its own Prava customer. Falls back to
 * config.demoUser.id only for callers that don't send one (older client
 * builds, manual curl testing).
 */
export const paymentMethodsRouter = Router();

paymentMethodsRouter.get("/", async (req, res) => {
  const customerId = typeof req.query.customerId === "string" && req.query.customerId
    ? req.query.customerId
    : config.demoUser.id;
  try {
    const cards = await listCards(customerId);
    res.json({ cards });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    await logEvent("listPaymentMethods.error", { message });
    res.status(502).json({ error: "prava_list_cards_failed", message });
  }
});
