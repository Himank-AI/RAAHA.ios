import {
  computeSafeNearbyRadiusMeters,
  containsCoordinateInChennaiPolygon,
  isExcludedByAdministrativeMetadata,
  type LatLng,
} from "./chennaiRestrictions.ts";
import { checkRateLimit, type ProxyAction } from "./rateLimiter.ts";

const GOOGLE_PLACES_ORIGIN = "https://places.googleapis.com";
const MAX_REQUEST_BODY_BYTES = 4096;
const MAX_PHOTO_BYTES = 5 * 1024 * 1024; // 5 MB
const UPSTREAM_JSON_TIMEOUT_MS = 8000;
const UPSTREAM_PHOTO_TIMEOUT_MS = 8000;

const PLACE_ID_REGEX = /^[A-Za-z0-9_-]{10,200}$/;
const PHOTO_NAME_REGEX = /^places\/[A-Za-z0-9_-]{10,200}\/photos\/[A-Za-z0-9_-]{10,500}$/;
const ALLOWED_IMAGE_MIMES = new Set(["image/jpeg", "image/png", "image/webp"]);
const ALLOWED_PHOTO_CDN_SUFFIXES = [".googleusercontent.com", ".ggpht.com"];

function isAllowedGooglePhotoCDNUrl(rawUri: string): URL | null {
  let parsed: URL;
  try {
    parsed = new URL(rawUri);
  } catch {
    return null;
  }
  if (parsed.protocol !== "https:" || parsed.username || parsed.password) {
    return null;
  }
  const host = parsed.hostname.toLowerCase();
  const isGoogleCDN = ALLOWED_PHOTO_CDN_SUFFIXES.some(
    (suffix) => host === suffix.slice(1) || host.endsWith(suffix),
  );
  return isGoogleCDN ? parsed : null;
}

const NEARBY_FIELD_MASK = [
  "places.id",
  "places.displayName",
  "places.primaryType",
  "places.types",
  "places.shortFormattedAddress",
  "places.formattedAddress",
  "places.addressComponents",
  "places.location",
  "places.businessStatus",
  "places.googleMapsUri",
].join(",");

const DETAILS_FIELD_MASK = [
  "id",
  "displayName",
  "primaryType",
  "types",
  "formattedAddress",
  "shortFormattedAddress",
  "addressComponents",
  "location",
  "businessStatus",
  "googleMapsUri",
  "internationalPhoneNumber",
  "nationalPhoneNumber",
  "websiteUri",
  "currentOpeningHours.openNow",
  "currentOpeningHours.weekdayDescriptions",
  "regularOpeningHours.openNow",
  "regularOpeningHours.weekdayDescriptions",
  "rating",
  "userRatingCount",
  "photos",
].join(",");

const NO_STORE_HEADERS: Record<string, string> = {
  "Cache-Control": "no-store, no-cache, must-revalidate, max-age=0",
  Pragma: "no-cache",
};

const FILTER_TO_INCLUDED_TYPES: Record<string, string[]> = {
  all: [
    "restaurant",
    "cafe",
    "park",
    "tourist_attraction",
    "shopping_mall",
    "hindu_temple",
    "museum",
  ],
  restaurants: ["restaurant"],
  cafes: ["cafe", "bakery", "coffee_shop"],
  parks: ["park", "national_park", "garden"],
  beaches: ["beach", "natural_feature"],
  touristSpots: ["tourist_attraction", "museum", "hindu_temple", "historical_landmark"],
  shopping: ["shopping_mall", "department_store", "market"],
  entertainment: ["movie_theater", "amusement_center", "bowling_alley", "performing_arts_theater"],
};

function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...NO_STORE_HEADERS,
      ...extraHeaders,
    },
  });
}

function errorResponse(code: string, message: string, status: number, extraHeaders: Record<string, string> = {}): Response {
  return jsonResponse({ error: { code, message } }, status, extraHeaders);
}

interface GooglePlacePayload {
  id?: string;
  displayName?: { text?: string };
  primaryType?: string;
  types?: string[];
  formattedAddress?: string;
  shortFormattedAddress?: string;
  addressComponents?: Array<{
    types?: string[];
    longText?: string;
    shortText?: string;
  }>;
  location?: { latitude?: number; longitude?: number };
  businessStatus?: string;
  googleMapsUri?: string;
  internationalPhoneNumber?: string;
  nationalPhoneNumber?: string;
  websiteUri?: string;
  currentOpeningHours?: { openNow?: boolean; weekdayDescriptions?: string[] };
  regularOpeningHours?: { openNow?: boolean; weekdayDescriptions?: string[] };
  rating?: number;
  userRatingCount?: number;
  photos?: Array<{
    name?: string;
    googleMapsUri?: string;
    flagContentUri?: string;
    authorAttributions?: Array<{
      displayName?: string;
      uri?: string;
    }>;
  }>;
}

