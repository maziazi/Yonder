import { config as loadEnv } from "dotenv";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const __dirname = dirname(fileURLToPath(import.meta.url));

// Single source of truth: the .env at the Yonder project root (shared with
// the spike script that first created PRAVA_SESSION_ID). Do not duplicate
// the secret into backend/.env.
loadEnv({ path: resolve(__dirname, "../../.env") });

function required(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Missing required env var ${name} (check Yonder/.env)`);
  }
  return value;
}

export const config = {
  port: Number(process.env.PORT ?? 4242),
  prava: {
    secretKey: required("PRAVA_SECRET_KEY"),
    baseUrl: required("PRAVA_BASE_URL"),
  },
  demoUser: {
    id: process.env.DEMO_USER_ID ?? "demo_user_yonder",
    email: process.env.DEMO_USER_EMAIL ?? "demo@yonder.app",
  },
  // Prava requires callback_url to be https (rejects custom schemes with
  // VAL_2001) but never actually needs to reach it — ASWebAuthenticationSession
  // intercepts navigation to this host+path inside its own isolated browsing
  // session via .https(host:path:), before it ever resolves on the real
  // internet. See PravaAuthSession.
  callbackUrl: process.env.PRAVA_CALLBACK_URL ?? "https://checkout.yonder.app/callback",
  pokemonTcg: {
    // Optional, same as the client's old Info.plist key — just held server-side
    // now so it never ships inside the app bundle.
    apiKey: process.env.POKEMON_TCG_API_KEY,
    syncIntervalMs: Number(process.env.POKEMON_TCG_SYNC_INTERVAL_MS ?? 6 * 60 * 60 * 1000),
  },
  openai: {
    apiKey: required("OPENAI_API_KEY"),
  },
  apns: {
    teamId: process.env.APNS_TEAM_ID,
    keyId: process.env.APNS_KEY_ID,
    // Path to the downloaded AuthKey_<keyId>.p8, e.g. resolved relative to
    // Yonder/.env like everything else in this file.
    keyPath: process.env.APNS_KEY_PATH ? resolve(__dirname, "../../", process.env.APNS_KEY_PATH) : undefined,
    bundleId: process.env.APNS_BUNDLE_ID ?? "com.maziazi.Yonder",
    // Xcode debug builds (Simulator or a device run straight from Xcode) use
    // APNs sandbox; only TestFlight/App Store builds use production.
    production: process.env.APNS_PRODUCTION === "true",
  },
};
