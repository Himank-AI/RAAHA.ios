import { Pool } from "jsr:@db/postgres@^0.19";
import {
  POOL_SIZE,
  type ProxyAction,
  type RateLimitCheckOutcome,
  RateLimiterCoordinator,
} from "./rateLimiterCore.ts";

export type { ProxyAction, RateLimitCheckOutcome };

const defaultCoordinator = new RateLimiterCoordinator(
  (dbUrl: string) => new Pool(dbUrl, POOL_SIZE, true),
  (name: string) => Deno.env.get(name),
);

export function checkRateLimit(
  req: Request,
  action: ProxyAction,
  userSub?: string,
): Promise<RateLimitCheckOutcome> {
  return defaultCoordinator.checkRateLimit(req, action, userSub);
}
