import { randomUUID } from "node:crypto";
import { createSession, pollPaymentResult, reportStatus } from "./pravaClient.js";
import { executeCheckout, MerchantCheckoutError } from "./merchantClient.js";
import { sendPurchaseNotification } from "./apnsClient.js";
import { logEvent } from "./logger.js";
import type { ShippingAddress } from "./merchant.js";

export type FlowStatus =
  | "awaiting_approval"
  | "polling_credential"
  | "checking_out"
  | "reporting"
  | "completed"
  | "failed";

export interface FlowSteps {
  approvalReceived: boolean;
  cardIssued: boolean;
  checkoutDone: boolean;
  reported: boolean;
}

export interface FlowRecord {
  id: string; // our own id, exposed to the client
  pravaSessionId: string;
  iframeUrl: string;
  merchantName: string;
  sellerHandle: string;
  itemName: string;
  currency: string;
  status: FlowStatus;
  steps: FlowSteps;
  shippingAddress?: ShippingAddress;
  error?: string;
  receipt?: {
    transactionNumber: string;
    pravaStatus: string;
  };
}

const records = new Map<string, FlowRecord>();

export interface StartFlowInput {
  itemName: string;
  amount: string;
  currency: string;
  merchantName: string;
  merchantUrl: string;
  merchantCountryIso2: string;
  sellerHandle: string;
  productRef: string;
  /** Real Prava card_id from GET /v1/listCards, chosen by the user before approval. */
  cardId?: string;
  /** Picked in ShippingAddressesView. Threaded through to the merchant order at checkout time. */
  address?: ShippingAddress;
  /** Device's Keychain-stored id (DeviceIdentity.swift) — no login, but each install is its own Prava customer. */
  customerId?: string;
}

export async function startFlow(input: StartFlowInput): Promise<FlowRecord> {
  const session = await createSession({
    itemName: input.itemName,
    amount: input.amount,
    currency: input.currency,
    merchantName: input.merchantName,
    merchantUrl: input.merchantUrl,
    merchantCountryIso2: input.merchantCountryIso2,
    customerId: input.customerId,
    productRef: input.productRef,
    cardId: input.cardId,
  });

  const id = randomUUID();
  const record: FlowRecord = {
    id,
    pravaSessionId: session.sessionId,
    iframeUrl: session.iframeUrl,
    merchantName: input.merchantName,
    sellerHandle: input.sellerHandle,
    itemName: input.itemName,
    currency: input.currency,
    status: "awaiting_approval",
    steps: { approvalReceived: false, cardIssued: false, checkoutDone: false, reported: false },
    shippingAddress: input.address,
  };
  records.set(id, record);
  return record;
}

export function getFlow(id: string): FlowRecord | undefined {
  return records.get(id);
}

/**
 * Called once the client's WKWebView reports the hosted approval finished.
 * Kicks off poll -> checkout -> report-status in the background; the client
 * drives its 4-step UI by polling getFlow(id) rather than blocking on this call.
 */
export function completeFlow(id: string): FlowRecord {
  const record = records.get(id);
  if (!record) throw new Error(`Unknown flow ${id}`);
  if (record.status !== "awaiting_approval") return record; // idempotent

  record.steps.approvalReceived = true;
  record.status = "polling_credential";
  void runFulfillment(record);
  return record;
}

async function runFulfillment(record: FlowRecord): Promise<void> {
  try {
    const credential = await pollPaymentResult(record.pravaSessionId);
    record.steps.cardIssued = true;
    record.status = "checking_out";
    await logEvent("flow.cardIssued", { flowId: record.id });

    const order = await executeCheckout(credential, {
      orderRef: record.pravaSessionId,
      sellerHandle: record.sellerHandle,
      itemName: record.itemName,
      currency: record.currency,
      shippingAddress: record.shippingAddress,
    });
    record.steps.checkoutDone = true;
    record.status = "reporting";
    await logEvent("flow.checkoutDone", { flowId: record.id, orderId: order.orderId });

    const report = await reportStatus(record.pravaSessionId, {
      txnRefId: credential.txnRefId,
      txnStatus: "APPROVED",
      authorizationCode: order.orderId,
      responseCode: "00",
    });
    record.steps.reported = true;
    record.status = "completed";
    record.receipt = {
      transactionNumber: order.orderId,
      pravaStatus: `report-status = ${report.txnStatus.toLowerCase()}`,
    };
    await logEvent("flow.completed", { flowId: record.id, receipt: record.receipt });
    await sendPurchaseNotification(
      "Your card is on its way",
      `${record.itemName} — transaction ${order.orderId} confirmed.`,
      { flowId: record.id, status: "completed" },
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    record.status = "failed";
    record.error = message;
    await logEvent("flow.failed", { flowId: record.id, error: message });
    await sendPurchaseNotification(
      "Purchase failed",
      `${record.itemName} — ${message}`,
      { flowId: record.id, status: "failed" },
    );

    // Best-effort DECLINED report — only if Prava actually issued a credential
    // (i.e. we have a txn_ref_id to report against). Never fabricate one.
    if (err instanceof MerchantCheckoutError) {
      try {
        const credential = await pollPaymentResult(record.pravaSessionId, { maxAttempts: 1 });
        await reportStatus(record.pravaSessionId, { txnRefId: credential.txnRefId, txnStatus: "DECLINED" });
      } catch {
        // Already failed loudly above; a failed best-effort decline report isn't a new problem.
      }
    }
  }
}
