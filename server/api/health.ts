import { productionDeps } from "../src/deps.js";
import { handleHealth } from "../src/health.js";

export function GET(): Response {
  return handleHealth(productionDeps());
}