function extractLocality(components: GooglePlacePayload["addressComponents"]): string {
  if (!components) return "Chennai";
  const preferredTypes = ["sublocality_level_1", "sublocality", "neighborhood", "locality"];
  for (const targetType of preferredTypes) {
    const match = components.find((c) => c.types?.includes(targetType) && c.longText);
    if (match?.longText) return match.longText;
  }
  return "Chennai";
}

function normalizePlace(raw: GooglePlacePayload, includeDetailFields: boolean) {
  const lat = raw.location?.latitude;
  const lon = raw.location?.longitude;
  if (!raw.id || typeof lat !== "number" || typeof lon !== "number") {
    return null;
  }
  if (isExcludedByAdministrativeMetadata(raw.addressComponents, raw.formattedAddress ?? raw.shortFormattedAddress)) {
    return null;
  }

  const opening = raw.currentOpeningHours ?? raw.regularOpeningHours;
  const firstPhoto = includeDetailFields ? raw.photos?.[0] : undefined;
  const validPhotoName =
    firstPhoto?.name && PHOTO_NAME_REGEX.test(firstPhoto.name) ? firstPhoto.name : null;

  return {
    id: raw.id,
    name: raw.displayName?.text ?? "Unnamed Place",
    primaryType: raw.primaryType ?? null,
    types: raw.types ?? [],
    address: raw.shortFormattedAddress ?? raw.formattedAddress ?? "",
    locality: extractLocality(raw.addressComponents),
    latitude: lat,
    longitude: lon,
    businessStatus: raw.businessStatus ?? null,
    googleMapsUri: raw.googleMapsUri ?? null,
    rating: includeDetailFields && typeof raw.rating === "number" ? raw.rating : null,
    reviewCount: includeDetailFields && typeof raw.userRatingCount === "number" ? raw.userRatingCount : null,
    openNow: includeDetailFields && typeof opening?.openNow === "boolean" ? opening.openNow : null,
    weekdayHours: includeDetailFields ? opening?.weekdayDescriptions ?? [] : [],
    phoneNumber: includeDetailFields ? raw.internationalPhoneNumber ?? raw.nationalPhoneNumber ?? null : null,
    websiteUrl: includeDetailFields ? raw.websiteUri ?? null : null,
    photo:
      includeDetailFields && validPhotoName
        ? {
            name: validPhotoName,
            googleMapsUri: firstPhoto?.googleMapsUri ?? null,
            flagContentUri: firstPhoto?.flagContentUri ?? null,
            authorAttributions: (firstPhoto?.authorAttributions ?? [])
              .filter((a) => typeof a.displayName === "string" && a.displayName.trim().length > 0)
              .map((a) => ({
                displayName: a.displayName!.trim(),
                uri: a.uri ?? null,
              })),
          }
        : null,
  };
}

class UpstreamTimeoutError extends Error {
  constructor() {
    super("Upstream Places request timed out.");
    this.name = "UpstreamTimeoutError";
  }
}

class ClientAbortedError extends Error {
  constructor() {
    super("Client cancelled request.");
    this.name = "ClientAbortedError";
  }
}

async function cancelResponseBody(res: Response | null | undefined): Promise<void> {
  if (!res?.body) return;
  try {
    await res.body.cancel();
  } catch {
    // Ignore stream cancellation failures during cleanup.
  }
}

/**
 * Enforces a deadline across the entire upstream operation (headers + body/JSON/stream),
 * while also propagating incoming client cancellation and cleaning up timers.
 */
