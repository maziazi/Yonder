import { config } from "./config.js";
import { fetchCardPage } from "./pokemonClient.js";
import { loadStoreFromDisk, replaceStore, toMirroredCard, type MirroredCard } from "./cardStore.js";
import { logEvent } from "./logger.js";

const PAGE_SIZE = 250;
// The full catalog is ~20,500 cards (~82 pages at 250/page) as of the last
// check against pokemontcg.io's totalCount — 120 is a safety cap above that,
// not a deliberate truncation.
const MAX_PAGES = 120;
// The free tier 500s intermittently under load (confirmed by hand). Skip a
// bad page rather than aborting the whole sync for it, but give up once too
// many pages in a row are failing — that's a real outage, not a blip.
const MAX_CONSECUTIVE_FAILURES = 6;

let syncing = false;

export async function runSync(): Promise<void> {
  if (syncing) return; // a sync is already in flight, don't overlap
  syncing = true;
  const startedAt = Date.now();

  const collected: MirroredCard[] = [];
  let pagesFetched = 0;
  let consecutiveFailures = 0;

  for (let page = 1; page <= MAX_PAGES; page++) {
    let response;
    try {
      response = await fetchCardPage(page, PAGE_SIZE);
      consecutiveFailures = 0;
    } catch (err) {
      consecutiveFailures++;
      const message = err instanceof Error ? err.message : String(err);
      await logEvent("pokemonSync.pageError", { page, message });
      if (consecutiveFailures >= MAX_CONSECUTIVE_FAILURES) {
        await logEvent("pokemonSync.abortedTooManyFailures", { page });
        break;
      }
      continue; // skip this page, the rest of the catalog is still worth having
    }

    pagesFetched++;
    for (const raw of response.data) {
      const card = toMirroredCard(raw);
      if (card) collected.push(card);
    }
    if (response.data.length < PAGE_SIZE) break; // reached the end of the catalog
    // Unauthenticated requests share pokemontcg.io's tight public rate
    // limit (hence 400ms between pages); a registered API key gets a much
    // higher limit, so there's no need to self-throttle nearly as hard.
    await new Promise((resolve) => setTimeout(resolve, config.pokemonTcg.apiKey ? 60 : 400));
  }

  if (collected.length > 0) {
    await replaceStore(collected);
    await logEvent("pokemonSync.completed", { cards: collected.length, pages: pagesFetched, ms: Date.now() - startedAt });
  } else {
    await logEvent("pokemonSync.failed", { ms: Date.now() - startedAt });
  }
  syncing = false;
}

/**
 * Loads yesterday's (or five-minutes-ago's) synced cards from disk if
 * present, so Marketplace and card art are populated immediately on boot
 * instead of sitting empty for the ~20-37 minutes a full sync takes. Either
 * way, a background sync still runs to refresh the data — the disk load is
 * a warm start, not a replacement for syncing.
 */
export async function startPokemonSync(): Promise<void> {
  const warmStarted = await loadStoreFromDisk();
  await logEvent(warmStarted ? "pokemonSync.warmStartFromDisk" : "pokemonSync.noCacheOnDisk", {});
  void runSync();
  setInterval(() => void runSync(), config.pokemonTcg.syncIntervalMs);
}
