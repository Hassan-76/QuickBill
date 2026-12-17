/**
 * Counters for the daily limits. Vercel runs many short-lived instances, so
 * production needs a shared store (Upstash Redis over its REST API, which
 * the Vercel Marketplace provisions as KV_REST_API_URL / KV_REST_API_TOKEN).
 * Without one, counts live in memory per instance: fine for local runs and
 * tests, not a real limit in production (the health endpoint reports it).
 */
export interface CounterStore {
  readonly kind: "memory" | "redis";
  /** Adds 1 to [key] and returns the new value. The key expires after [ttlSeconds]. */
  increment(key: string, ttlSeconds: number): Promise<number>;
}

export class MemoryStore implements CounterStore {
  readonly kind = "memory" as const;
  private readonly counts = new Map<string, { value: number; expiresAt: number }>();

  constructor(private readonly clock: () => number = Date.now) {}

  async increment(key: string, ttlSeconds: number): Promise<number> {
    const now = this.clock();
    const current = this.counts.get(key);
    if (!current || current.expiresAt <= now) {
      this.counts.set(key, { value: 1, expiresAt: now + ttlSeconds * 1000 });
      return 1;
    }
    current.value += 1;
    return current.value;
  }
}

export class RedisRestStore implements CounterStore {
  readonly kind = "redis" as const;

  constructor(
    private readonly url: string,
    private readonly token: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async increment(key: string, ttlSeconds: number): Promise<number> {
    // INCR, then set the expiry only if the key has none (NX), in one round trip.
    const res = await this.fetchFn(`${this.url.replace(/\/$/, "")}/pipeline`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${this.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify([
        ["INCR", key],
        ["EXPIRE", key, String(ttlSeconds), "NX"],
      ]),
    });
    if (!res.ok) throw new Error(`counter store error ${res.status}`);
    const body = (await res.json()) as Array<{ result?: unknown; error?: string }>;
    const value = body[0]?.result;
    if (typeof value !== "number") {
      throw new Error(`counter store error: ${body[0]?.error ?? "bad reply"}`);
    }
    return value;
  }
}

export function storeFromEnv(env: NodeJS.ProcessEnv = process.env): CounterStore {
  const url = env.KV_REST_API_URL || env.UPSTASH_REDIS_REST_URL;
  const token = env.KV_REST_API_TOKEN || env.UPSTASH_REDIS_REST_TOKEN;
  return url && token ? new RedisRestStore(url, token) : new MemoryStore();
}
