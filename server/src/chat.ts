import Anthropic from "@anthropic-ai/sdk";
import { createHash } from "node:crypto";
import { SYSTEM_PROMPT, TOOLS, TOOL_NAMES } from "./agent-config.js";
import { estimateCostUsd, type ServerConfig } from "./config.js";
import { verifyLicense } from "./license.js";
import type { CounterStore } from "./store.js";
import type { KeyObject } from "node:crypto";

type CreateParams = Anthropic.Beta.MessageCreateParamsNonStreaming;
type BetaMessage = Anthropic.Beta.BetaMessage;
type MessageParam = Anthropic.Beta.BetaMessageParam;

export interface ChatDeps {
  config: ServerConfig;
  store: CounterStore;
  /** Calls Claude. Injected so tests never hit the network. */
  createMessage: (params: CreateParams) => Promise<BetaMessage>;
  now?: () => Date;
  /** One JSON line per request. Never receives message content. */
  log?: (entry: Record<string, unknown>) => void;
  /**
   * Licence public key override. Only the local dev server sets it, for
   * evals signed with a throwaway key (EVAL_LICENSE_PUBLIC_KEY). The Vercel
   * entry points never do.
   */
  licenseKey?: KeyObject;
}

export const MAX_BODY_BYTES = 256 * 1024;
export const MAX_MESSAGES = 60;
const MAX_TOKENS = 16000;

/** Block types the app may send back. Assistant blocks are echoed unchanged
 * from earlier responses (thinking blocks must be, for preserved thinking). */
const USER_BLOCKS = new Set(["text", "tool_result"]);
const ASSISTANT_BLOCKS = new Set(["text", "tool_use", "thinking", "redacted_thinking", "fallback"]);

class RequestError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

export interface ChatContext {
  today: string;
  weekday: string;
  time: string;
  currency: string;
  restaurant: string | null;
}

const WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

function parseContext(raw: unknown): ChatContext {
  if (typeof raw !== "object" || raw === null) {
    throw new RequestError(400, "invalid_context", "context is required");
  }
  const c = raw as Record<string, unknown>;
  const today = typeof c.today === "string" ? c.today : "";
  if (!/^\d{4}-\d{2}-\d{2}$/.test(today) || Number.isNaN(Date.parse(today))) {
    throw new RequestError(400, "invalid_context", "context.today must be YYYY-MM-DD");
  }
  const weekday = typeof c.weekday === "string" ? c.weekday : "";
  if (!WEEKDAYS.includes(weekday)) {
    throw new RequestError(400, "invalid_context", "context.weekday must be an English day name");
  }
  const time = typeof c.time === "string" ? c.time : "";
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) {
    throw new RequestError(400, "invalid_context", "context.time must be HH:MM");
  }
  const currency = typeof c.currency === "string" ? c.currency.trim() : "";
  if (currency.length === 0 || currency.length > 8 || /[<>]/.test(currency)) {
    throw new RequestError(400, "invalid_context", "context.currency is invalid");
  }
  let restaurant: string | null = null;
  if (typeof c.restaurant === "string" && c.restaurant.trim()) {
    restaurant = c.restaurant.replace(/[<>\r\n]/g, " ").trim().slice(0, 60);
  }
  return { today, weekday, time, currency, restaurant };
}

export function contextBlock(ctx: ChatContext): string {
  return [
    "<context>",
    `Today: ${ctx.weekday} ${ctx.today}, ${ctx.time} (shop's local time)`,
    `Currency: ${ctx.currency}`,
    ...(ctx.restaurant ? [`Restaurant: ${ctx.restaurant}`] : []),
    "</context>",
  ].join("\n");
}

