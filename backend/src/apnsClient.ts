import apn from "@parse/node-apn";
import { config } from "./config.js";
import { getDeviceTokens } from "./deviceTokenStore.js";
import { logEvent } from "./logger.js";

// Lazily built: the .p8 key + Team ID + Key ID only exist once the user has
// generated them at developer.apple.com. Until then this stays `null` and
// pushes just log a warning instead of throwing — checkout still works
// without APNs configured.
let provider: apn.Provider | null | undefined;

function getProvider(): apn.Provider | null {
  if (provider !== undefined) return provider;

  const { teamId, keyId, keyPath, production } = config.apns;
  if (!teamId || !keyId || !keyPath) {
    provider = null;
    return provider;
  }

  provider = new apn.Provider({
    token: { key: keyPath, keyId, teamId },
    production,
  });
  return provider;
}

export async function sendPurchaseNotification(title: string, body: string, payload: Record<string, unknown> = {}): Promise<void> {
  const client = getProvider();
  const tokens = getDeviceTokens();

  if (!client) {
    await logEvent("apns.skipped", { reason: "not configured (missing APNS_TEAM_ID/APNS_KEY_ID/APNS_KEY_PATH)" });
    return;
  }
  if (tokens.length === 0) {
    await logEvent("apns.skipped", { reason: "no registered device tokens" });
    return;
  }

  const notification = new apn.Notification();
  notification.alert = { title, body };
  notification.sound = "default";
  notification.topic = config.apns.bundleId;
  notification.payload = payload;

  const result = await client.send(notification, tokens);
  await logEvent("apns.sent", {
    sent: result.sent.map((r) => r.device),
    failed: result.failed.map((r) => ({ device: r.device, status: r.status, reason: r.response?.reason })),
  });
}
