// coach-chat (docs/04-AI-KOC.md §2):
//   1. JWT, input schema, input hygiene                       → 401 / 400
//   2. current ai_sharing consent                              → 403 consent_required
//   3. global daily spend cap (circuit breaker)                → 503 coach_unavailable
//   4. duplicate of the last answered message                  → 400 duplicate_message
//   5. atomic quota (per minute, per local day, by tier)       → 429 rate_limited / quota_exceeded
//   6. context (system prompt, user summary, last 12 messages)
//   7. agent loop over SSE; then the turn and every LLM call's usage are stored
// User data is read and written with the caller's JWT (RLS). Only quota, spend and usage go through the service role.
import { requireUser, type TokenVerifier } from "../_shared/auth.ts";
import { CORS_HEADERS, errorResponse, preflight } from "../_shared/errors.ts";
import { type Price } from "../_shared/llm/config.ts";
import { costUsd } from "../_shared/llm/pricing.ts";
import { type ChatInput, type LLMProvider, type ProviderError } from "../_shared/llm/types.ts";
import { coachChatRequest, looksLikeSpam, MAX_IMAGES_FREE, sameMessage } from "../_shared/schema.ts";
import { type CoachEvent, sseResponse } from "../_shared/sse.ts";
import { summarizeOverflow, type OverflowMessage } from "./summarize.ts";
import { type AgentOutcome, type CallRecord, emptyOutcome, runAgent } from "./agent.ts";
import { type Attachments, attachmentMarker, buildMessages, buildUserSummary, HISTORY_LIMIT, withImages, type HistoryMessage, type UserContext } from "./context.ts";
import { PROPOSAL_TOOLS } from "./tools/propose.ts";
import { READ_TOOLS } from "./tools/read.ts";
import { type CoachDb } from "./tools/types.ts";

export const COACH_TOOLS = [...READ_TOOLS, ...PROPOSAL_TOOLS];

export interface TierLimits {
  daily_messages: number;
  requests_per_minute: number;
  max_agent_steps: number;
  max_output_tokens_turn: number;
  thinking: boolean;
}

export interface QuotaDecision {
  allowed: boolean;
  reason: "rate_minute" | "daily" | null;
  tier: "free" | "pro";
  remaining: number;
  reset_at: string;
  limits: TierLimits;
}

export interface UsageRow {
  user_id: string;
  thread_id: string | null;
  provider: string;
  model: string;
  prompt_tokens: number;
  cached_tokens: number;
  completion_tokens: number;
  cost_usd: number;
  latency_ms: number;
  agent_steps: number;
  status: "ok" | "error" | "timeout";
}

/** Service-role operations (never user data). */
export interface CoachService {
  consumeQuota(userId: string, timeZone: string): Promise<QuotaDecision>;
  /** Gives one daily message back (the turn produced nothing); the per-minute counter is left alone. */
  refundQuota(userId: string, timeZone: string): Promise<void>;
  spendTodayUsd(): Promise<number>;
  recordUsage(rows: UsageRow[]): Promise<void>;
}

export interface CoachSettings {
  consentVersion: string;
  /**
   * Older consent versions still good for text-only turns: they covered messages, not photos or files. Lets an app
   * that predates attachments keep chatting while it records the current version.
   */
  textOnlyConsentVersions?: string[];
  /** Focus muscles and weight goal go to the provider; off until the consent text that names them is live. */
  sharesPlan?: boolean;
  dailySpendCapUsd: number;
  turnTimeoutMs: number;
  maxOutputTokensCall: number;
  prices: Record<string, Price>;
}

export interface CoachChatDeps {
  verify: TokenVerifier;
  /** A database handle acting as the caller (their JWT, RLS applies). */
  userDb: (token: string) => CoachDb;
  service: CoachService;
  /** A fresh provider per request; `onRetry` is told when the first attempt failed and is retried. */
  provider: (onRetry: (error: ProviderError, failed: LLMProvider) => void) => LLMProvider;
  settings: CoachSettings;
  newId?: () => string;
  today?: () => string;
}

const PROGRAM_WORK = /\b(program|routine|rutin|plan|split|antrenman programı)/i;

async function rpc<T>(db: CoachDb, fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await db.rpc(fn, args);
  if (error) throw new Error(`${fn}: ${error.message}`);
  return data as T;
}

