/// In-memory only — one demo run, no restart-durability needed (AGENTS.md:
/// no database). Tracks the cap client-side of the actual Prava call so the
/// "refused: exceeds cap" guardrail is enforced consistently even if Prava's
/// own charge endpoint doesn't echo a remaining balance.

interface MandateRecord {
  id: string;
  cap: number; // minor units (cents)
  remaining: number;
  merchantName: string;
}

const mandates = new Map<string, MandateRecord>();
/// Idempotency: a reference must never charge twice against Prava.
const seenReferences = new Map<string, { status: "approved" | "refused"; transactionId?: string; remaining: number }>();

function toCents(amount: string): number {
  return Math.round(Number(amount) * 100);
}

export function registerMandate(id: string, capAmount: string, merchantName: string): void {
  const cap = toCents(capAmount);
  mandates.set(id, { id, cap, remaining: cap, merchantName });
}

export function getMandate(id: string): MandateRecord | undefined {
  return mandates.get(id);
}

export function reserveCharge(
  mandateId: string,
  amount: string,
  reference: string
): { allowed: true } | { allowed: false; reason: "exceeds_cap" | "mandate_not_found" } {
  const mandate = mandates.get(mandateId);
  if (!mandate) return { allowed: false, reason: "mandate_not_found" };
  if (seenReferences.has(reference)) return { allowed: true }; // already resolved, replay below
  const cents = toCents(amount);
  if (cents > mandate.remaining) return { allowed: false, reason: "exceeds_cap" };
  return { allowed: true };
}

export function recordChargeResult(
  mandateId: string,
  amount: string,
  reference: string,
  result: { status: "approved" | "refused"; transactionId?: string }
): number {
  const mandate = mandates.get(mandateId);
  if (!mandate) return 0;
  if (result.status === "approved" && !seenReferences.has(reference)) {
    mandate.remaining -= toCents(amount);
  }
  seenReferences.set(reference, { ...result, remaining: mandate.remaining });
  return mandate.remaining;
}

export function alreadyCharged(reference: string) {
  return seenReferences.get(reference);
}

export function centsToApiAmount(cents: number): string {
  const sign = cents < 0 ? "-" : "";
  const abs = Math.abs(cents);
  return `${sign}${Math.floor(abs / 100)}.${String(abs % 100).padStart(2, "0")}`;
}
