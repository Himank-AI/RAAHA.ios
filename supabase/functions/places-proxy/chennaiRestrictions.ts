// Canonical 39-vertex Chennai Service Area geometry matching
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
  minLat: 12.65200,
  maxLat: 13.23360,
  minLon: 79.90500,
  maxLon: 80.33450,
} as const;

export const CHENNAI_BOUNDARY_POLYGON: ReadonlyArray<LatLng> = [
  { latitude: 13.23360, longitude: 80.33450 }, // E17: NE corner, just north of Kortallaiyar River mouth / Ennore Creek
  { latitude: 13.16409, longitude: 80.31326 }, // E16: coast off Thiruvottiyur
  { latitude: 13.14189, longitude: 80.30278 }, // E15: coast off Kasimedu / Cherian Nagar
  { latitude: 13.13425, longitude: 80.30159 }, // E14: coast, Chennai Port approaches
  { latitude: 13.13017, longitude: 80.30640 }, // E13: Chennai Port breakwater envelope
  { latitude: 13.12860, longitude: 80.30308 }, // E12: Chennai Port breakwater envelope
  { latitude: 13.11673, longitude: 80.30494 }, // E11: coast off Royapuram
  { latitude: 13.10216, longitude: 80.30087 }, // E10: coast off Chennai Harbour
  { latitude: 13.09798, longitude: 80.30636 }, // E9: Chennai Harbour east mole
  { latitude: 13.09107, longitude: 80.30330 }, // E8: coast off Parry's Corner / harbour
  { latitude: 13.08982, longitude: 80.29909 }, // E7: north end of Marina Beach
  { latitude: 13.05244, longitude: 80.28751 }, // E6: Marina Beach off Mattankuppam / Mylapore
  { latitude: 12.93619, longitude: 80.26242 }, // E5: coast off Neelankarai
  { latitude: 12.84224, longitude: 80.25124 }, // E4: ECR coast off Kanathur
  { latitude: 12.81155, longitude: 80.25097 }, // E3: ECR coast off Muttukaadu / Padur
  { latitude: 12.78362, longitude: 80.25815 }, // E2: Kovalam Point
  { latitude: 12.76189, longitude: 80.25157 }, // E1: SE corner, coast south of Kovalam
  { latitude: 12.76200, longitude: 80.21500 }, // S6: south edge, ~3 km south of Thaiyur / Kelambakkam
  { latitude: 12.75700, longitude: 80.18000 }, // S5: south edge, north of Thiruporur
  { latitude: 12.74499, longitude: 80.10984 }, // S4: ON Nellikuppam Road (MDR598)
  { latitude: 12.71700, longitude: 80.04000 }, // S3: south of Mahindra World City / Singaperumal Koil
  { latitude: 12.68681, longitude: 80.02426 }, // S2: ON Chengalpattu–Thiruporur Road (MDR581)
  { latitude: 12.65200, longitude: 79.99000 }, // S1: south of Chengalpattu town
  { latitude: 12.65822, longitude: 79.95930 }, // W7: ON Grand Southern Trunk Road NH32, SW of Chengalpattu
  { latitude: 12.71500, longitude: 79.93500 }, // W6: west edge, west of Paranur / Chengalpattu
  { latitude: 12.75701, longitude: 79.92369 }, // W5: ON Chengalpattu–Kancheepuram Hwy (NH132B) at Devanur
  { latitude: 12.80000, longitude: 79.91200 }, // W4: west edge, west of Senthamangalam
  { latitude: 12.84169, longitude: 79.90504 }, // W3: ON Oragadam–Walajabad Road (SH48), west of Oragadam industrial area
  { latitude: 12.90000, longitude: 79.90500 }, // W2: west edge, west of Palnellore
  { latitude: 12.93966, longitude: 79.91526 }, // W1: ON NH48, west of Sriperumbudur
  { latitude: 13.03500, longitude: 79.91500 }, // N9: NW corner, NW of Sriperumbudur
  { latitude: 13.07000, longitude: 79.95000 }, // N8: NW edge, north of NH48 near Papparambakkam
  { latitude: 13.10034, longitude: 79.97506 }, // N7: ON Cooum River
  { latitude: 13.14500, longitude: 80.01200 }, // N6: NW edge, west of Veppampattu / Thirunindravur
  { latitude: 13.15000, longitude: 80.08200 }, // N5: north edge, north of Avadi / Pattabiram
  { latitude: 13.17500, longitude: 80.14000 }, // N4: north edge, north of Ambattur–Red Hills
  { latitude: 13.18425, longitude: 80.19218 }, // N3: ON Grand Northern Trunk Road NH16 near Red Hills / Puzhal
  { latitude: 13.22000, longitude: 80.24500 }, // N2: north edge, north of Manali
  { latitude: 13.22622, longitude: 80.27287 }, // N1: ON Kortallaiyar River, Ennore Creek loop
];

