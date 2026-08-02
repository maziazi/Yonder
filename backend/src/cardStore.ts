import type { RawCard } from "./pokemonClient.js";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
// CACHE_DIR points at a mounted persistent volume in production (Railway) —
// without it, every deploy wipes the sync (confirmed by hand: a deploy
// nuked 19,729 already-synced cards back to 0, forcing a fresh 20-37 min
// resync). Falls back to a path next to the source for local dev, where
// there's no container to wipe.
const CACHE_DIR = process.env.CACHE_DIR ?? resolve(__dirname, "../data");
const CACHE_PATH = resolve(CACHE_DIR, "cards-cache.json");

export interface MirroredCard {
  id: string;
  name: string;
  setName: string;
  cardNumber: string;
  rarity: string;
  /** Pokémon type (Fire/Water/etc.) — mirrors the client's filter category. */
  category: string;
  imageURLSmall: string;
  imageURLLarge: string;
  price: number;
  merchant: string;
  releaseDate: string;
}

// Same pool/assignment logic as the client's old PokemonTCGService.merchantPool,
// so a card keeps showing the same store after the move to the backend mirror.
const MERCHANT_POOL = [
  "DemoStore Card Collectibles", "RareCards.io", "GradedCards NYC",
  "PokeVault Austin", "TCG Frontier", "Veteran Collector",
  "VintagePocket Store", "CardArena Denver", "Mint Condition Cards",
  "Card Haven", "The Slab Shop", "Collector's Corner",
];

function merchantFor(cardId: string): string {
  let hash = 0;
  for (let i = 0; i < cardId.length; i++) hash = (hash * 31 + cardId.charCodeAt(i)) | 0;
  return MERCHANT_POOL[Math.abs(hash) % MERCHANT_POOL.length];
}

function derivePrice(card: RawCard): number {
  const marketPrice = card.tcgplayer?.prices
    ? Object.values(card.tcgplayer.prices).find((variant) => variant.market != null)?.market
    : undefined;
  if (marketPrice != null) return Math.round(marketPrice);
  switch (card.rarity) {
    case "Rare Holo": return 45;
    case "Rare": return 12;
    default: return 6;
  }
}

export function toMirroredCard(raw: RawCard): MirroredCard | null {
  if (!raw.images?.small || !raw.images?.large) return null;
  return {
    id: raw.id,
    name: raw.name,
    setName: raw.set?.name ?? "",
    cardNumber: raw.number,
    rarity: raw.rarity ?? "Common",
    category: raw.types?.[0] ?? "Trainer",
    imageURLSmall: raw.images.small,
    imageURLLarge: raw.images.large,
    price: derivePrice(raw),
    merchant: merchantFor(raw.id),
    releaseDate: raw.set?.releaseDate ?? "",
  };
}

let store: MirroredCard[] = [];
let syncedAt: string | null = null;

/**
 * Swaps in a freshly-synced card list and persists it to disk. A full sync
 * takes 20-37 minutes against pokemontcg.io's free tier (confirmed by hand —
 * ~18-20k cards, intermittent 500/502s slow it further), and this store was
 * previously in-memory only: every process restart meant Marketplace and
 * verification card art sat empty for that whole window. Persisting means a
 * restart within the same container/volume can reload instantly instead of
 * re-syncing from zero. Write failures are logged, never thrown — a missing
 * cache file just means the next boot falls back to a fresh sync, same as
 * today.
 */
export async function replaceStore(cards: MirroredCard[]): Promise<void> {
  store = cards;
  syncedAt = new Date().toISOString();
  try {
    await mkdir(dirname(CACHE_PATH), { recursive: true });
    await writeFile(CACHE_PATH, JSON.stringify({ syncedAt, cards }), "utf8");
  } catch (err) {
    console.error("cardStore: failed to persist cache to disk —", err);
  }
}

/**
 * Loads a previously-persisted cache from disk, if one exists. Returns
 * whether the in-memory store now has data. Called once at boot, before the
 * first background sync kicks off — see startPokemonSync().
 */
