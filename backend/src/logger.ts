import { appendFile, mkdir } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const __dirname = dirname(fileURLToPath(import.meta.url));
const LOG_DIR = resolve(__dirname, "../logs");
const LOG_FILE = resolve(LOG_DIR, "prava-flow.log");

let ready: Promise<void> | null = null;
function ensureDir(): Promise<void> {
  if (!ready) ready = mkdir(LOG_DIR, { recursive: true }).then(() => undefined);
  return ready;
}

/** Redacts the Authorization header / any raw secret key so logs are safe to hand to judges. */
function redact(value: unknown): unknown {
  if (value == null) return value;
  if (typeof value === "string") {
    return value.replace(/sk_(test|live)_[A-Za-z0-9_]+/g, "sk_$1_***REDACTED***");
  }
  if (Array.isArray(value)) return value.map(redact);
  if (typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, val] of Object.entries(value as Record<string, unknown>)) {
      out[key] = key.toLowerCase() === "authorization" ? "Bearer ***REDACTED***" : redact(val);
    }
    return out;
  }
  return value;
}

export async function logEvent(event: string, data: unknown): Promise<void> {
  await ensureDir();
  const line = JSON.stringify({
    ts: new Date().toISOString(),
    event,
    data: redact(data),
  });
  await appendFile(LOG_FILE, line + "\n", "utf8");
  // Mirror to stdout too — useful while `npm run dev` is open during the demo.
  console.log(`[${event}]`, JSON.stringify(redact(data)));
}
