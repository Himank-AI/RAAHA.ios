import { handlePlacesProxyRequest } from "./handler.ts";
import { checkRateLimit } from "./rateLimiter.ts";

Deno.serve((req: Request): Promise<Response> =>
  handlePlacesProxyRequest(req, {
    getEnv: (name: string) => Deno.env.get(name),
    checkRateLimit,
    fetchFn: (input: string, init?: RequestInit) => fetch(input, init),
    nowMs: () => Date.now(),
  })
);