function validateMessages(raw: unknown): MessageParam[] {
  if (!Array.isArray(raw) || raw.length === 0) {
    throw new RequestError(400, "invalid_messages", "messages must be a non-empty array");
  }
  if (raw.length > MAX_MESSAGES) {
    throw new RequestError(400, "conversation_too_long", `at most ${MAX_MESSAGES} messages`);
  }
  const bad = (i: number, why: string) => new RequestError(400, "invalid_messages", `message ${i}: ${why}`);
  const messages = raw.map((m, i): MessageParam => {
    if (typeof m !== "object" || m === null) {
      throw new RequestError(400, "invalid_messages", `message ${i} is not an object`);
    }
    const { role, content } = m as { role?: unknown; content?: unknown };
    if (role !== "user" && role !== "assistant") {
      throw new RequestError(400, "invalid_messages", `message ${i}: role must be user or assistant`);
    }
    if (i === 0 && role !== "user") {
      throw new RequestError(400, "invalid_messages", "the first message must be from the user");
    }
    if (typeof content === "string") {
      if (!content.trim()) throw new RequestError(400, "invalid_messages", `message ${i} is empty`);
      return { role, content };
    }
    if (!Array.isArray(content) || content.length === 0) {
      throw new RequestError(400, "invalid_messages", `message ${i}: content must be text or blocks`);
    }
    const allowed = role === "user" ? USER_BLOCKS : ASSISTANT_BLOCKS;
    const blocks = content.map((block) => {
      const type = (block as { type?: unknown })?.type;
      if (typeof type !== "string" || !allowed.has(type)) {
        throw new RequestError(400, "invalid_messages", `message ${i}: block type ${String(type)} not allowed`);
      }
      if (type === "tool_use") {
        const name = (block as { name?: unknown }).name;
        if (typeof name !== "string" || !TOOL_NAMES.has(name)) {
          throw new RequestError(400, "invalid_messages", `message ${i}: unknown tool ${String(name)}`);
        }
      }
      if (role === "user") return userBlock(block as Record<string, unknown>, (why) => bad(i, why));
      // Assistant blocks are echoed unchanged; the app never adds caching.
      if ("cache_control" in (block as object)) throw bad(i, "cache_control not allowed");
      return block;
    });
    return { role, content: blocks } as MessageParam;
  });
  const last = raw[raw.length - 1] as { role: string };
  if (last.role !== "user") {
    throw new RequestError(400, "invalid_messages", "the last message must be from the user");
  }
  return messages;
}

/**
 * Rebuilds a user block from the only fields the app sends. A tool result
 * must be text: a list of blocks could carry documents or images.
 */
function userBlock(b: Record<string, unknown>, bad: (why: string) => RequestError) {
  if (b.type === "text") {
    if (typeof b.text !== "string" || !b.text.trim()) throw bad("a text block needs text");
    return { type: "text", text: b.text };
  }
  if (typeof b.tool_use_id !== "string" || typeof b.content !== "string") {
    throw bad("a tool_result needs a tool_use_id and text content");
  }
  return {
    type: "tool_result",
    tool_use_id: b.tool_use_id,
    content: b.content,
    ...(b.is_error === true ? { is_error: true } : {}),
  };
}

/** Adds the <context> block to the start of the first user message. */
export function withContext(messages: MessageParam[], ctx: ChatContext): MessageParam[] {
  const [first, ...rest] = messages;
  if (!first) return messages;
  const ctxBlock: Anthropic.Beta.BetaTextBlockParam = { type: "text", text: contextBlock(ctx) };
  const original = first.content as string | Anthropic.Beta.BetaContentBlockParam[];
  const content: Anthropic.Beta.BetaContentBlockParam[] =
    typeof original === "string"
      ? [ctxBlock, { type: "text", text: original }]
      : [ctxBlock, ...original];
  return [{ role: "user", content }, ...rest];
}

export function buildParams(config: ServerConfig, messages: MessageParam[]): CreateParams {
  return {
    model: config.model,
    max_tokens: MAX_TOKENS,
    // Thinking is adaptive by default on current models; effort sets its depth.
    output_config: { effort: config.effort },
    // tools -> system is the stable, cached prefix. The top-level breakpoint
    // also caches the conversation so far for the next tool-loop step.
    tools: TOOLS,
    system: [{ type: "text", text: SYSTEM_PROMPT, cache_control: { type: "ephemeral" } }],
    cache_control: { type: "ephemeral" },
    messages,
    // If a safety classifier declines, retry server-side on Anthropic's
    // recommended fallback model instead of returning a refusal.
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
  };
}

export function machineTag(machine: string): string {
  return createHash("sha256").update(`qb-ai|${machine}`).digest("hex").slice(0, 12);
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}

function upstreamError(e: unknown): RequestError {
  if (e instanceof Anthropic.RateLimitError) {
    return new RequestError(503, "ai_busy", "The AI service is busy. Try again in a minute.");
  }
  if (e instanceof Anthropic.AuthenticationError || e instanceof Anthropic.PermissionDeniedError) {
    return new RequestError(500, "server_misconfigured", "The AI server is not set up correctly.");
  }
  if (e instanceof Anthropic.BadRequestError) {
    return new RequestError(502, "ai_rejected_request", "The AI service could not process this conversation.");
  }
  if (e instanceof Anthropic.APIConnectionError) {
    return new RequestError(502, "ai_unreachable", "Could not reach the AI service.");
  }
  if (e instanceof Anthropic.APIError) {
    return new RequestError(503, "ai_unavailable", "The AI service is unavailable right now.");
  }
  return new RequestError(500, "internal_error", "Something went wrong on the AI server.");
}