export async function loadStoreFromDisk(): Promise<boolean> {
  try {
    const raw = await readFile(CACHE_PATH, "utf8");
    const parsed = JSON.parse(raw) as { syncedAt: string | null; cards: MirroredCard[] };
    if (!Array.isArray(parsed.cards) || parsed.cards.length === 0) return false;
    store = parsed.cards;
    syncedAt = parsed.syncedAt;
    return true;
  } catch {
    return false; // no cache file yet, or it's corrupt — a fresh sync will rebuild it
  }
}

export function getSyncedAt(): string | null {
  return syncedAt;
}

export function getStoreSize(): number {
  return store.length;
}

export type SortOrder = "newest" | "oldest" | "name_asc" | "name_desc" | "price_asc" | "price_desc";

export interface QueryParams {
  q?: string;
  category?: string;
  minPrice?: number;
  maxPrice?: number;
  sort?: SortOrder;
  page?: number;
  pageSize?: number;
}

export interface QueryResult {
  items: MirroredCard[];
  total: number;
  page: number;
  pageSize: number;
  syncedAt: string | null;
}

/** Full-text (substring) search + combined filters + server-side sort/pagination over the mirrored dataset. */
export function queryCards(params: QueryParams): QueryResult {
  let items = store;

  const needle = params.q?.trim().toLowerCase();
  if (needle) {
    items = items.filter(
      (card) => card.name.toLowerCase().includes(needle) || card.setName.toLowerCase().includes(needle),
    );
  }
  if (params.category) {
    const category = params.category.toLowerCase();
    items = items.filter((card) => card.category.toLowerCase() === category);
  }
  if (params.minPrice != null) items = items.filter((card) => card.price >= params.minPrice!);
  if (params.maxPrice != null) items = items.filter((card) => card.price <= params.maxPrice!);

  const sort = params.sort ?? "newest";
  items = [...items].sort((a, b) => {
    switch (sort) {
      case "name_asc": return a.name.localeCompare(b.name);
      case "name_desc": return b.name.localeCompare(a.name);
      case "price_asc": return a.price - b.price;
      case "price_desc": return b.price - a.price;
      case "oldest": return a.releaseDate.localeCompare(b.releaseDate);
      case "newest":
      default: return b.releaseDate.localeCompare(a.releaseDate);
    }
  });

  const page = Math.max(1, params.page ?? 1);
  const pageSize = Math.min(100, Math.max(1, params.pageSize ?? 40));
  const start = (page - 1) * pageSize;

  return { items: items.slice(start, start + pageSize), total: items.length, page, pageSize, syncedAt };
}

/**
 * Best single-card match for the verification flow (mirrors the client's
 * old `search(cardName:setHint:)`).
 *
 * `setHint` prefers an EXACT setName match first, falling back to substring
 * only if nothing exact is found. Substring-only matching was a real bug:
 * setHint "Base" matched "Base Set" (intended) but also "Expedition Base
 * Set" (not intended) — confirmed by hand, it fed a genuinely wrong photo
 * into the vision check, which correctly flagged the mismatch as a step 3
 * failure. Exact-first fixes that without losing the looser fallback the
 * Marketplace browse feed still relies on for less specific hints.
 */
export function findBestMatch(name: string, setHint?: string): MirroredCard | undefined {
  const needle = name.trim().toLowerCase();
  if (!needle) return undefined;

  const candidates = store.filter(
    (card) => card.name.toLowerCase() === needle || card.name.toLowerCase().includes(needle),
  );
  if (setHint) {
    const hintNeedle = setHint.toLowerCase();
    const exact = candidates.find((card) => card.setName.toLowerCase() === hintNeedle);
    if (exact) return exact;
    const hinted = candidates.find((card) => card.setName.toLowerCase().includes(hintNeedle));
    if (hinted) return hinted;
  }
  return candidates[0];
}
