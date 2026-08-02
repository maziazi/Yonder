/// What a session was created for — needed again when it resolves into a
/// mandate, since Prava's payment-result doesn't echo the cap/merchant back.
interface PendingSession {
  totalAmount: string;
  merchantName: string;
}

const pending = new Map<string, PendingSession>();

export function rememberSession(sessionId: string, info: PendingSession): void {
  pending.set(sessionId, info);
}

export function recallSession(sessionId: string): PendingSession | undefined {
  return pending.get(sessionId);
}
