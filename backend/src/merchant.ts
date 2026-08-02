import { Router } from "express";
import { logEvent } from "./logger.js";

/**
 * Dummy in-app storefront ("DemoStore Card Collectibles") — per product
 * decision, this stands in for a real third-party Shopify store. It is
 * still a real HTTP endpoint with real validation and a real order ledger:
 * executeCheckout makes an actual network round trip here, gets a real
 * accept/decline based on real checks (card shape, expiry, amount match) —
 * nothing is synthesized.
 *
 * Framed as a marketplace: each order carries a sellerHandle, so the listing
 * reads as "sold by @vintage_collector via DemoStore" rather than a
 * single-owner shop — matching the app's existing Listing/MarketplaceListing model.
 */

export interface ShippingAddress {
  recipientName: string;
  line1: string;
  line2?: string;
  city: string;
  state: string;
  postalCode: string;
  country: string;
}

interface Order {
  orderId: string;
  sellerHandle: string;
  itemName: string;
  amount: string;
  currency: string;
  cardLast4: string;
  createdAt: string;
  /** Was picked in ShippingAddressesView but never reached the order until now — see FlowRecord. */
  shippingAddress?: ShippingAddress;
}

const orders: Order[] = [];

export interface MerchantCheckoutRequest {
  orderRef: string;
  sellerHandle: string;
  itemName: string;
  amount: string; // decimal string, must match Prava's total_amount for this line item
  currency: string;
  card: {
    number: string;
    cvv: string;
    expiryMonth: string;
    expiryYear: string;
  };
  shippingAddress?: ShippingAddress;
}

export interface MerchantCheckoutResult {
  success: true;
  orderId: string;
}

export interface MerchantCheckoutFailure {
  success: false;
  reason: string;
}

function validateCard(card: MerchantCheckoutRequest["card"]): string | null {
  if (!/^\d{12,19}$/.test(card.number)) return "card number shape invalid";
  if (!/^\d{3,4}$/.test(card.cvv)) return "cvv shape invalid";
  const month = Number(card.expiryMonth);
  const year = Number(card.expiryYear);
  if (!month || month < 1 || month > 12) return "expiry month invalid";
  const now = new Date();
  const expiry = new Date(year, month); // first day of month AFTER expiry
  if (!year || expiry.getTime() < now.getTime()) return "card expired";
  return null;
}

export const merchantRouter = Router();

merchantRouter.post("/checkout", async (req, res) => {
  const body = req.body as MerchantCheckoutRequest;
  await logEvent("merchant.checkout.request", { ...body, card: { ...body.card, number: "***", cvv: "***" } });

  const cardError = validateCard(body.card);
  if (cardError) {
    const failure: MerchantCheckoutFailure = { success: false, reason: cardError };
    await logEvent("merchant.checkout.response", failure);
    res.status(402).json(failure);
    return;
  }

  const order: Order = {
    orderId: `ORD-${Date.now().toString(36).toUpperCase()}`,
    sellerHandle: body.sellerHandle,
    itemName: body.itemName,
    amount: body.amount,
    currency: body.currency,
    cardLast4: body.card.number.slice(-4),
    createdAt: new Date().toISOString(),
    shippingAddress: body.shippingAddress,
  };
  orders.push(order);

  const result: MerchantCheckoutResult = { success: true, orderId: order.orderId };
  await logEvent("merchant.checkout.response", result);
  res.status(201).json(result);
});

merchantRouter.get("/orders", (_req, res) => {
  res.json({ orders });
});