async function withUpstreamTimeout<T>(
  reqSignal: AbortSignal | undefined,
  timeoutMs: number,
  operation: (signal: AbortSignal) => Promise<T>,
): Promise<T> {
  const controller = new AbortController();
  let timedOut = false;
  let clientCancelled = false;

  const timer = setTimeout(() => {
    timedOut = true;
    controller.abort(new UpstreamTimeoutError());
  }, timeoutMs);

  const onClientAbort = () => {
    clientCancelled = true;
    controller.abort(new ClientAbortedError());
  };

  if (reqSignal?.aborted) {
    onClientAbort();
  } else {
    reqSignal?.addEventListener("abort", onClientAbort, { once: true });
  }

  try {
    return await operation(controller.signal);
  } catch (err) {
    if (timedOut) {
      throw new UpstreamTimeoutError();
    }
    if (clientCancelled) {
      throw new ClientAbortedError();
    }
    throw err;
  } finally {
    clearTimeout(timer);
    reqSignal?.removeEventListener("abort", onClientAbort);
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  const startedAt = Date.now();
  if (req.method !== "POST") {
    return errorResponse("method_not_allowed", "Only POST is supported.", 405);
  }

  const contentLength = Number.parseInt(req.headers.get("content-length") ?? "0", 10);
  if (Number.isFinite(contentLength) && contentLength > MAX_REQUEST_BODY_BYTES) {
    return errorResponse("payload_too_large", "Request payload too large.", 413);
  }

  let rawBodyText: string;
  try {
    rawBodyText = await req.text();
  } catch {
    return errorResponse("bad_request", "Unable to read request body.", 400);
  }
  if (new TextEncoder().encode(rawBodyText).length > MAX_REQUEST_BODY_BYTES) {
    return errorResponse("payload_too_large", "Request payload too large.", 413);
  }

  let body: Record<string, unknown>;
  try {
    body = JSON.parse(rawBodyText) as Record<string, unknown>;
  } catch {
    return errorResponse("bad_request", "Invalid JSON payload.", 400);
  }

  const action = body.action;
  if (action === "search" || action === "autocomplete") {
    return errorResponse(
      "deferred_policy_clearance",
      "Text search and autocomplete are deferred pending Chennai polygon policy clearance (B3).",
      501,
    );
  }

  if (action !== "nearby" && action !== "details" && action !== "photo") {
    return errorResponse("bad_request", "Unsupported proxy action.", 400);
  }
  const validatedAction: ProxyAction = action;

  const googleApiKey = Deno.env.get("GOOGLE_PLACES_API_KEY")?.trim();
  if (!googleApiKey) {
    return errorResponse("proxy_unconfigured", "Places service is unavailable.", 503);
  }

  const rateResult = await checkRateLimit(req, validatedAction);
  if (rateResult.status === "unavailable") {
    return errorResponse("rate_limiter_unavailable", "Rate-limit verification is temporarily unavailable.", 503);
  }
  if (rateResult.status === "limited") {
    return errorResponse("rate_limited", "Too many requests. Please try again shortly.", 429, {
      "Retry-After": String(rateResult.retryAfterSeconds),
    });
  }

  const rateHeader = { "X-RateLimit-Remaining": String(rateResult.remaining) };

  try {
    if (validatedAction === "nearby") {
      const rawCenter = body.center as Partial<LatLng> | undefined;
      if (
        !rawCenter ||
        typeof rawCenter.latitude !== "number" ||
        typeof rawCenter.longitude !== "number"
      ) {
        return errorResponse("bad_request", "A valid first-party Chennai coordinate is required.", 400, rateHeader);
      }

      const anchor: LatLng = { latitude: rawCenter.latitude, longitude: rawCenter.longitude };
      if (!containsCoordinateInChennaiPolygon(anchor)) {
        return errorResponse("outside_service_area", "Anchor coordinate is outside the Chennai boundary.", 400, rateHeader);
      }

      const requestedRadius =
        typeof body.radiusMeters === "number" && Number.isFinite(body.radiusMeters)
          ? body.radiusMeters
          : 5000;
      const safeRadius = computeSafeNearbyRadiusMeters(anchor, requestedRadius);
      if (safeRadius === null) {
        return jsonResponse({ places: [], nextPageToken: null, source: "google_places_new" }, 200, rateHeader);
      }

      const filterKey = typeof body.filter === "string" && body.filter in FILTER_TO_INCLUDED_TYPES
        ? body.filter
        : "all";

      const upstreamOutcome = await withUpstreamTimeout(
        req.signal,
        UPSTREAM_JSON_TIMEOUT_MS,
        async (signal) => {
          const upstreamRes = await fetch(
            `${GOOGLE_PLACES_ORIGIN}/v1/places:searchNearby`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                "X-Goog-Api-Key": googleApiKey,
                "X-Goog-FieldMask": NEARBY_FIELD_MASK,
              },
              body: JSON.stringify({
                includedTypes: FILTER_TO_INCLUDED_TYPES[filterKey],
                maxResultCount: 20,
                rankPreference: "DISTANCE",
                languageCode: "en",
                locationRestriction: {
                  circle: {
                    center: anchor,
                    radius: safeRadius,
                  },
                },
              }),
              signal,
            },
          );

          if (upstreamRes.status === 429) {
            await cancelResponseBody(upstreamRes);
            return { kind: "error" as const, res: errorResponse("rate_limited", "Upstream Places quota exceeded.", 429, rateHeader) };
          }
          if (!upstreamRes.ok) {
            await cancelResponseBody(upstreamRes);
            return { kind: "error" as const, res: errorResponse("upstream_error", "Failed to load nearby places.", 502, rateHeader) };
          }

          const upstreamJson = (await upstreamRes.json()) as { places?: GooglePlacePayload[] };
          return { kind: "ok" as const, upstreamJson };
        },
      );

      if (upstreamOutcome.kind === "error") {
        return upstreamOutcome.res;
      }

      const places = (upstreamOutcome.upstreamJson.places ?? [])
        .map((p) => normalizePlace(p, false))
        .filter((p): p is NonNullable<typeof p> => p !== null);

      console.info(JSON.stringify({
        action: "nearby",
        status: 200,
        count: places.length,
        radius: safeRadius,
        latencyMs: Date.now() - startedAt,
      }));
      return jsonResponse({ places, nextPageToken: null, source: "google_places_new" }, 200, rateHeader);
    }

    if (validatedAction === "details") {
      const placeId = typeof body.placeId === "string" ? body.placeId.trim() : "";
      if (!PLACE_ID_REGEX.test(placeId)) {
        return errorResponse("bad_request", "Invalid place identifier.", 400, rateHeader);
      }

      const url = new URL(`${GOOGLE_PLACES_ORIGIN}/v1/places/${encodeURIComponent(placeId)}`);
      url.searchParams.set("languageCode", "en");
      url.searchParams.set("regionCode", "IN");

      const upstreamOutcome = await withUpstreamTimeout(
        req.signal,
        UPSTREAM_JSON_TIMEOUT_MS,
        async (signal) => {
          const upstreamRes = await fetch(
            url.toString(),
            {
              method: "GET",
              headers: {
                "X-Goog-Api-Key": googleApiKey,
                "X-Goog-FieldMask": DETAILS_FIELD_MASK,
              },
              signal,
            },
          );

          if (upstreamRes.status === 429) {
            await cancelResponseBody(upstreamRes);
            return { kind: "error" as const, res: errorResponse("rate_limited", "Upstream Places quota exceeded.", 429, rateHeader) };
          }
          if (!upstreamRes.ok) {
            await cancelResponseBody(upstreamRes);
            return { kind: "error" as const, res: errorResponse("upstream_error", "Failed to load place details.", 502, rateHeader) };
          }

          const rawPlace = (await upstreamRes.json()) as GooglePlacePayload;
          return { kind: "ok" as const, rawPlace };
        },
      );

      if (upstreamOutcome.kind === "error") {
        return upstreamOutcome.res;
      }

      const normalized = normalizePlace(upstreamOutcome.rawPlace, true);
      if (!normalized) {
        return errorResponse("outside_service_area", "Place is outside the approved Chennai service area.", 422, rateHeader);
      }

      console.info(JSON.stringify({
        action: "details",
        status: 200,
        latencyMs: Date.now() - startedAt,
      }));
      return jsonResponse({ place: normalized, source: "google_places_new" }, 200, rateHeader);
    }

    // action === "photo"
    if ("url" in body || "photoUri" in body) {
      return errorResponse("bad_request", "Arbitrary photo URLs are not accepted.", 400, rateHeader);
    }
    const photoName = typeof body.photoName === "string" ? body.photoName.trim() : "";
    if (!PHOTO_NAME_REGEX.test(photoName)) {
      return errorResponse("bad_request", "Invalid photo resource name.", 400, rateHeader);
    }

    const rawWidth = typeof body.maxWidthPx === "number" && Number.isFinite(body.maxWidthPx)
      ? Math.round(body.maxWidthPx)
      : 900;
    const maxWidthPx = Math.min(1000, Math.max(100, rawWidth));

    // Timeout wraps the complete two-step upstream photo pipeline:
    // 1. Resolve short-lived Google CDN URI with skipHttpRedirect=true & redirect="error"
    //    so X-Goog-Api-Key is never forwarded across any redirect.
    // 2. Fetch and stream image bytes from the validated Google CDN host without API key.
    const mediaMetaUrl = `${GOOGLE_PLACES_ORIGIN}/v1/${photoName}/media?maxWidthPx=${maxWidthPx}&skipHttpRedirect=true`;
    const photoOutcome = await withUpstreamTimeout(
      req.signal,
      UPSTREAM_PHOTO_TIMEOUT_MS,
      async (signal) => {
        const metaRes = await fetch(
          mediaMetaUrl,
          {
            method: "GET",
            headers: { "X-Goog-Api-Key": googleApiKey },
            redirect: "error",
            signal,
          },
        );

        if (metaRes.status === 429) {
          await cancelResponseBody(metaRes);
          return { kind: "error" as const, res: errorResponse("rate_limited", "Upstream photo quota exceeded.", 429, rateHeader) };
        }
        if (!metaRes.ok) {
          await cancelResponseBody(metaRes);
          return { kind: "error" as const, res: errorResponse("upstream_error", "Failed to resolve place photo.", 502, rateHeader) };
        }

        const metaJson = (await metaRes.json()) as { photoUri?: string };
        const validatedCdnUrl = typeof metaJson.photoUri === "string"
          ? isAllowedGooglePhotoCDNUrl(metaJson.photoUri)
          : null;
        if (!validatedCdnUrl) {
          return { kind: "error" as const, res: errorResponse("upstream_error", "Invalid upstream photo URI.", 502, rateHeader) };
        }

        const upstreamPhoto = await fetch(
          validatedCdnUrl.toString(),
          {
            method: "GET",
            redirect: "error",
            signal,
          },
        );

        if (upstreamPhoto.status === 429) {
          await cancelResponseBody(upstreamPhoto);
          return { kind: "error" as const, res: errorResponse("rate_limited", "Upstream photo quota exceeded.", 429, rateHeader) };
        }
        if (!upstreamPhoto.ok || !upstreamPhoto.body) {
          await cancelResponseBody(upstreamPhoto);
          return { kind: "error" as const, res: errorResponse("upstream_error", "Failed to load place photo.", 502, rateHeader) };
        }

        const contentTypeHeader = (upstreamPhoto.headers.get("content-type") ?? "")
          .split(";")[0]
          .trim()
          .toLowerCase();
        if (!ALLOWED_IMAGE_MIMES.has(contentTypeHeader)) {
          await cancelResponseBody(upstreamPhoto);
          return { kind: "error" as const, res: errorResponse("upstream_error", "Invalid upstream image content type.", 502, rateHeader) };
        }

        const headerLen = Number.parseInt(upstreamPhoto.headers.get("content-length") ?? "0", 10);
        if (Number.isFinite(headerLen) && headerLen > MAX_PHOTO_BYTES) {
          await cancelResponseBody(upstreamPhoto);
          return { kind: "error" as const, res: errorResponse("payload_too_large", "Photo exceeds size limit.", 413, rateHeader) };
        }

        const reader = upstreamPhoto.body.getReader();
        const chunks: Uint8Array[] = [];
        let totalBytes = 0;
        let streamCompleted = false;

        try {
          while (true) {
            const { done, value } = await reader.read();
            if (done) {
              streamCompleted = true;
              break;
            }
            if (value) {
              totalBytes += value.byteLength;
              if (totalBytes > MAX_PHOTO_BYTES) {
                return { kind: "error" as const, res: errorResponse("payload_too_large", "Photo exceeds size limit.", 413, rateHeader) };
              }
              chunks.push(value);
            }
          }
        } finally {
          if (!streamCompleted) {
            try {
              await reader.cancel();
            } catch {
              // Ignore stream cancellation failures during cleanup.
            }
          }
        }

        const combined = new Uint8Array(totalBytes);
        let offset = 0;
        for (const chunk of chunks) {
          combined.set(chunk, offset);
          offset += chunk.byteLength;
        }

        return {
          kind: "ok" as const,
          combined,
          contentTypeHeader,
          totalBytes,
        };
      },
    );

    if (photoOutcome.kind === "error") {
      return photoOutcome.res;
    }

    console.info(JSON.stringify({
      action: "photo",
      status: 200,
      bytes: photoOutcome.totalBytes,
      latencyMs: Date.now() - startedAt,
    }));

    return new Response(photoOutcome.combined, {
      status: 200,
      headers: {
        "Content-Type": photoOutcome.contentTypeHeader,
        "Content-Length": String(photoOutcome.totalBytes),
        ...NO_STORE_HEADERS,
        ...rateHeader,
      },
    });
  } catch (err) {
    if (err instanceof UpstreamTimeoutError || (err instanceof DOMException && err.name === "AbortError")) {
      return errorResponse("upstream_timeout", "Upstream Places request timed out.", 504, rateHeader);
    }
    if (err instanceof ClientAbortedError) {
      return errorResponse("request_cancelled", "Request was cancelled by the client.", 499, rateHeader);
    }
    return errorResponse("upstream_error", "Unexpected proxy error.", 502, rateHeader);
  }
});
