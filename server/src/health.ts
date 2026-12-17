import type { ChatDeps } from "./chat.js";

/** GET /api/health: whether the server is configured. No secrets, no counts. */
export function handleHealth(deps: Pick<ChatDeps, "config" | "store">): Response {
  return new Response(
    JSON.stringify({
      ok: true,
      model: deps.config.model,
      effort: deps.config.effort,
      shared_limits: deps.store.kind === "redis",
    }),
    { headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } },
  );
}
