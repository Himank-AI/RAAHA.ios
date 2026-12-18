// Canonical 17-vertex Chennai Metropolitan Area geometry matching
// `Raaha/Features/Explore/ChennaiServiceArea.swift`.
// Edges are linear segments in (latitude, longitude) degree coordinate space.

export interface LatLng {
  latitude: number;
  longitude: number;
}

export const CHENNAI_DEFAULT_CENTER: LatLng = {
  latitude: 13.0827,
  longitude: 80.2707,
};

export const CHENNAI_BOUNDING_BOX = {
  minLat: 12.8300,
  maxLat: 13.2800,
  minLon: 80.0200,
  maxLon: 80.3350,
} as const;

export const CHENNAI_BOUNDARY_POLYGON: ReadonlyArray<LatLng> = [
  { latitude: 13.2600, longitude: 80.3350 }, // Ennore Port / North Coast
  { latitude: 13.2800, longitude: 80.2600 }, // Minjur North
  { latitude: 13.2300, longitude: 80.1500 }, // Sholavaram / Red Hills North
  { latitude: 13.1800, longitude: 80.1200 }, // Puzhal / Ambattur North
  { latitude: 13.1200, longitude: 80.0600 }, // Avadi / Pattabiram
  { latitude: 13.0500, longitude: 80.0200 }, // Poonamallee West
  { latitude: 12.9800, longitude: 80.0500 }, // Kundrathur
  { latitude: 12.9200, longitude: 80.0700 }, // Tambaram West
  { latitude: 12.8700, longitude: 80.0700 }, // Vandalur South-West
  { latitude: 12.8300, longitude: 80.1000 }, // Southern Boundary West
  { latitude: 12.8300, longitude: 80.2200 }, // Kelambakkam / Siruseri border
  { latitude: 12.8300, longitude: 80.2600 }, // Muttukadu / Kovalam coast border
  { latitude: 12.9000, longitude: 80.2650 }, // Sholinganallur East Coast
  { latitude: 12.9900, longitude: 80.2750 }, // Thiruvanmiyur Coast
  { latitude: 13.0600, longitude: 80.2900 }, // Marina Beach Coast
  { latitude: 13.1200, longitude: 80.3050 }, // Royapuram / Kasimedu Coast
  { latitude: 13.1800, longitude: 80.3150 }, // Tiruvottiyur Coast
];

const EARTH_RADIUS_METERS = 6_371_008.8;
const SAFETY_MARGIN_METERS = 100;
const MINIMUM_VIABLE_RADIUS_METERS = 100;
const DEFAULT_NEARBY_RADIUS_METERS = 5000;
const HARD_MAX_NEARBY_RADIUS_METERS = 8000;

function toRadians(deg: number): number {
  return (deg * Math.PI) / 180;
}

export function haversineMeters(a: LatLng, b: LatLng): number {
  const dLat = toRadians(b.latitude - a.latitude);
  const dLon = toRadians(b.longitude - a.longitude);
  const lat1 = toRadians(a.latitude);
  const lat2 = toRadians(b.latitude);
  const sinHalfLat = Math.sin(dLat / 2);
  const sinHalfLon = Math.sin(dLon / 2);
  const h =
    sinHalfLat * sinHalfLat +
    Math.cos(lat1) * Math.cos(lat2) * sinHalfLon * sinHalfLon;
  const clamped = Math.min(1, Math.max(0, h));
  return 2 * EARTH_RADIUS_METERS * Math.asin(Math.sqrt(clamped));
}

export function containsCoordinateInChennaiPolygon(point: LatLng): boolean {
  if (
    !Number.isFinite(point.latitude) ||
    !Number.isFinite(point.longitude) ||
    point.latitude < CHENNAI_BOUNDING_BOX.minLat ||
    point.latitude > CHENNAI_BOUNDING_BOX.maxLat ||
    point.longitude < CHENNAI_BOUNDING_BOX.minLon ||
    point.longitude > CHENNAI_BOUNDING_BOX.maxLon
  ) {
    return false;
  }

  let inside = false;
  const count = CHENNAI_BOUNDARY_POLYGON.length;
  let j = count - 1;
  for (let i = 0; i < count; i++) {
    const pi = CHENNAI_BOUNDARY_POLYGON[i];
    const pj = CHENNAI_BOUNDARY_POLYGON[j];
    if ((pi.latitude > point.latitude) !== (pj.latitude > point.latitude)) {
      const intersectLon =
        ((pj.longitude - pi.longitude) * (point.latitude - pi.latitude)) /
          (pj.latitude - pi.latitude) +
        pi.longitude;
      if (point.longitude < intersectLon) {
        inside = !inside;
      }
    }
    j = i;
  }
  return inside;
}

/**
 * Minimizes geodesic Haversine distance from `anchor` to the canonical linear
 * `(latitude, longitude)` edge `(1 - t) * a + t * b` for `t in [0, 1]`.
 */