export function createCoachChatHandler(deps: CoachChatDeps) {
  const newId = deps.newId ?? (() => crypto.randomUUID());
  const today = deps.today ?? (() => new Date().toISOString().slice(0, 10));

  return async (request: Request): Promise<Response> => {
    if (request.method === "OPTIONS") return preflight();
    if (request.method !== "POST") return errorResponse("method_not_allowed", "Use POST.");

    const auth = await requireUser(request, deps.verify);
    if (auth instanceof Response) return auth;

    let raw: unknown;
    try {
      raw = await request.json();
    } catch {
      return errorResponse("invalid_request", "Body must be JSON.");
    }
    const parsed = coachChatRequest.safeParse(raw);
    if (!parsed.success) {
      const issues = parsed.error.issues.map((issue: { path: PropertyKey[]; message: string }) => ({ path: issue.path.map(String).join("."), message: issue.message }));
      return errorResponse("invalid_request", "Invalid request body.", issues);
    }
    const input = parsed.data;
    if (looksLikeSpam(input.message)) return errorResponse("invalid_request", "The message looks like repeated characters.");

    const userId = auth.userId;
    const db = deps.userDb(auth.token);
    const { settings } = deps;

    try {
      const attaches = Boolean(input.images?.length || input.document);
      const versions = [settings.consentVersion, ...(attaches ? [] : settings.textOnlyConsentVersions ?? [])];
      let consented: string | null = null;
      for (const version of versions) {
        if (await rpc<boolean>(db, "coach_has_ai_consent", { p_version: version })) {
          consented = version;
          break;
        }
      }
      if (!consented) {
        return errorResponse("consent_required", "AI data sharing consent is needed.", { required_version: settings.consentVersion });
      }
      if ((await deps.service.spendTodayUsd()) >= settings.dailySpendCapUsd) {
        return errorResponse("coach_unavailable", "The coach is resting for today. Please try again tomorrow.");
      }

      const threadId = input.thread_id ?? newId();
      let history: HistoryMessage[] = [];
      let conversationSummary: string | null = null;
      let overflow: OverflowMessage[] = [];
      let decisions: { kind: string; decision: string }[] = [];
      if (input.thread_id) {
        const thread = await rpc<{
          messages: HistoryMessage[];
          summary?: string | null;
          overflow?: OverflowMessage[];
          last_user_message: string | null;
          last_turn_complete: boolean;
        }>(
          db, "coach_thread_history", { p_thread_id: input.thread_id, p_limit: HISTORY_LIMIT },
        );
        if (thread.last_turn_complete && thread.last_user_message && sameMessage(thread.last_user_message, input.message)) {
          return errorResponse("duplicate_message", "This message was just answered.");
        }
        decisions = (await rpc<{ kind: string; decision: string }[] | null>(db, "coach_recent_decisions", { p_thread_id: input.thread_id })) ?? [];
        history = thread.messages;
        conversationSummary = thread.summary ?? null;
        overflow = thread.overflow ?? [];
      }

      const quota = await deps.service.consumeQuota(userId, input.time_zone ?? "UTC");
      if (quota.allowed && quota.tier !== "pro" && (input.images?.length ?? 0) > MAX_IMAGES_FREE) {
        // The app never sends more; a modified client gets the message back and a clear refusal.
        await deps.service.refundQuota(userId, input.time_zone ?? "UTC");
        return errorResponse("pro_required", `Free accounts can attach up to ${MAX_IMAGES_FREE} photos per message.`, {
          max_images: MAX_IMAGES_FREE,
        });
      }
      if (!quota.allowed) {
        const retryAfter = Math.max(1, Math.ceil((Date.parse(quota.reset_at) - Date.now()) / 1000));
        return errorResponse(
          quota.reason === "rate_minute" ? "rate_limited" : "quota_exceeded",
          quota.reason === "rate_minute" ? "Too many requests; wait a moment." : "Daily coach messages used up.",
          { reason: quota.reason, reset_at: quota.reset_at, tier: quota.tier, upgrade_available: quota.tier === "free" },
          { "Retry-After": String(retryAfter) },
        );
      }

      // An older consent did not name the goal weight and the focus muscles.
      const sharesPlan = settings.sharesPlan === true && consented === settings.consentVersion;
      const context = await rpc<UserContext>(db, "coach_user_context", { p_locale: input.locale });
      const messages = withImages(buildMessages({
        userSummary: buildUserSummary(context ?? {}, today(), input.locale, sharesPlan),
        conversationSummary,
        pendingOverflow: overflow,
        decisions,
        history,
        message: input.message,
        document: input.document,
      }), input.images);
      return sseResponse(
        streamTurn({ deps, db, userId, threadId, input, messages, quota, context, newId, summary: conversationSummary, overflow }),
        CORS_HEADERS,
      );
    } catch (error) {
      console.error("coach-chat failed before streaming", error instanceof Error ? error.message : error);
      return errorResponse("internal", "Something went wrong.");
    }
  };
}

