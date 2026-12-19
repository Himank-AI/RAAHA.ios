import Foundation
import CoreLocation
import MapKit

// MARK: - Chennai Locality Model

/// Represents a verified locality within the Chennai service area boundary.
public struct ChennaiLocality: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let coordinate: CLLocationCoordinate2D
    public let tagline: String
    public let symbol: String

    public init(id: String = UUID().uuidString, name: String, latitude: Double, longitude: Double, tagline: String, symbol: String) {
        self.id = id
        self.name = name
        self.coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        self.tagline = tagline
        self.symbol = symbol
    }

    public static func == (lhs: ChennaiLocality, rhs: ChennaiLocality) -> Bool {
        lhs.name == rhs.name &&
        abs(lhs.coordinate.latitude - rhs.coordinate.latitude) < 0.0001 &&
        abs(lhs.coordinate.longitude - rhs.coordinate.longitude) < 0.0001
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(coordinate.latitude.rounded())
        hasher.combine(coordinate.longitude.rounded())
    }
}

// MARK: - Chennai Service Area Boundary

/// Centralized geographic service boundary and validator for RAAHA.
///
/// CRITICAL PRODUCT RULE: RAAHA serves Chennai, Tamil Nadu, India exclusively.
/// Every place search, autocomplete suggestion, nearby result, restaurant, cafe,
/// featured destination, recommendation, and place detail must refer to a location
/// inside this configured Chennai service boundary.
///
/// Coordinate-based point-in-polygon validation is strictly enforced to prevent outside-city
/// results from leaking in even when queries name other cities (e.g. "San Francisco").
public struct ChennaiServiceArea: Sendable {

    public static let shared = ChennaiServiceArea()

    // Service identification
    public let serviceCity = "Chennai"
    public let serviceState = "Tamil Nadu"
    public let serviceCountry = "India"
    public let serviceCountryCode = "IN"

    /// ARCHITECTURAL DECISION ON MAHABALIPURAM:
    /// Mahabalipuram (Mamallapuram) is situated at (12.6269° N, 80.1927° E) in Chengalpattu
    /// district, ~56 km south of Chennai Central.
    /// Under RAAHA's STRICT CHENNAI-ONLY product rule, service is confined to the Chennai
    /// Metropolitan Area. Because Mahabalipuram is in a separate district well south of
    /// the approved southern boundary (12.83° N), it is EXPLICITLY EXCLUDED from RAAHA's
    /// service area. It must not appear in search results, featured carousels, or fallback data.
    public static let isMahabalipuramIncluded: Bool = false

    /// Chennai metropolitan center (Anna Salai / Central)
    public let defaultCenter = CLLocationCoordinate2D(latitude: 13.0827, longitude: 80.2707)

    /// Default search region centered on Chennai with appropriate span for discovery
    public var defaultRegion: MKCoordinateRegion {
        MKCoordinateRegion(
            center: defaultCenter,
            latitudinalMeters: 22_000,
            longitudinalMeters: 22_000
        )
    }

