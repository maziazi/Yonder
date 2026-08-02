import { config } from "./config.js";
import { logEvent } from "./logger.js";

// OpenAI Chat Completions API with an image input — see
// https://platform.openai.com/docs/guides/vision. Called directly via fetch
// (no SDK dependency) to match the rest of this backend's style.

export interface PhotoInspectionInput {
  imageUrl: string;
  cardName: string;
  setName: string;
}

export interface PhotoInspectionResult {
  authentic: boolean;
  confidence: "low" | "medium" | "high";
  reasoning: string;
}

const SYSTEM_PROMPT = `You inspect a single photo of a collectible trading card for a buyer-protection app, right before real money moves. You are not grading condition — you are screening for signs the photo is not a genuine, unaltered photo of a real printed card: obvious digital editing/cloning artifacts, a screen-photographed image (moire, glare, pixel grid), a proxy/reprint (wrong font weight, misaligned layout, printer dither), or a stock/placeholder image standing in for the real item.

Respond with ONLY a JSON object, no prose outside it:
{"authentic": boolean, "confidence": "low"|"medium"|"high", "reasoning": "one sentence, specific to what you actually saw in this image"}

If the image is a normal, unremarkable photo of a printed card, authentic=true. Do not invent defects you can't actually see.`;

/**
 * Real call to gpt-4o with vision input — genuinely evaluates the fetched
 * card photo, not a re-derivation of data we already know (that's what made
 * the old dimension-check honest but weak). Throws on any failure; the
 * caller (cardsRouter's /inspect route) is responsible for the "no verdict
 * available" fallback, this function never fabricates a result.
 */
export async function inspectCardPhoto(input: PhotoInspectionInput): Promise<PhotoInspectionResult> {
  const response = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${config.openai.apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model: "gpt-4o",
      temperature: 0,
      max_tokens: 200,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        {
          role: "user",
          content: [
            { type: "text", text: `Card: ${input.cardName}, set: ${input.setName}.` },
            { type: "image_url", image_url: { url: input.imageUrl, detail: "low" } },
          ],
        },
      ],
    }),
  });

  if (!response.ok) {
    const body = await response.text();
    await logEvent("vision.error", { status: response.status, body });
    throw new Error(`OpenAI vision request failed: HTTP ${response.status}`);
  }

  const data = (await response.json()) as {
    choices?: { message?: { content?: string } }[];
  };
  const raw = data.choices?.[0]?.message?.content;
  if (!raw) {
    throw new Error("OpenAI vision response had no content");
  }

  let parsed: Partial<PhotoInspectionResult>;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error("OpenAI vision response was not valid JSON");
  }

  if (typeof parsed.authentic !== "boolean" || typeof parsed.reasoning !== "string") {
    throw new Error("OpenAI vision response was missing required fields");
  }

  const confidence: PhotoInspectionResult["confidence"] =
    parsed.confidence === "low" || parsed.confidence === "medium" || parsed.confidence === "high"
      ? parsed.confidence
      : "medium";

  await logEvent("vision.inspected", {
    cardName: input.cardName,
    authentic: parsed.authentic,
    confidence,
  });

  return { authentic: parsed.authentic, confidence, reasoning: parsed.reasoning };
}
