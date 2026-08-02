import { Router } from "express";
import { listCards } from "./pravaClient.js";
import { config } from "./config.js";
import { logEvent } from "./logger.js";

/**
 * Proxies Prava's real GET /v1/listCards for the app's single demo
 * customer_id. The client never holds the Prava secret key — this is the
 * only path it has to "which cards does this account have".
 */
export const paymentMethodsRouter = Router();

paymentMethodsRouter.get("/", async (_req, res) => {
  try {
    const cards = await listCards(config.demoUser.id);
    res.json({ cards });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    await logEvent("listPaymentMethods.error", { message });
    res.status(502).json({ error: "prava_list_cards_failed", message });
  }
});