    /// Approved Chennai Service Area polygon boundary vertices (39 vertices, ordered clockwise).
    /// Encompasses GCC, CMA & southern/western transit corridors: Ennore Creek (N), Red Hills / Avadi (NW),
    /// Sriperumbudur / Oragadam (W), Singaperumal Koil / Chengalpattu (SW/S),
    /// Kovalam / Kelambakkam (SE), and the Bay of Bengal coastline (E).
    private static let chennaiBoundaryPolygon: [CLLocationCoordinate2D] = [
        CLLocationCoordinate2D(latitude: 13.23360, longitude: 80.33450), // E17: NE corner, just north of Kortallaiyar River mouth / Ennore Creek
        CLLocationCoordinate2D(latitude: 13.16409, longitude: 80.31326), // E16: coast off Thiruvottiyur
        CLLocationCoordinate2D(latitude: 13.14189, longitude: 80.30278), // E15: coast off Kasimedu / Cherian Nagar
        CLLocationCoordinate2D(latitude: 13.13425, longitude: 80.30159), // E14: coast, Chennai Port approaches
        CLLocationCoordinate2D(latitude: 13.13017, longitude: 80.30640), // E13: Chennai Port breakwater envelope
        CLLocationCoordinate2D(latitude: 13.12860, longitude: 80.30308), // E12: Chennai Port breakwater envelope
        CLLocationCoordinate2D(latitude: 13.11673, longitude: 80.30494), // E11: coast off Royapuram
        CLLocationCoordinate2D(latitude: 13.10216, longitude: 80.30087), // E10: coast off Chennai Harbour
        CLLocationCoordinate2D(latitude: 13.09798, longitude: 80.30636), // E9: Chennai Harbour east mole
        CLLocationCoordinate2D(latitude: 13.09107, longitude: 80.30330), // E8: coast off Parry's Corner / harbour
        CLLocationCoordinate2D(latitude: 13.08982, longitude: 80.29909), // E7: north end of Marina Beach
        CLLocationCoordinate2D(latitude: 13.05244, longitude: 80.28751), // E6: Marina Beach off Mattankuppam / Mylapore
        CLLocationCoordinate2D(latitude: 12.93619, longitude: 80.26242), // E5: coast off Neelankarai
        CLLocationCoordinate2D(latitude: 12.84224, longitude: 80.25124), // E4: ECR coast off Kanathur
        CLLocationCoordinate2D(latitude: 12.81155, longitude: 80.25097), // E3: ECR coast off Muttukaadu / Padur
        CLLocationCoordinate2D(latitude: 12.78362, longitude: 80.25815), // E2: Kovalam Point
        CLLocationCoordinate2D(latitude: 12.76189, longitude: 80.25157), // E1: SE corner, coast south of Kovalam
        CLLocationCoordinate2D(latitude: 12.76200, longitude: 80.21500), // S6: south edge, ~3 km south of Thaiyur / Kelambakkam
        CLLocationCoordinate2D(latitude: 12.75700, longitude: 80.18000), // S5: south edge, north of Thiruporur
        CLLocationCoordinate2D(latitude: 12.74499, longitude: 80.10984), // S4: ON Nellikuppam Road (MDR598)
        CLLocationCoordinate2D(latitude: 12.71700, longitude: 80.04000), // S3: south of Mahindra World City / Singaperumal Koil
        CLLocationCoordinate2D(latitude: 12.68681, longitude: 80.02426), // S2: ON Chengalpattu–Thiruporur Road (MDR581)
        CLLocationCoordinate2D(latitude: 12.65200, longitude: 79.99000), // S1: south of Chengalpattu town
        CLLocationCoordinate2D(latitude: 12.65822, longitude: 79.95930), // W7: ON Grand Southern Trunk Road NH32, SW of Chengalpattu
        CLLocationCoordinate2D(latitude: 12.71500, longitude: 79.93500), // W6: west edge, west of Paranur / Chengalpattu
        CLLocationCoordinate2D(latitude: 12.75701, longitude: 79.92369), // W5: ON Chengalpattu–Kancheepuram Hwy (NH132B) at Devanur
        CLLocationCoordinate2D(latitude: 12.80000, longitude: 79.91200), // W4: west edge, west of Senthamangalam
        CLLocationCoordinate2D(latitude: 12.84169, longitude: 79.90504), // W3: ON Oragadam–Walajabad Road (SH48), west of Oragadam industrial area
        CLLocationCoordinate2D(latitude: 12.90000, longitude: 79.90500), // W2: west edge, west of Palnellore
        CLLocationCoordinate2D(latitude: 12.93966, longitude: 79.91526), // W1: ON NH48, west of Sriperumbudur
        CLLocationCoordinate2D(latitude: 13.03500, longitude: 79.91500), // N9: NW corner, NW of Sriperumbudur
        CLLocationCoordinate2D(latitude: 13.07000, longitude: 79.95000), // N8: NW edge, north of NH48 near Papparambakkam
        CLLocationCoordinate2D(latitude: 13.10034, longitude: 79.97506), // N7: ON Cooum River
        CLLocationCoordinate2D(latitude: 13.14500, longitude: 80.01200), // N6: NW edge, west of Veppampattu / Thirunindravur
        CLLocationCoordinate2D(latitude: 13.15000, longitude: 80.08200), // N5: north edge, north of Avadi / Pattabiram
        CLLocationCoordinate2D(latitude: 13.17500, longitude: 80.14000), // N4: north edge, north of Ambattur–Red Hills
        CLLocationCoordinate2D(latitude: 13.18425, longitude: 80.19218), // N3: ON Grand Northern Trunk Road NH16 near Red Hills / Puzhal
        CLLocationCoordinate2D(latitude: 13.22000, longitude: 80.24500), // N2: north edge, north of Manali
        CLLocationCoordinate2D(latitude: 13.22622, longitude: 80.27287)  // N1: ON Kortallaiyar River, Ennore Creek loop
    ]

