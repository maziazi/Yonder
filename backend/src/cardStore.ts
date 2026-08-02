import type { RawCard } from "./pokemonClient.js";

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

/** Swaps in a freshly-synced card list. Called once per sync run. */
export function replaceStore(cards: MirroredCard[]): void {
  store = cards;
  syncedAt = new Date().toISOString();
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

/** Best single-card match for the verification flow (mirrors the client's old `search(cardName:setHint:)`). */
export function findBestMatch(name: string, setHint?: string): MirroredCard | undefined {
  const needle = name.trim().toLowerCase();
  if (!needle) return undefined;

  const candidates = store.filter(
    (card) => card.name.toLowerCase() === needle || card.name.toLowerCase().includes(needle),
  );
  if (setHint) {
    const hinted = candidates.find((card) => card.setName.toLowerCase().includes(setHint.toLowerCase()));
    if (hinted) return hinted;
  }
  return candidates[0];
}
