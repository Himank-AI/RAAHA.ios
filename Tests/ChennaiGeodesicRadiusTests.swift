import CoreLocation
import XCTest
@testable import Raaha

final class ChennaiGeodesicRadiusTests: XCTestCase {

    private let earthRadiusMeters = 6_371_008.8

    /// Computes spherical destination coordinate at `(bearingRadians, distanceMeters)`
    /// from `origin` to densely verify that all perimeter points of a computed Nearby
    /// circle stay inside the canonical linear-edge polygon in `ChennaiServiceArea.shared`.
    private func destinationCoordinate(
        from origin: CLLocationCoordinate2D,
        bearingRadians: Double,
        distanceMeters: Double
    ) -> CLLocationCoordinate2D {
        let angularDistance = distanceMeters / earthRadiusMeters
        let lat1 = origin.latitude * .pi / 180.0
        let lon1 = origin.longitude * .pi / 180.0

        let sinLat2 = sin(lat1) * cos(angularDistance) + cos(lat1) * sin(angularDistance) * cos(bearingRadians)
        let lat2 = asin(min(1.0, max(-1.0, sinLat2)))
        let y = sin(bearingRadians) * sin(angularDistance) * cos(lat1)
        let x = cos(angularDistance) - sin(lat1) * sin(lat2)
        let lon2 = lon1 + atan2(y, x)

        return CLLocationCoordinate2D(
            latitude: lat2 * 180.0 / .pi,
            longitude: lon2 * 180.0 / .pi
        )
    }

    private func assertCirclePerimeterStrictlyInsideCanonicalPolygon(
        center: CLLocationCoordinate2D,
        radius: CLLocationDistance,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let sampleCount = 360
        for step in 0..<sampleCount {
            let bearing = (Double(step) / Double(sampleCount)) * (2.0 * .pi)
            let perimeterPoint = destinationCoordinate(
                from: center,
                bearingRadians: bearing,
                distanceMeters: radius
            )
            XCTAssertTrue(
                ChennaiServiceArea.shared.contains(coordinate: perimeterPoint),
                "Perimeter point at \(Int(bearing * 180.0 / .pi))° (\(perimeterPoint.latitude), \(perimeterPoint.longitude)) fell outside canonical polygon",
                file: file,
                line: line
            )
        }
    }