    public let polygon: [CLLocationCoordinate2D]

    /// Bounding box for O(1) early rejection before polygon ray-casting.
    public let boundingBox: (minLat: Double, maxLat: Double, minLon: Double, maxLon: Double)

    /// Curated verified Chennai localities inside the boundary.
    public let approvedLocalities: [ChennaiLocality]

    /// Curated Chennai-specific search suggestion queries for empty/prompt states.
    public let emptySearchSuggestions: [String] = [
        "Filter Coffee",
        "Chettinad Cuisine",
        "South Indian Tiffin",
        "Marina Beach",
        "Besant Nagar",
        "Mylapore Temples",
        "T. Nagar Shopping",
        "Anna Nagar Tower Park"
    ]

    public init() {
        let poly = Self.chennaiBoundaryPolygon
        self.polygon = poly

        var minLat = Double.infinity
        var maxLat = -Double.infinity
        var minLon = Double.infinity
        var maxLon = -Double.infinity

        for pt in poly {
            minLat = min(minLat, pt.latitude)
            maxLat = max(maxLat, pt.latitude)
            minLon = min(minLon, pt.longitude)
            maxLon = max(maxLon, pt.longitude)
        }

        self.boundingBox = (minLat, maxLat, minLon, maxLon)

        self.approvedLocalities = [
            ChennaiLocality(name: "T. Nagar", latitude: 13.0418, longitude: 80.2341, tagline: "Shopping & Dining Hub", symbol: "bag.fill"),
            ChennaiLocality(name: "Marina Beach", latitude: 13.0500, longitude: 80.2824, tagline: "World's 2nd Longest Beach", symbol: "water.waves"),
            ChennaiLocality(name: "Besant Nagar", latitude: 13.0001, longitude: 80.2667, tagline: "Elliot's Beach & Cafes", symbol: "cup.and.heat.waves"),
            ChennaiLocality(name: "Mylapore", latitude: 13.0334, longitude: 80.2706, tagline: "Kapaleeshwarar & Heritage", symbol: "building.columns.fill"),
            ChennaiLocality(name: "Adyar", latitude: 13.0012, longitude: 80.2565, tagline: "Theosophical & Bakeries", symbol: "tree.fill"),
            ChennaiLocality(name: "Anna Nagar", latitude: 13.0850, longitude: 80.2100, tagline: "Tower Park & Boutiques", symbol: "sparkles"),
            ChennaiLocality(name: "Velachery", latitude: 12.9759, longitude: 80.2212, tagline: "Phoenix Mall & Transit", symbol: "cart.fill"),
            ChennaiLocality(name: "San Thome", latitude: 13.0336, longitude: 80.2783, tagline: "Historic Basilica & Coast", symbol: "cross.fill"),
            ChennaiLocality(name: "Guindy", latitude: 13.0067, longitude: 80.2026, tagline: "National Park & Tech Hub", symbol: "leaf.fill"),
            ChennaiLocality(name: "Nungambakkam", latitude: 13.0594, longitude: 80.2425, tagline: "Culture & Fine Dining", symbol: "fork.knife")
        ]
    }

    // MARK: - Point-in-Polygon Geographic Validation

    private static let boundaryToleranceDegrees: Double = 1e-9

