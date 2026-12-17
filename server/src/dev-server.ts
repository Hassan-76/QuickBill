/**
 * Local server for development: `npm run dev`, then POST to
 * http://localhost:8787/api/chat. Uses .env if present, else your
 * `ant auth login` profile for Claude.
 */
import { createServer } from "node:http";
import { handleChat } from "./chat.js";
import { productionDeps } from "./deps.js";
import { keyFromBase64 } from "./license.js";
import { handleHealth } from "./health.js";

const port = Number(process.env.PORT ?? 8787);

// Evals sign their own licence with a throwaway key; the dev server (bound to
// 127.0.0.1 only) can be told to trust it. Production never reads this.
const evalKey = process.env.EVAL_LICENSE_PUBLIC_KEY;
const deps = () =>
  evalKey ? { ...productionDeps(), licenseKey: keyFromBase64(evalKey) } : productionDeps();
if (evalKey) console.log("Eval mode: trusting EVAL_LICENSE_PUBLIC_KEY instead of the real licence key.");

createServer(async (req, res) => {
  const chunks: Buffer[] = [];
  for await (const c of req) chunks.push(c as Buffer);
  const request = new Request(`http://localhost:${port}${req.url ?? "/"}`, {
    method: req.method,
    headers: req.headers as Record<string, string>,
    body: req.method === "GET" || req.method === "HEAD" ? undefined : Buffer.concat(chunks),
  });
  const path = new URL(request.url).pathname;
  const response =
    path === "/api/chat"
      ? await handleChat(request, deps())
      : path === "/api/health"
        ? handleHealth(productionDeps())
        : new Response("Not found", { status: 404 });
  res.writeHead(response.status, Object.fromEntries(response.headers));
  res.end(Buffer.from(await response.arrayBuffer()));
}).listen(port, "127.0.0.1", () => {
  console.log(`QuickBill AI server on http://localhost:${port}`);
});
