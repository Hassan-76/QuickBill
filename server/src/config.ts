export type Effort = "low" | "medium" | "high" | "xhigh" | "max";

export interface ServerConfig {
  model: string;
  effort: Effort;
  dailyLimitPerMachine: number;
  dailyLimitGlobal: number;
  revokedMachines: Set<string>;
}

/** Models this server knows prices for. Others are refused at startup. */
export const PRICES_USD_PER_MTOK: Record<
  string,
  { input: number; output: number; cacheWrite: number; cacheRead: number }
> = {
  // cacheWrite = 5-minute cache write (1.25x input).
  "claude-opus-5-5": { input: 4, output: 20, cacheWrite: 5, cacheRead: 0.2 },
  "claude-sonnet-5-5": { input: 2, output: 10, cacheWrite: 2.5, cacheRead: 0.1 },
  // Haiku 5.5 cache read price assumed at 0.1x input; check the pricing page.
  "claude-haiku-5-5": { input: 0.1, output: 0.5, cacheWrite: 0.125, cacheRead: 0.01 },
  // Possible server-side fallback targets.
  "claude-opus-5": { input: 5, output: 25, cacheWrite: 6.25, cacheRead: 0.5 },
  "claude-opus-4-8": { input: 5, output: 25, cacheWrite: 6.25, cacheRead: 0.5 },
  "claude-sonnet-5": { input: 2, output: 10, cacheWrite: 2.5, cacheRead: 0.2 },
};

const EFFORTS: Effort[] = ["low", "medium", "high", "xhigh", "max"];

function positiveInt(value: string | undefined, fallback: number): number {
  const n = Number(value);
  return Number.isInteger(n) && n > 0 ? n : fallback;
}

export function configFromEnv(env: NodeJS.ProcessEnv = process.env): ServerConfig {
  const model = env.AI_MODEL?.trim() || "claude-opus-5-5";
  if (!["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"].includes(model)) {
    throw new Error(`AI_MODEL ${model} is not one this server supports`);
  }
  const effort = (env.AI_EFFORT?.trim() || "medium") as Effort;
  if (!EFFORTS.includes(effort)) throw new Error(`AI_EFFORT ${effort} is not valid`);
  return {
    model,
    effort,
    dailyLimitPerMachine: positiveInt(env.DAILY_LIMIT_PER_MACHINE, 150),
    dailyLimitGlobal: positiveInt(env.DAILY_LIMIT_GLOBAL, 3000),
    revokedMachines: new Set(
      (env.REVOKED_MACHINES ?? "")
        .split(",")
        .map((s) => s.trim().toUpperCase())
        .filter(Boolean),
    ),
  };
}

/** Estimated cost of one response, in US dollars. Null for an unknown model. */
export function estimateCostUsd(
  model: string,
  usage: {
    input_tokens: number;
    output_tokens: number;
    cache_creation_input_tokens?: number | null;
    cache_read_input_tokens?: number | null;
  },
): number | null {
  const p = PRICES_USD_PER_MTOK[model];
  if (!p) return null;
  const cost =
    usage.input_tokens * p.input +
    usage.output_tokens * p.output +
    (usage.cache_creation_input_tokens ?? 0) * p.cacheWrite +
    (usage.cache_read_input_tokens ?? 0) * p.cacheRead;
  return Math.round(cost) / 1_000_000;
}