    /// Validates whether a given geographic coordinate falls inside or on the boundary of the Chennai service area.
    /// Uses padded bounding box pre-screening, deterministic segment-inclusion check (`<= 1e-9` deg),
    /// and even-odd ray-casting (Jordan curve theorem).
    public func contains(coordinate: CLLocationCoordinate2D) -> Bool {
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite else {
            return false
        }

        let eps = Self.boundaryToleranceDegrees
        // Fast bounding box check padded by ±1e-9 deg for uniform edge tolerance
        guard coordinate.latitude >= boundingBox.minLat - eps,
              coordinate.latitude <= boundingBox.maxLat + eps,
              coordinate.longitude >= boundingBox.minLon - eps,
              coordinate.longitude <= boundingBox.maxLon + eps else {
            return false
        }

        let count = polygon.count
        for i in 0..<count {
            if Self.isPoint(coordinate, onSegmentFrom: polygon[i], to: polygon[(i + 1) % count], toleranceDegrees: eps) {
                return true
            }
        }

        // Ray-casting algorithm: count ray intersections from point horizontally to the right (+longitude)
        var inside = false
        var j = count - 1

        for i in 0..<count {
            let pi = polygon[i]
            let pj = polygon[j]

            // Check if the horizontal ray at coordinate.latitude crosses the edge between pi and pj
            if (pi.latitude > coordinate.latitude) != (pj.latitude > coordinate.latitude) {
                let intersectLon = (pj.longitude - pi.longitude) * (coordinate.latitude - pi.latitude) / (pj.latitude - pi.latitude) + pi.longitude
                if coordinate.longitude < intersectLon {
                    inside.toggle()
                }
            }
            j = i
        }

        return inside
    }

    private static func isPoint(
        _ point: CLLocationCoordinate2D,
        onSegmentFrom a: CLLocationCoordinate2D,
        to b: CLLocationCoordinate2D,
        toleranceDegrees: Double
    ) -> Bool {
        let dLat = b.latitude - a.latitude
        let dLon = b.longitude - a.longitude
        let denom = dLat * dLat + dLon * dLon
        let projLat: Double
        let projLon: Double
        if denom > 0 {
            let rawT = ((point.latitude - a.latitude) * dLat + (point.longitude - a.longitude) * dLon) / denom
            let t = min(1.0, max(0.0, rawT))
            projLat = a.latitude + t * dLat
            projLon = a.longitude + t * dLon
        } else {
            projLat = a.latitude
            projLon = a.longitude
        }
        return hypot(point.latitude - projLat, point.longitude - projLon) <= toleranceDegrees
    }

    /// Primary validator method: returns true if coordinate is inside approved Chennai service boundary.
    public func validate(coordinate: CLLocationCoordinate2D) -> Bool {
        contains(coordinate: coordinate)
    }

    /// Validates an MKMapItem by its coordinate (modern location API on iOS 26+).
    public func validate(mapItem: MKMapItem) -> Bool {
        validate(coordinate: mapItem.raahaCoordinate)
    }

    /// Checks if a user's current location is inside Chennai.
    public func isUserInChennai(location: CLLocation?) -> Bool {
        guard let location else { return false }
        return contains(coordinate: location.coordinate)
    }

    /// Checks if a coordinate is inside Chennai.
    public func isUserInChennai(coordinate: CLLocationCoordinate2D) -> Bool {
        contains(coordinate: coordinate)
    }

    /// Filters an array of MKMapItems, discarding any whose coordinates lie outside the Chennai polygon.
    public func filterMapItems(_ items: [MKMapItem]) -> [MKMapItem] {
        items.filter { validate(mapItem: $0) }
    }

    /// Validates an ExplorePlace by its coordinate.
    func validate(place: ExplorePlace) -> Bool {
        validate(coordinate: place.coordinate)
    }

    /// Filters an array of ExplorePlaces, discarding any whose coordinates lie outside the Chennai polygon.
    func filterPlaces(_ places: [ExplorePlace]) -> [ExplorePlace] {
        places.filter { validate(place: $0) }
    }

    /// Re-validates cached places on read, ensuring only points inside the current boundary are served.
    func revalidate(cachedPlaces: [ExplorePlace]) -> [ExplorePlace] {
        filterPlaces(cachedPlaces)
    }

    // MARK: - First-Party Geodesic Safe Nearby Radius

    private static let earthRadiusMeters: Double = 6_371_008.8
    private static let radiusSafetyMarginMeters: Double = 100.0
    private static let minimumViableNearbyRadiusMeters: Double = 100.0
    private static let maximumNearbyRadiusMeters: Double = 8_000.0

