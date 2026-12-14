// Inline specifier: CI runs `deno test` from the repo root, where per-function deno.json files are not applied.
// deno-lint-ignore no-import-prefix
import { z } from "npm:zod@3.24.2";

export const MAX_MESSAGE_LENGTH = 2000;
/** 1.5 MB of JPEG is about 2.05 M base64 characters; the app downsizes well below that (same cap as food-analyze). */
export const MAX_IMAGE_BASE64_CHARS = 2_100_000;
/** Text read from an attached file (PDF, CSV, plain text) on the device; longer files are cut by the app. */
export const MAX_DOCUMENT_LENGTH = 12_000;

/** Photos per message: free accounts may attach 2, Pro 4 (the handler checks the tier). */
export const MAX_IMAGES = 4;
export const MAX_IMAGES_FREE = 2;

/** A photo the user attached to the message. */
export const coachImage = z.object({
  base64: z.string().min(100).max(MAX_IMAGE_BASE64_CHARS).regex(/^[A-Za-z0-9+/]+={0,2}$/),
  media_type: z.enum(["image/jpeg", "image/png", "image/webp"]).default("image/jpeg"),
}).strict();

/** A file the user attached: its name and the text the app read from it. */
export const coachDocument = z.object({
  name: z.string().trim().min(1).max(120),
  text: z.string().trim().min(1).max(MAX_DOCUMENT_LENGTH),
}).strict();

export const coachChatRequest = z.object({
  thread_id: z.string().uuid().optional(),
  /** Id of the user's message row. A retry sends the same id, so the server never stores the message twice (P079). */
  client_message_id: z.string().uuid().optional(),
  message: z.string().trim().min(1).max(MAX_MESSAGE_LENGTH),
  locale: z.string().regex(/^[a-z]{2}(-[A-Za-z0-9]{2,8})?$/),
  /** IANA zone of the device; the daily quota resets at the user's local midnight (P077). */
  time_zone: z.string().max(64).refine(isTimeZone, "unknown time zone").optional(),
  /** Optional attachments (added 2026-12); older apps never send them. */
  images: z.array(coachImage).min(1).max(MAX_IMAGES).optional(),
  document: coachDocument.optional(),
  /** "Think harder" in the attach menu (added 2026-12); honoured only on tiers that allow thinking. */
  thinking: z.boolean().optional(),
}).strict();

function isTimeZone(value: string): boolean {
  try {
    new Intl.DateTimeFormat("en", { timeZone: value });
    return true;
  } catch {
    return false;
  }
}

/** Input hygiene beyond length (P077): one short pattern repeated over and over, or almost no distinct characters. */
export function looksLikeSpam(message: string): boolean {
  const text = message.trim();
  if (/^([\s\S]{1,4}?)\1{15,}$/u.test(text)) return true;
  return text.length >= 20 && new Set(text.replace(/\s/g, "")).size <= 2;
}

/** Same text, ignoring case and whitespace runs. */
export function sameMessage(a: string, b: string): boolean {
  const norm = (value: string) => value.trim().replace(/\s+/g, " ").toLocaleLowerCase();
  return norm(a) === norm(b);
}

export type CoachChatRequest = z.infer<typeof coachChatRequest>;