async function* streamTurn(turn: {
  deps: CoachChatDeps;
  db: CoachDb;
  userId: string;
  threadId: string;
  input: { message: string; locale: string; time_zone?: string; client_message_id?: string; thinking?: boolean } & Attachments;
  messages: ChatInput[];
  quota: QuotaDecision;
  context: UserContext | null;
  newId: () => string;
  summary: string | null;
  overflow: OverflowMessage[];
}): AsyncGenerator<CoachEvent> {
  const { deps, db, threadId, input, quota, newId } = turn;
  const calls: CallRecord[] = [];
  const outcome: AgentOutcome = emptyOutcome();
  let finished = false;
  const provider = deps.provider((error, failed) =>
    calls.push({
      provider: failed.name,
      model: failed.model,
      usage: { prompt_tokens: 0, cached_tokens: 0, completion_tokens: 0, reasoning_tokens: 0 },
      latencyMs: 0,
      step: 0,
      status: error.status === 408 ? "timeout" : "error",
    })
  );

  try {
    yield { type: "quota", remaining: quota.remaining, daily_messages: quota.limits.daily_messages, reset_at: quota.reset_at, tier: quota.tier };
    yield* runAgent(turn.messages, {
      provider,
      tools: COACH_TOOLS,
      toolContext: { db, locale: input.locale, profile: turn.context?.profile ?? null, newId },
      limits: {
        maxSteps: quota.limits.max_agent_steps,
        maxOutputTokensTurn: quota.limits.max_output_tokens_turn,
        maxOutputTokensCall: deps.settings.maxOutputTokensCall,
        turnTimeoutMs: deps.settings.turnTimeoutMs,
        thinking: quota.limits.thinking && (input.thinking === true || PROGRAM_WORK.test(input.message)),
      },
      locale: input.locale,
      onCall: (record) => calls.push(record),
      outcome,
    });
    finished = true;
    yield { type: "usage", ...outcome.usage };
    if (outcome.stopped !== "error") yield { type: "done", thread_id: threadId };
  } finally {
    if (!finished || outcome.status === "partial") {
      outcome.status = "partial";
      const last = outcome.messages.at(-1);
      if (last?.role === "assistant") last.status = "partial";
      else outcome.messages.push({ role: "assistant", content: "", status: "partial" });
    }
    // A turn that produced no answer at all (provider error, timeout before the first token, dropped connection)
    // does not cost the user a message.
    if (outcome.status !== "complete" || outcome.stopped === "error") {
      const produced = outcome.usage.completion_tokens > 0 || outcome.messages.some((m) => m.role === "assistant" && m.content.length > 0);
      if (!produced) {
        await deps.service.refundQuota(turn.userId, input.time_zone ?? "UTC").catch((error) =>
          console.error("coach-chat could not refund the quota", error instanceof Error ? error.message : error)
        );
      }
    }
    await persist(turn, outcome, calls).catch((error) =>
      console.error("coach-chat could not store the turn", error instanceof Error ? error.message : error)
    );
    if (outcome.status === "complete" && outcome.stopped !== "error") await rollSummary(turn, provider);
  }
}

/** Folds the overflow into the thread summary (best effort; on failure the old messages are just trimmed). */
async function rollSummary(
  turn: { deps: CoachChatDeps; db: CoachDb; userId: string; threadId: string; summary: string | null; overflow: OverflowMessage[] },
  provider: LLMProvider,
): Promise<void> {
  const result = await summarizeOverflow(provider, turn.summary, turn.overflow);
  if (!result) return;
  try {
    const { error } = await turn.db.rpc("coach_set_summary", { p_thread_id: turn.threadId, p_summary: result.summary, p_through: result.through });
    if (error) throw new Error(error.message);
    await turn.deps.service.recordUsage([{
      user_id: turn.userId,
      thread_id: turn.threadId,
      provider: provider.name,
      model: provider.model,
      prompt_tokens: result.usage.prompt_tokens,
      cached_tokens: result.usage.cached_tokens,
      completion_tokens: result.usage.completion_tokens,
      cost_usd: costUsd(result.usage, provider.name, provider.model, turn.deps.settings.prices),
      latency_ms: Math.max(0, Math.round(result.latencyMs)),
      agent_steps: 0,
      status: "ok",
    }]);
  } catch (error) {
    console.error("coach-chat could not store the summary", error instanceof Error ? error.message : error);
  }
}

async function persist(
  turn: { deps: CoachChatDeps; db: CoachDb; userId: string; threadId: string; input: { message: string; client_message_id?: string } & Attachments; newId: () => string },
  outcome: AgentOutcome,
  calls: CallRecord[],
): Promise<void> {
  const { deps, db, userId, threadId, input, newId } = turn;
  // The photo and the file text are not stored: only a marker line, so the history stays small and text-only.
  const marker = attachmentMarker({ images: input.images, document: input.document });
  const rows = [
    { id: input.client_message_id ?? newId(), role: "user", content: marker ? `${input.message}\n${marker}` : input.message, status: "complete" },
    ...outcome.messages.map((message) => ({ id: newId(), ...message, status: message.status ?? "complete" })),
  ];
  const saved = db.rpc("coach_save_turn", { p_thread_id: threadId, p_title: Array.from(input.message).slice(0, 60).join(""), p_messages: rows })
    .then(({ error }) => {
      if (error) throw new Error(`coach_save_turn: ${error.message}`);
    });
  const usage = calls.length
    ? deps.service.recordUsage(calls.map((call) => ({
      user_id: userId,
      thread_id: threadId,
      provider: call.provider,
      model: call.model,
      prompt_tokens: call.usage.prompt_tokens,
      cached_tokens: call.usage.cached_tokens,
      completion_tokens: call.usage.completion_tokens,
      cost_usd: costUsd(call.usage, call.provider, call.model, deps.settings.prices),
      latency_ms: Math.max(0, Math.round(call.latencyMs)),
      agent_steps: call.step,
      status: call.status,
    })))
    : Promise.resolve();
  await Promise.all([saved, usage]);
}
