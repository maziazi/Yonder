import { config } from "./config.js";
import { logEvent } from "./logger.js";

// Types mirror the confirmed shape at https://docs.prava.space/api-reference/*.md
// (create-session, get-payment-result, report-status) — not guessed.

export interface CreateSessionInput {
  itemName: string;
  /** Decimal string, e.g. "320.00" — caller formats per-currency, we never assume cents. */
  amount: string;
  currency: string;
  merchantName: string;
  merchantUrl: string;
  merchantCountryIso2: string;
  productRef: string;
  /** From GET /v1/listCards — pre-selects a saved card instead of leaving
   *  card entry to Prava's hosted page. Omitted entirely (not sent as null)
   *  when the user hasn't picked one, so Prava falls back to its own default. */
  cardId?: string;
  /** Device's Keychain-stored id (DeviceIdentity.swift) — no login, but each
   *  install is its own Prava customer. Falls back to config.demoUser.id if
   *  the caller doesn't send one. */
  customerId?: string;
}

export interface SavedCard {
  cardId: string;
  last4: string;
  brand: string;
  expMonth: number;
  expYear: number;
  maskedNumber: string;
  status: string;
  createdAt: string;
}

export interface CreateSessionResult {
  sessionId: string;
  sessionToken: string;
  iframeUrl: string;
  orderId: string;
  expiresAt: string;
}

export interface PaymentCredential {
  txnRefId: string;
  token: string; // one-time virtual card number
  dynamicCvv: string;
  expiryMonth: string;
  expiryYear: string;
  totalAmount: string;
}

export interface ReportStatusInput {
  txnRefId: string;
  txnStatus: "APPROVED" | "DECLINED";
  authorizationCode?: string;
  responseCode?: string;
}

export interface ReportStatusResult {
  status: string;
  txnRefId: string;
  txnStatus: "APPROVED" | "DECLINED";
  visaConfirmation: "SUCCESS" | "FAILURE";
}

class PravaApiError extends Error {
  constructor(
    public readonly step: string,
    public readonly httpStatus: number,
    public readonly body: unknown,
  ) {
    super(`Prava ${step} failed: HTTP ${httpStatus} ${JSON.stringify(body)}`);
  }
}

async function pravaFetch(path: string, init: RequestInit, step: string): Promise<unknown> {
  const url = `${config.prava.baseUrl}${path}`;
  const headers = {
    Authorization: `Bearer ${config.prava.secretKey}`,
    "Content-Type": "application/json",
    ...(init.headers ?? {}),
  };

  await logEvent(`${step}.request`, { url, method: init.method ?? "GET", headers, body: init.body });

  const res = await fetch(url, { ...init, headers });
  const responseId = res.headers.get("x-response-id");
  const json = await res.json().catch(() => null);

  await logEvent(`${step}.response`, { status: res.status, xResponseId: responseId, body: json });

  if (!res.ok) {
    throw new PravaApiError(step, res.status, json);
  }
  return json;
}

export async function createSession(input: CreateSessionInput): Promise<CreateSessionResult> {
  const totalAmount = input.amount;
  const userId = input.customerId ?? config.demoUser.id;
  const userEmail = input.customerId ? `${input.customerId}@device.yonder.app` : config.demoUser.email;

  const body: Record<string, unknown> = {
    user_id: userId,
    user_email: userEmail,
    total_amount: totalAmount,
    currency: input.currency,
    integration_type: "full_checkout",
    callback_url: config.callbackUrl,
    purchase_context: [
      {
        merchant_details: {
          name: input.merchantName,
          url: input.merchantUrl,
          country_code_iso2: input.merchantCountryIso2,
        },
        product_details: [
          {
            description: input.itemName,
            unit_price: totalAmount,
            product_id: input.productRef,
            quantity: 1,
          },
        ],
      },
    ],
  };

  // Only attached when the user actually picked a saved card — an absent
  // `card` object lets Prava's hosted page fall back to its own default
  // instead of us guessing.
  if (input.cardId) {
    body.card = { card_id: input.cardId };
  }

  const json = (await pravaFetch("/v1/sessions", { method: "POST", body: JSON.stringify(body) }, "createSession")) as {
    session_id: string;
    session_token: string;
    iframe_url: string;
    order_id: string;
    expires_at: string;
  };

  return {
    sessionId: json.session_id,
    sessionToken: json.session_token,
    iframeUrl: json.iframe_url,
    orderId: json.order_id,
    expiresAt: json.expires_at,
  };
}

