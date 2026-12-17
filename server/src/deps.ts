import Anthropic from "@anthropic-ai/sdk";
import type { ChatDeps } from "./chat.js";
import { configFromEnv } from "./config.js";
import { storeFromEnv } from "./store.js";

let cached: ChatDeps | undefined;

/**
 * Production wiring, built once per instance. The Anthropic client reads
 * ANTHROPIC_API_KEY (Vercel env var) or, locally, an `ant auth login` profile.
 */
export function productionDeps(): ChatDeps {
  if (cached) return cached;
  // No SDK retry: a retry after a slow first try would run past Vercel's 60 s
  // maxDuration and the app would get an HTML 504 instead of a clear error.
  const client = new Anthropic({ timeout: 55_000, maxRetries: 0 });
  cached = {
    config: configFromEnv(),
    store: storeFromEnv(),
    createMessage: (params) => client.beta.messages.create(params),
  };
  return cached;
}