const EARTH_RADIUS_METERS = 6_371_008.8;
const BOUNDARY_TOLERANCE_DEGREES = 1e-9;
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

function isPointOnLinearSegmentDeg(point: LatLng, a: LatLng, b: LatLng): boolean {
  const dLat = b.latitude - a.latitude;
  const dLon = b.longitude - a.longitude;
  const denom = dLat * dLat + dLon * dLon;
  let projLat = a.latitude;
  let projLon = a.longitude;
  if (denom > 0) {
    const rawT = ((point.latitude - a.latitude) * dLat + (point.longitude - a.longitude) * dLon) / denom;
    const t = Math.min(1, Math.max(0, rawT));
    projLat += t * dLat;
    projLon += t * dLon;
  }
  return Math.hypot(point.latitude - projLat, point.longitude - projLon) <= BOUNDARY_TOLERANCE_DEGREES;
}

export function containsCoordinateInChennaiPolygon(point: LatLng): boolean {
  if (
    !Number.isFinite(point.latitude) ||
    !Number.isFinite(point.longitude) ||
    point.latitude < CHENNAI_BOUNDING_BOX.minLat - BOUNDARY_TOLERANCE_DEGREES ||
    point.latitude > CHENNAI_BOUNDING_BOX.maxLat + BOUNDARY_TOLERANCE_DEGREES ||
    point.longitude < CHENNAI_BOUNDING_BOX.minLon - BOUNDARY_TOLERANCE_DEGREES ||
    point.longitude > CHENNAI_BOUNDING_BOX.maxLon + BOUNDARY_TOLERANCE_DEGREES
  ) {
    return false;
  }

  const count = CHENNAI_BOUNDARY_POLYGON.length;
  for (let i = 0; i < count; i++) {
    if (isPointOnLinearSegmentDeg(point, CHENNAI_BOUNDARY_POLYGON[i], CHENNAI_BOUNDARY_POLYGON[(i + 1) % count])) {
      return true;
    }
  }

  let inside = false;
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
 * Computes a conservative safe circle radius inside the canonical 39-edge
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
  "thiruporur",
  "thirukazhukundram",
  "vellore",
  "bengaluru",
  "bangalore",
  "hyderabad",
  "coimbatore",
  "madurai",
] as const;

const EXCLUDED_LOCALITY_ONLY_TOWNS = [
  "kanchipuram",
  "kancheepuram",
] as const;

const STRUCTURED_LOCALITY_COMPONENT_TYPES = new Set([
  "locality",
  "sublocality",
  "sublocality_level_1",
  "postal_town",
]);

/**
 * Non-coordinate administrative check (never runs point-in-polygon on Google
 * coordinates; preserves Chengalpattu/Tiruvallur/Kanchipuram CMA hubs like
 * Tambaram, Sholinganallur, Sriperumbudur, and Oragadam).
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
    if (types.some((t) => STRUCTURED_LOCALITY_COMPONENT_TYPES.has(t))) {
      const matchesExcluded =
        EXCLUDED_EXTERNAL_TOWNS.some(
          (town) => longLower === town || shortLower === town,
        ) ||
        EXCLUDED_LOCALITY_ONLY_TOWNS.some(
          (town) => longLower === town || shortLower === town,
        );
      if (matchesExcluded) {
        return true;
      }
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
