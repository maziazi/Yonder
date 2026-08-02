import { Router } from "express";
import { queryCards, findBestMatch, getSyncedAt, getStoreSize, type SortOrder } from "./cardStore.js";
import { inspectCardPhoto } from "./visionClient.js";
import { logEvent } from "./logger.js";

const SORT_ORDERS: SortOrder[] = ["newest", "oldest", "name_asc", "name_desc", "price_asc", "price_desc"];

function parseSort(value: unknown): SortOrder | undefined {
  return typeof value === "string" && (SORT_ORDERS as string[]).includes(value) ? (value as SortOrder) : undefined;
}

function parseNumber(value: unknown): number | undefined {
  if (typeof value !== "string" || value === "") return undefined;
  const num = Number(value);
  return Number.isFinite(num) ? num : undefined;
}

export const cardsRouter = Router();

// Search + combined filters + server-side sort/pagination over the synced mirror.
cardsRouter.get("/", (req, res) => {
  const result = queryCards({
    q: typeof req.query.q === "string" ? req.query.q : undefined,
    category: typeof req.query.category === "string" ? req.query.category : undefined,
    minPrice: parseNumber(req.query.minPrice),
    maxPrice: parseNumber(req.query.maxPrice),
    sort: parseSort(req.query.sort),
    page: parseNumber(req.query.page),
    pageSize: parseNumber(req.query.pageSize),
  });
  res.json(result);
});

// Single best-match lookup, for the verification flow (replaces the client's old PokemonTCGService.search).
cardsRouter.get("/lookup", (req, res) => {
  const name = typeof req.query.name === "string" ? req.query.name : "";
  const setHint = typeof req.query.setHint === "string" ? req.query.setHint : undefined;
  const match = findBestMatch(name, setHint);
  if (!match) {
    res.status(404).json({ error: "no matching card" });
    return;
  }
  res.json(match);
});

cardsRouter.get("/status", (_req, res) => {
  res.json({ syncedAt: getSyncedAt(), count: getStoreSize() });
});

interface InspectBody {
  imageUrl: string;
  cardName: string;
  setName: string;
}

// Step 3 of the verification pipeline — real GPT-4o vision call over the
// listing's actual photo. On any failure (timeout, malformed response, OpenAI
// outage) we return 502 rather than a fabricated verdict; the client renders
// that as a failed step, same as any other genuine check failure, never a
// silent pass.
cardsRouter.post("/inspect", async (req, res) => {
  const body = req.body as Partial<InspectBody>;
  if (!body.imageUrl || !body.cardName || !body.setName) {
    res.status(400).json({ error: "imageUrl, cardName, setName are required" });
    return;
  }

  try {
    const result = await inspectCardPhoto({
      imageUrl: body.imageUrl,
      cardName: body.cardName,
      setName: body.setName,
    });
    res.json(result);
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    await logEvent("inspect.error", { message });
    res.status(502).json({ error: "vision_inspection_failed", message });
  }
});
