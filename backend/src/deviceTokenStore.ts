// In-memory device token registry. One demo user, possibly several devices
// (simulator + a physical phone during testing), so a Set rather than a
// single token — a push goes to all of them.
const tokens = new Set<string>();

export function registerDeviceToken(token: string): void {
  tokens.add(token);
}

export function getDeviceTokens(): string[] {
  return [...tokens];
}