/**
 * POST /api/chat
 *
 * Body: { license, context: {today, weekday, time, currency, restaurant?},
 *         messages: [...] }
 * The app runs the agent loop: when the reply has stop_reason "tool_use",
 * it runs the tools on its own database and sends the conversation back
 * with the tool results. This server keeps no conversation state.
 */
export async function handleChat(request: Request, deps: ChatDeps): Promise<Response> {
  const started = Date.now();
  const now = deps.now ?? (() => new Date());
  const log = deps.log ?? ((e) => console.log(JSON.stringify(e)));
  const entry: Record<string, unknown> = { ts: now().toISOString(), route: "chat" };

  try {
    if (request.method !== "POST") throw new RequestError(405, "method_not_allowed", "Use POST");
    const declared = Number(request.headers.get("content-length") ?? 0);
    if (declared > MAX_BODY_BYTES) throw new RequestError(413, "too_large", "Request too large");
    const text = await request.text();
    if (Buffer.byteLength(text) > MAX_BODY_BYTES) {
      throw new RequestError(413, "too_large", "Request too large");
    }
    let body: Record<string, unknown>;
    try {
      body = JSON.parse(text) as Record<string, unknown>;
    } catch {
      throw new RequestError(400, "invalid_json", "Body must be JSON");
    }
    if (typeof body !== "object" || body === null) {
      throw new RequestError(400, "invalid_json", "Body must be a JSON object");
    }

    const lic = verifyLicense(body.license, now(), deps.licenseKey);
    if (!lic.ok) throw new RequestError(401, lic.reason, "This licence can't use the AI assistant.");
    const machine = lic.license.machine;
    entry.machine = machineTag(machine);
    if (deps.config.revokedMachines.has(machine)) {
      throw new RequestError(403, "revoked", "AI access has been turned off for this computer.");
    }

    const ctx = parseContext(body.context);
    const messages = validateMessages(body.messages);
    entry.messages = messages.length;

    const day = now().toISOString().slice(0, 10);
    const used = await deps.store.increment(`qb:ai:${day}:m:${machine}`, 2 * 86400);
    if (used > deps.config.dailyLimitPerMachine) {
      throw new RequestError(429, "daily_limit", "Today's AI limit for this computer is used up. It resets at 05:00 Pakistan time.");
    }
    const usedGlobal = await deps.store.increment(`qb:ai:${day}:all`, 2 * 86400);
    if (usedGlobal > deps.config.dailyLimitGlobal) {
      throw new RequestError(429, "service_limit", "The AI assistant has reached today's overall limit. Try again tomorrow.");
    }

    let reply: BetaMessage;
    try {
      reply = await deps.createMessage(buildParams(deps.config, withContext(messages, ctx)));
    } catch (e) {
      entry.upstream_error = e instanceof Anthropic.APIError ? `${e.status ?? "?"} ${e.constructor.name}` : String((e as Error)?.name);
      throw upstreamError(e);
    }

    const usage = reply.usage;
    const cost = estimateCostUsd(reply.model, usage);
    Object.assign(entry, {
      outcome: "ok",
      model: reply.model,
      stop_reason: reply.stop_reason,
      tools: reply.content.filter((b) => b.type === "tool_use").map((b) => (b as { name: string }).name),
      input_tokens: usage.input_tokens,
      output_tokens: usage.output_tokens,
      cache_write_tokens: usage.cache_creation_input_tokens ?? 0,
      cache_read_tokens: usage.cache_read_input_tokens ?? 0,
      cost_usd: cost,
      used_today: used,
    });

    return json(200, {
      content: reply.content,
      stop_reason: reply.stop_reason,
      stop_details: reply.stop_details ?? null,
      model: reply.model,
      usage: {
        input_tokens: usage.input_tokens,
        output_tokens: usage.output_tokens,
        cache_creation_input_tokens: usage.cache_creation_input_tokens ?? 0,
        cache_read_input_tokens: usage.cache_read_input_tokens ?? 0,
      },
      cost_usd: cost,
      limit: { used_today: used, daily_limit: deps.config.dailyLimitPerMachine },
    });
  } catch (e) {
    const err =
      e instanceof RequestError ? e : new RequestError(500, "internal_error", "Something went wrong on the AI server.");
    if (!(e instanceof RequestError)) entry.internal = String((e as Error)?.message ?? e).slice(0, 200);
    entry.outcome = err.code;
    entry.status = err.status;
    return json(err.status, { error: { code: err.code, message: err.message } });
  } finally {
    entry.ms = Date.now() - started;
    log(entry);
  }
}