    func testInteriorChennaiAnchorsKeepFullRequestedRadiusAndStayInsidePolygon() {
        let serviceArea = ChennaiServiceArea.shared
        let deepInteriorAnchors: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341), // T. Nagar (~5.6 km inland)
            CLLocationCoordinate2D(latitude: 13.0850, longitude: 80.2100), // Anna Nagar (~7 km inland)
            CLLocationCoordinate2D(latitude: 13.0067, longitude: 80.2026), // Guindy
        ]

        for anchor in deepInteriorAnchors {
            let radius = serviceArea.safeNearbyRadiusMeters(from: anchor, requestedRadius: 5_000)
            XCTAssertNotNil(radius)
            if let radius {
                XCTAssertEqual(radius, 5_000, accuracy: 1.0)
                assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: anchor, radius: radius)
            }
        }

        // Chennai Central defaultCenter (~2.63 km west of the eastern coastline edge)
        let defaultRadius = serviceArea.safeNearbyRadiusMeters(from: serviceArea.defaultCenter, requestedRadius: 5_000)
        XCTAssertNotNil(defaultRadius)
        if let defaultRadius {
            XCTAssertGreaterThan(defaultRadius, 2_000)
            XCTAssertLessThanOrEqual(defaultRadius, 3_000)
            assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: serviceArea.defaultCenter, radius: defaultRadius)
        }
    }

    func testEdgeAnchorsClampSafelyBelowEdgeClearanceAndStayInsidePolygon() {
        let serviceArea = ChennaiServiceArea.shared

        // Sholinganallur near SE boundary + Marina Beach near eastern coastline
        let edgeLocalities: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 12.9010, longitude: 80.2279),
            CLLocationCoordinate2D(latitude: 13.0500, longitude: 80.2824),
        ]

        for anchor in edgeLocalities {
            let radius = serviceArea.safeNearbyRadiusMeters(from: anchor, requestedRadius: 5_000)
            XCTAssertNotNil(radius)
            if let radius {
                XCTAssertGreaterThanOrEqual(radius, 100)
                XCTAssertLessThan(radius, 5_000)
                assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: anchor, radius: radius)
            }
        }

        // Anchor ~205 m north of southern latitude boundary (12.8300° N): safely above 100 m margin
        // (~205.5 m minus 100 m margin -> ~105.5 m)
        let boundaryThresholdAnchor = CLLocationCoordinate2D(latitude: 12.83185, longitude: 80.1600)
        XCTAssertTrue(serviceArea.contains(coordinate: boundaryThresholdAnchor))
        let boundaryRadius = serviceArea.safeNearbyRadiusMeters(from: boundaryThresholdAnchor, requestedRadius: 5_000)
        XCTAssertNotNil(boundaryRadius)
        if let boundaryRadius {
            XCTAssertGreaterThanOrEqual(boundaryRadius, 100)
            XCTAssertLessThan(boundaryRadius, 120)
            assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: boundaryThresholdAnchor, radius: boundaryRadius)
        }

        // Anchor ~250 m north of southern latitude boundary (12.8300° N)
        let nearSouthernEdge = CLLocationCoordinate2D(latitude: 12.83225, longitude: 80.1600)
        let southernRadius = serviceArea.safeNearbyRadiusMeters(from: nearSouthernEdge, requestedRadius: 5_000)
        XCTAssertNotNil(southernRadius)
        if let southernRadius {
            XCTAssertGreaterThanOrEqual(southernRadius, 100)
            XCTAssertLessThanOrEqual(southernRadius, 160)
            assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: nearSouthernEdge, radius: southernRadius)
        }
    }

    func testAcuteVertexAnchorsClampSafelyAndKeepEntireCircleInsidePolygon() {
        let serviceArea = ChennaiServiceArea.shared

        // Anchors tucked inside acute polygon vertices:
        // - Kundrathur vertex (12.9800, 80.0500)
        // - Vandalur SW vertex (12.8700, 80.0700)
        // - Ennore N coast vertex (13.2600, 80.3350)
        let nearVertexAnchors: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 12.9830, longitude: 80.0540),
            CLLocationCoordinate2D(latitude: 12.8725, longitude: 80.0740),
            CLLocationCoordinate2D(latitude: 13.2570, longitude: 80.3150),
        ]

        for anchor in nearVertexAnchors {
            XCTAssertTrue(serviceArea.contains(coordinate: anchor))
            let radius = serviceArea.safeNearbyRadiusMeters(from: anchor, requestedRadius: 5_000)
            XCTAssertNotNil(radius)
            if let radius {
                XCTAssertGreaterThanOrEqual(radius, 100)
                XCTAssertLessThan(radius, 1_000)
                assertCirclePerimeterStrictlyInsideCanonicalPolygon(center: anchor, radius: radius)
            }
        }
    }

    func testAnchorsWithin100MetersOfEdgeReturnNilWithoutCenterRelocation() {
        let serviceArea = ChennaiServiceArea.shared
        // ~44 m north of southern edge 12.8300° N (inside polygon, below 100 m margin)
        let tooCloseToEdge = CLLocationCoordinate2D(latitude: 12.8304, longitude: 80.1600)
        XCTAssertTrue(serviceArea.contains(coordinate: tooCloseToEdge))
        XCTAssertNil(serviceArea.safeNearbyRadiusMeters(from: tooCloseToEdge, requestedRadius: 5_000))

        // ~35 m inside diagonal Kundrathur-Tambaram edge near (12.9800, 80.0500)
        let tooCloseToVertex = CLLocationCoordinate2D(latitude: 12.9804, longitude: 80.0505)
        XCTAssertTrue(serviceArea.contains(coordinate: tooCloseToVertex))
        XCTAssertNil(serviceArea.safeNearbyRadiusMeters(from: tooCloseToVertex, requestedRadius: 5_000))
    }

    func testOutsidePolygonAnchorsReturnNil() {
        let serviceArea = ChennaiServiceArea.shared
        let mahabalipuram = CLLocationCoordinate2D(latitude: 12.6269, longitude: 80.1927)
        let sanFrancisco = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)

        XCTAssertNil(serviceArea.safeNearbyRadiusMeters(from: mahabalipuram))
        XCTAssertNil(serviceArea.safeNearbyRadiusMeters(from: sanFrancisco))
    }
}
