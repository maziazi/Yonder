import { config } from "./config.js";

/// Thin wrapper over the Prava sandbox REST API. Endpoints and shapes are
/// taken directly from scripts/spike/*.sh — this is the same flow, just
/// ported from bash to TS once the spike confirmed it (see AGENTS.md).

async function pravaFetch(path: string, init?: RequestInit): Promise<any> {
  const res = await fetch(`${config.pravaBaseUrl}${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${config.pravaSecretKey}`,
      "Content-Type": "application/json",
      ...(init?.headers ?? {}),
    },
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    const message = body?.message ?? body?.error ?? res.statusText;
    throw new Error(`Prava ${path} -> ${res.status}: ${message}`);
  }
  return body;
}

export interface LineItem {
  description: string;
  unitPrice: string; // "40.00"
  quantity: number;
}

export async function createSession(args: {
  totalAmount: string;
  merchantName: string;
  lineItems: LineItem[];
  maxCharges: number;
}): Promise<{ sessionId: string; iframeUrl: string }> {
  const body = {
    user_id: "yonder_demo_user",
    user_email: config.demoUserEmail,
    total_amount: args.totalAmount,
    currency: "USD",
    purchase_context: [
      {
        merchant_details: {
          name: args.merchantName,
          url: config.merchantUrl,
          country_code_iso2: config.merchantCountry,
        },
        product_details: args.lineItems.map((item) => ({
          description: item.description,
          unit_price: item.unitPrice,
          quantity: item.quantity,
        })),
      },
    ],
    integration_type: "full_checkout",
    mandate_setup: {
      intent: "mandate_setup",
      recurring_frequency: "monthly",
      merchant_scope: "listed",
      max_charges: args.maxCharges,
    },
  };

  const res = await pravaFetch("/v1/sessions", {
    method: "POST",
    body: JSON.stringify(body),
  });

  const sessionId = res.session_id;
  const iframeUrl = res.iframe_url;
  if (!sessionId || !iframeUrl) {
    throw new Error(`Prava session response missing session_id/iframe_url: ${JSON.stringify(res)}`);
  }
  return { sessionId, iframeUrl };
}

export async function getPaymentResult(sessionId: string): Promise<any> {
  return pravaFetch(`/v1/sessions/${sessionId}/payment-result`);
}

export async function reportStatus(
  sessionId: string,
  status: "APPROVED" | "DECLINED",
  txnRefId: string
): Promise<any> {
  return pravaFetch(`/v1/sessions/${sessionId}/report-status`, {
    method: "POST",
    body: JSON.stringify({
      txn_ref_id: txnRefId,
      txn_status: status,
      ...(status === "APPROVED"
        ? { authorization_code: "OK123", response_code: "00" }
        : {}),
    }),
  });
}

export async function chargeMandate(
  mandateId: string,
  amount: string,
  reference: string
): Promise<{ status: string; deduplicated: boolean; transactionId?: string }> {
  const res = await pravaFetch(`/v1/mandates/${mandateId}/charge`, {
    method: "POST",
    body: JSON.stringify({ amount, reference }),
  });
  return {
    status: res.status,
    deduplicated: Boolean(res.deduplicated),
    transactionId: res.transactionId,
  };
}

/// jq's `.. | .mandate_id? // .mandateId? // empty`, ported: depth-first
/// search for the first key literally named "mandate_id" or "mandateId"
/// anywhere in the response, since the spike scripts found its exact nesting
/// unconfirmed.
export function findMandateId(value: unknown): string | undefined {
  if (value === null || typeof value !== "object") return undefined;
  const obj = value as Record<string, unknown>;
  if (typeof obj.mandate_id === "string") return obj.mandate_id;
  if (typeof obj.mandateId === "string") return obj.mandateId;
  for (const key of Object.keys(obj)) {
    const found = findMandateId(obj[key]);
    if (found) return found;
  }
  return undefined;
}

export function findTxnRefId(paymentResult: any): string | undefined {
  return paymentResult?.transactions?.[0]?.line_items?.[0]?.txn_ref_id;
}