function geodesicDistanceToLinearSegmentMeters(
  anchor: LatLng,
  a: LatLng,
  b: LatLng,
): number {
  const phi = (t: number): number =>
    haversineMeters(anchor, {
      latitude: a.latitude + (b.latitude - a.latitude) * t,
      longitude: a.longitude + (b.longitude - a.longitude) * t,
    });

  let lo = 0;
  let hi = 1;
  const invPhi = (Math.sqrt(5) - 1) / 2;
  let x1 = hi - invPhi * (hi - lo);
  let x2 = lo + invPhi * (hi - lo);
  let f1 = phi(x1);
  let f2 = phi(x2);

  for (let iter = 0; iter < 42; iter++) {
    if (f1 < f2) {
      hi = x2;
      x2 = x1;
      f2 = f1;
      x1 = hi - invPhi * (hi - lo);
      f1 = phi(x1);
    } else {
      lo = x1;
      x1 = x2;
      f1 = f2;
      x2 = lo + invPhi * (hi - lo);
      f2 = phi(x2);
    }
  }

  return Math.min(phi(0), phi(1), phi((lo + hi) / 2));
}

function minimumBoundaryClearanceMeters(anchor: LatLng): number {
  const dSouth = haversineMeters(anchor, {
    latitude: CHENNAI_BOUNDING_BOX.minLat,
    longitude: anchor.longitude,
  });
  const dNorth = haversineMeters(anchor, {
    latitude: CHENNAI_BOUNDING_BOX.maxLat,
    longitude: anchor.longitude,
  });
  const latRad = toRadians(anchor.latitude);
  const dWest =
    EARTH_RADIUS_METERS *
    Math.abs(
      Math.asin(
        Math.cos(latRad) *
          Math.sin(toRadians(anchor.longitude - CHENNAI_BOUNDING_BOX.minLon)),
      ),
    );
  const dEast =
    EARTH_RADIUS_METERS *
    Math.abs(
      Math.asin(
        Math.cos(latRad) *
          Math.sin(toRadians(CHENNAI_BOUNDING_BOX.maxLon - anchor.longitude)),
      ),
    );

  let minDistance = Math.min(dSouth, dNorth, dWest, dEast);
  const count = CHENNAI_BOUNDARY_POLYGON.length;
  for (let i = 0; i < count; i++) {
    const a = CHENNAI_BOUNDARY_POLYGON[i];
    const b = CHENNAI_BOUNDARY_POLYGON[(i + 1) % count];
    const segDist = geodesicDistanceToLinearSegmentMeters(anchor, a, b);
    if (segDist < minDistance) {
      minDistance = segDist;
    }
  }
  return minDistance;
}

/**
 * Computes a conservative safe circle radius inside the canonical 17-edge
 * polygon and bounding edges without moving `anchor`.
 * Returns `null` if `anchor` is outside Chennai or `< 100 m` safe radius.
 */
export function computeSafeNearbyRadiusMeters(
  anchor: LatLng,
  requestedRadiusMeters: number = DEFAULT_NEARBY_RADIUS_METERS,
): number | null {
  if (!containsCoordinateInChennaiPolygon(anchor)) {
    return null;
  }

  const clearance = minimumBoundaryClearanceMeters(anchor);
  const available = Math.max(0, clearance - SAFETY_MARGIN_METERS);
  const capped = Math.floor(
    Math.min(
      Math.max(0, requestedRadiusMeters),
      HARD_MAX_NEARBY_RADIUS_METERS,
      available,
    ),
  );

  if (!Number.isFinite(capped) || capped < MINIMUM_VIABLE_RADIUS_METERS) {
    return null;
  }
  return capped;
}

interface AddressComponentLike {
  types?: string[];
  longText?: string;
  shortText?: string;
}

const EXCLUDED_EXTERNAL_TOWNS = [
  "mahabalipuram",
  "mamallapuram",
  "pondicherry",
  "puducherry",
  "sriperumbudur",
  "thiruporur",
  "kanchipuram",
  "vellore",
  "bengaluru",
  "bangalore",
  "hyderabad",
  "coimbatore",
  "madurai",
] as const;

/**
 * Non-coordinate administrative check (never runs point-in-polygon on Google
 * coordinates; preserves Chengalpattu/Tiruvallur/Kanchipuram CMA hubs like
 * Tambaram & Sholinganallur).
 */
export function isExcludedByAdministrativeMetadata(
  addressComponents: AddressComponentLike[] | undefined,
  formattedAddress: string | undefined,
): boolean {
  const components = addressComponents ?? [];
  for (const c of components) {
    const types = c.types ?? [];
    const shortLower = (c.shortText ?? "").trim().toLowerCase();
    const longLower = (c.longText ?? "").trim().toLowerCase();

    if (types.includes("country") && shortLower && shortLower !== "in") {
      return true;
    }
    if (
      types.includes("administrative_area_level_1") &&
      longLower &&
      longLower !== "tamil nadu"
    ) {
      return true;
    }
    if (
      (types.includes("locality") ||
        types.includes("sublocality") ||
        types.includes("postal_town")) &&
      EXCLUDED_EXTERNAL_TOWNS.some(
        (town) => longLower === town || shortLower === town,
      )
    ) {
      return true;
    }
  }

  const formattedLower = (formattedAddress ?? "").toLowerCase();
  if (
    EXCLUDED_EXTERNAL_TOWNS.some((town) => {
      const escaped = town.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      return new RegExp(`\\b${escaped}\\b`, "i").test(formattedLower);
    })
  ) {
    return true;
  }

  return false;
}
