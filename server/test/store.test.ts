import { describe, expect, it, vi } from "vitest";
import { MemoryStore, RedisRestStore, storeFromEnv } from "../src/store.js";

describe("MemoryStore", () => {
  it("counts and expires", async () => {
    let now = 0;
    const s = new MemoryStore(() => now);
    expect(await s.increment("k", 10)).toBe(1);
    expect(await s.increment("k", 10)).toBe(2);
    now = 10_001;
    expect(await s.increment("k", 10)).toBe(1);
  });
});

describe("RedisRestStore", () => {
  it("sends INCR + EXPIRE NX in one pipeline call", async () => {
    const fetchFn = vi.fn(async () => new Response(JSON.stringify([{ result: 7 }, { result: 0 }])));
    const s = new RedisRestStore("https://kv.example/", "tok", fetchFn as unknown as typeof fetch);
    expect(await s.increment("qb:x", 60)).toBe(7);
    const [url, init] = fetchFn.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("https://kv.example/pipeline");
    expect((init.headers as Record<string, string>).Authorization).toBe("Bearer tok");
    expect(JSON.parse(init.body as string)).toEqual([["INCR", "qb:x"], ["EXPIRE", "qb:x", "60", "NX"]]);
  });

  it("throws on store errors so requests fail closed", async () => {
    const s = new RedisRestStore("https://kv", "t", (async () => new Response("no", { status: 500 })) as unknown as typeof fetch);
    await expect(s.increment("k", 1)).rejects.toThrow();
  });
});

it("storeFromEnv picks Redis only when both URL and token are set", () => {
  expect(storeFromEnv({}).kind).toBe("memory");
  expect(storeFromEnv({ KV_REST_API_URL: "https://x" }).kind).toBe("memory");
  expect(storeFromEnv({ KV_REST_API_URL: "https://x", KV_REST_API_TOKEN: "t" }).kind).toBe("redis");
});