/**
 * GET /v1/listCards — a customer's saved cards (id, brand, last4, expiry).
 * Real Prava data, never a real full card number or CVV.
 */
export async function listCards(customerId: string): Promise<SavedCard[]> {
  let json: {
    cards: Array<{
      card_id: string;
      card_last4: string;
      card_brand: string;
      card_exp_month: number;
      card_exp_year: number;
      masked_card_number: string;
      status: string;
      created_at: string;
    }>;
  };
  try {
    json = (await pravaFetch(
      `/v1/listCards?customer_id=${encodeURIComponent(customerId)}`,
      { method: "GET" },
      "listCards",
    )) as typeof json;
  } catch (err) {
    // A brand-new device's Keychain id has never been sent to Prava before —
    // there's no customer record for it yet. That's not a real failure, it's
    // the expected first-run state (equivalent to "no saved cards"). Every
    // other error still propagates as a real failure.
    if (err instanceof PravaApiError && err.httpStatus === 404) {
      const code = (err.body as { error?: { code?: string } } | null)?.error?.code;
      if (code === "CUSTOMER_NOT_FOUND") return [];
    }
    throw err;
  }

  return json.cards.map((card) => ({
    cardId: card.card_id,
    last4: card.card_last4,
    brand: card.card_brand,
    expMonth: card.card_exp_month,
    expYear: card.card_exp_year,
    maskedNumber: card.masked_card_number,
    status: card.status,
    createdAt: card.created_at,
  }));
}

export class PravaPollTimeoutError extends Error {
  constructor(sessionId: string) {
    super(`Timed out waiting for Prava payment-result on session ${sessionId}`);
  }
}

export class PravaPaymentFailedError extends Error {
  constructor(sessionId: string, reason: string) {
    super(`Prava reported payment failed for session ${sessionId}: ${reason}`);
  }
}

/**
 * Polls GET /payment-result with a capped retry count and explicit timeout —
 * per the build prompt's non-negotiable rule, this never polls forever.
 */
export async function pollPaymentResult(
  sessionId: string,
  opts: { maxAttempts?: number; intervalMs?: number } = {},
): Promise<PaymentCredential> {
  const maxAttempts = opts.maxAttempts ?? 40; // ~2 minutes at 3s interval
  const intervalMs = opts.intervalMs ?? 3000;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    const json = (await pravaFetch(`/v1/sessions/${sessionId}/payment-result`, { method: "GET" }, "pollPaymentResult")) as {
      status: string;
      transactions: Array<{
        status: string;
        line_items: Array<{
          txn_ref_id: string;
          total_amount: string;
          status: string;
          token: string | null;
          dynamic_cvv: string | null;
          expiry_month: string | null;
          expiry_year: string | null;
        }>;
      }>;
    };

    if (json.status === "failed") {
      throw new PravaPaymentFailedError(sessionId, "session status = failed");
    }

    const lineItem = json.transactions?.[0]?.line_items?.[0];
    if (lineItem?.status === "awaiting_result" && lineItem.token && lineItem.dynamic_cvv) {
      return {
        txnRefId: lineItem.txn_ref_id,
        token: lineItem.token,
        dynamicCvv: lineItem.dynamic_cvv,
        expiryMonth: lineItem.expiry_month ?? "",
        expiryYear: lineItem.expiry_year ?? "",
        totalAmount: lineItem.total_amount,
      };
    }
    if (lineItem?.status === "failed") {
      throw new PravaPaymentFailedError(sessionId, "line item status = failed");
    }

    await new Promise((r) => setTimeout(r, intervalMs));
  }

  throw new PravaPollTimeoutError(sessionId);
}

export async function reportStatus(sessionId: string, input: ReportStatusInput): Promise<ReportStatusResult> {
  const body = {
    txn_ref_id: input.txnRefId,
    txn_status: input.txnStatus,
    authorization_code: input.authorizationCode,
    response_code: input.responseCode,
  };

  const json = (await pravaFetch(
    `/v1/sessions/${sessionId}/report-status`,
    { method: "POST", body: JSON.stringify(body) },
    "reportStatus",
  )) as {
    status: string;
    txn_ref_id: string;
    txn_status: "APPROVED" | "DECLINED";
    visa_confirmation: "SUCCESS" | "FAILURE";
  };

  return {
    status: json.status,
    txnRefId: json.txn_ref_id,
    txnStatus: json.txn_status,
    visaConfirmation: json.visa_confirmation,
  };
}
