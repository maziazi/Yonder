import { config } from "./config.js";

const BASE_URL = "https://api.pokemontcg.io/v2/cards";

export interface RawCard {
  id: string;
  name: string;
  number: string;
  rarity?: string;
  types?: string[];
  set: { name: string; releaseDate?: string };
  images: { small: string; large: string };
  tcgplayer?: { prices?: Record<string, { market?: number }> };
}

interface RawPageResponse {
  data: RawCard[];
  page: number;
  pageSize: number;
  count: number;
  totalCount: number;
}

/**
 * One page of api.pokemontcg.io, called only from the server-side sync job
 * (pokemonSync.ts) — never exposed to the client. Key is optional, same as
 * the app's previous direct calls; we just hold it server-side now.
 *
 * The free (unauthenticated) tier returns intermittent HTTP 500s under load
 * — confirmed by hand, not a hypothetical — so each page gets a few retries
 * with backoff before the whole sync run gives up on it.
 */
export async function fetchCardPage(page: number, pageSize: number): Promise<RawPageResponse> {
  const url = new URL(BASE_URL);
  url.searchParams.set("page", String(page));
  url.searchParams.set("pageSize", String(pageSize));
  url.searchParams.set("orderBy", "-set.releaseDate");

  const headers: Record<string, string> = { Accept: "application/json" };
  if (config.pokemonTcg.apiKey) headers["X-Api-Key"] = config.pokemonTcg.apiKey;

  const maxAttempts = 4;
  let lastError: unknown;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      const res = await fetch(url, { headers });
      if (!res.ok) throw new Error(`pokemontcg.io page ${page} failed: HTTP ${res.status}`);
      return (await res.json()) as RawPageResponse;
    } catch (err) {
      lastError = err;
      if (attempt < maxAttempts) await new Promise((resolve) => setTimeout(resolve, attempt * 1000));
    }
  }
  throw lastError instanceof Error ? lastError : new Error(String(lastError));
}
