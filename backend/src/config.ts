import { config as loadEnv } from "dotenv";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));

// Reuses the same .env the spike scripts (scripts/spike/*.sh) already read —
// one secret file for the whole repo, not a duplicate under backend/.
loadEnv({ path: resolve(here, "../../.env") });

function required(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is missing from .env`);
  return value;
}

export const config = {
  port: Number(process.env.PORT ?? 8787),
  pravaBaseUrl: process.env.PRAVA_BASE_URL ?? "https://sandbox.api.prava.space",
  pravaSecretKey: required("PRAVA_SECRET_KEY"),
  merchantName: process.env.MERCHANT_NAME ?? "Yonder Trips",
  merchantUrl: process.env.MERCHANT_URL ?? "https://yonder.example.com",
  merchantCountry: process.env.MERCHANT_COUNTRY ?? "ID",
  demoUserEmail: process.env.DEMO_USER_EMAIL ?? "dev@maziazi.com",
};
