import { config } from "./config.js";
import { logEvent } from "./logger.js";
import type { PaymentCredential } from "./pravaClient.js";
import type { ShippingAddress } from "./merchant.js";

export class MerchantCheckoutError extends Error {}

/**
 * executeCheckout — Payment Module build-prompt step 4. Submits the one-time
 * credential to the merchant's real checkout endpoint via an actual HTTP
 * call (not a function call returning a hardcoded result). Propagates real
 * failures instead of swallowing them.
 */
export async function executeCheckout(
  credential: PaymentCredential,
  order: {
    orderRef: string;
    sellerHandle: string;
    itemName: string;
    currency: string;
    shippingAddress?: ShippingAddress;
  },
): Promise<{ orderId: string }> {
  const url = `http://127.0.0.1:${config.port}/merchant/checkout`;
  const body = {
    orderRef: order.orderRef,
    sellerHandle: order.sellerHandle,
    itemName: order.itemName,
    amount: credential.totalAmount,
    currency: order.currency,
    card: {
      number: credential.token,
      cvv: credential.dynamicCvv,
      expiryMonth: credential.expiryMonth,
      expiryYear: credential.expiryYear,
    },
    shippingAddress: order.shippingAddress,
  };

  await logEvent("executeCheckout.request", { url, orderRef: order.orderRef });
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const json = (await res.json().catch(() => null)) as { success?: boolean; orderId?: string } | null;
  await logEvent("executeCheckout.response", { status: res.status, body: json });

  if (!res.ok || !json?.success) {
    throw new MerchantCheckoutError(`Merchant checkout declined: ${JSON.stringify(json)}`);
  }
  return { orderId: json.orderId as string };
}