    /// Spherical Haversine distance in meters between two WGS-84 coordinates.
    public static func haversineDistanceMeters(
        from a: CLLocationCoordinate2D,
        to b: CLLocationCoordinate2D
    ) -> CLLocationDistance {
        let dLat = (b.latitude - a.latitude) * .pi / 180.0
        let dLon = (b.longitude - a.longitude) * .pi / 180.0
        let lat1 = a.latitude * .pi / 180.0
        let lat2 = b.latitude * .pi / 180.0
        let sinHalfLat = sin(dLat / 2.0)
        let sinHalfLon = sin(dLon / 2.0)
        let h = sinHalfLat * sinHalfLat + cos(lat1) * cos(lat2) * sinHalfLon * sinHalfLon
        let clamped = min(1.0, max(0.0, h))
        return 2.0 * earthRadiusMeters * asin(sqrt(clamped))
    }

    /// Computes a conservative safe Nearby circle radius around a **first-party** anchor coordinate
    /// measured against the canonical 39 linear `(latitude, longitude)` edges used by `contains(coordinate:)`
    /// and the CMA bounding parallels/meridians, subtracting a `100 m` safety margin with zero minimum floor.
    ///
    /// - Returns: Clamped safe radius (`>= 100 m`), or `nil` if `anchor` is outside the polygon or
    ///   within `100 m` of any boundary edge (caller must skip the Nearby request without moving `anchor`).
    public func safeNearbyRadiusMeters(
        from anchor: CLLocationCoordinate2D,
        requestedRadius: CLLocationDistance = 5_000
    ) -> CLLocationDistance? {
        guard contains(coordinate: anchor) else {
            return nil
        }

        let dSouth = Self.haversineDistanceMeters(
            from: anchor,
            to: CLLocationCoordinate2D(latitude: boundingBox.minLat, longitude: anchor.longitude)
        )
        let dNorth = Self.haversineDistanceMeters(
            from: anchor,
            to: CLLocationCoordinate2D(latitude: boundingBox.maxLat, longitude: anchor.longitude)
        )
        let latRad = anchor.latitude * .pi / 180.0
        let dWest = Self.earthRadiusMeters * abs(asin(cos(latRad) * sin((anchor.longitude - boundingBox.minLon) * .pi / 180.0)))
        let dEast = Self.earthRadiusMeters * abs(asin(cos(latRad) * sin((boundingBox.maxLon - anchor.longitude) * .pi / 180.0)))

        var minClearance = min(dSouth, dNorth, dWest, dEast)
        let count = polygon.count
        for i in 0..<count {
            let a = polygon[i]
            let b = polygon[(i + 1) % count]
            let segDistance = Self.geodesicDistanceMeters(from: anchor, toLinearSegmentFrom: a, to: b)
            if segDistance < minClearance {
                minClearance = segDistance
            }
        }

        let available = max(0.0, minClearance - Self.radiusSafetyMarginMeters)
        let capped = floor(min(max(0.0, requestedRadius), Self.maximumNearbyRadiusMeters, available))
        guard capped.isFinite, capped >= Self.minimumViableNearbyRadiusMeters else {
            return nil
        }
        return capped
    }

    private static func geodesicDistanceMeters(
        from anchor: CLLocationCoordinate2D,
        toLinearSegmentFrom a: CLLocationCoordinate2D,
        to b: CLLocationCoordinate2D
    ) -> CLLocationDistance {
        func distance(at t: Double) -> Double {
            let point = CLLocationCoordinate2D(
                latitude: a.latitude + (b.latitude - a.latitude) * t,
                longitude: a.longitude + (b.longitude - a.longitude) * t
            )
            return haversineDistanceMeters(from: anchor, to: point)
        }

        var lo = 0.0
        var hi = 1.0
        let invPhi = (sqrt(5.0) - 1.0) / 2.0
        var x1 = hi - invPhi * (hi - lo)
        var x2 = lo + invPhi * (hi - lo)
        var f1 = distance(at: x1)
        var f2 = distance(at: x2)

        for _ in 0..<42 {
            if f1 < f2 {
                hi = x2
                x2 = x1
                f2 = f1
                x1 = hi - invPhi * (hi - lo)
                f1 = distance(at: x1)
            } else {
                lo = x1
                x1 = x2
                f1 = f2
                x2 = lo + invPhi * (hi - lo)
                f2 = distance(at: x2)
            }
        }

        return min(distance(at: 0.0), distance(at: 1.0), distance(at: (lo + hi) * 0.5))
    }
}
