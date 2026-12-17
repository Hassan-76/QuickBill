import { handleChat } from "../src/chat.js";
import { productionDeps } from "../src/deps.js";

export async function POST(request: Request): Promise<Response> {
  return handleChat(request, productionDeps());
}
