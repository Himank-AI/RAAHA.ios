import CoreLocation
import MapKit
import XCTest
@testable import Raaha

final class ChennaiBoundaryTests: XCTestCase {

    func testApprovedChennaiLocalities() {
        let serviceArea = ChennaiServiceArea.shared
        let chennaiLocalities: [(String, CLLocationCoordinate2D)] = [
            ("Marina Beach", CLLocationCoordinate2D(latitude: 13.0500, longitude: 80.2824)),
            ("Besant Nagar Beach", CLLocationCoordinate2D(latitude: 13.0001, longitude: 80.2667)),
            ("Kapaleeshwarar Temple (Mylapore)", CLLocationCoordinate2D(latitude: 13.0334, longitude: 80.2706)),
            ("San Thome Basilica", CLLocationCoordinate2D(latitude: 13.0336, longitude: 80.2783)),
            ("T. Nagar", CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341)),
            ("Adyar", CLLocationCoordinate2D(latitude: 13.0012, longitude: 80.2565)),
            ("Anna Nagar", CLLocationCoordinate2D(latitude: 13.0850, longitude: 80.2100)),
            ("Velachery", CLLocationCoordinate2D(latitude: 12.9759, longitude: 80.2212)),
            ("Guindy", CLLocationCoordinate2D(latitude: 13.0067, longitude: 80.2026)),
            ("Chennai Central", CLLocationCoordinate2D(latitude: 13.0827, longitude: 80.2785)),
            ("Chennai Airport (Meenambakkam)", CLLocationCoordinate2D(latitude: 12.9941, longitude: 80.1709)),
            ("Tambaram", CLLocationCoordinate2D(latitude: 12.9249, longitude: 80.1000)),
            ("Sholinganallur", CLLocationCoordinate2D(latitude: 12.9010, longitude: 80.2279)),
            ("Nungambakkam", CLLocationCoordinate2D(latitude: 13.0594, longitude: 80.2425)),
            ("Alwarpet", CLLocationCoordinate2D(latitude: 13.0339, longitude: 80.2530)),
            ("Sriperumbudur", CLLocationCoordinate2D(latitude: 12.96661, longitude: 79.94581)),
            ("SRM IST, Kattankulathur", CLLocationCoordinate2D(latitude: 12.82344, longitude: 80.04504)),
            ("Potheri", CLLocationCoordinate2D(latitude: 12.81833, longitude: 80.03842)),
            ("Guduvanchery", CLLocationCoordinate2D(latitude: 12.84395, longitude: 80.06068)),
            ("Maraimalai Nagar", CLLocationCoordinate2D(latitude: 12.79582, longitude: 80.02691)),
            ("Singaperumal Koil", CLLocationCoordinate2D(latitude: 12.76120, longitude: 80.00407)),
            ("Chengalpattu", CLLocationCoordinate2D(latitude: 12.68409, longitude: 79.98364)),
            ("Chengalpattu (southern corridor)", CLLocationCoordinate2D(latitude: 12.6819, longitude: 79.9888)),
            ("Perungalathur", CLLocationCoordinate2D(latitude: 12.90525, longitude: 80.08833)),
            ("Vandalur", CLLocationCoordinate2D(latitude: 12.89215, longitude: 80.08296))
        ]

        for (name, coord) in chennaiLocalities {
            XCTAssertTrue(serviceArea.validate(coordinate: coord), "Chennai locality '\(name)' must be accepted")
        }
    }

    func testCuratedApprovedLocalitiesInServiceArea() {
        let serviceArea = ChennaiServiceArea.shared
        for locality in serviceArea.approvedLocalities {
            XCTAssertTrue(serviceArea.validate(coordinate: locality.coordinate), "Curated locality '\(locality.name)' must be within boundary")
        }
    }

    func testOutsideServiceBoundaryRejection() {
        let serviceArea = ChennaiServiceArea.shared
        let outsideCoordinates: [(String, CLLocationCoordinate2D)] = [
            // CRITICAL REQUIREMENT: San Francisco must be rejected
            ("San Francisco, CA, USA", CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)),
            // CRITICAL REQUIREMENT: Mahabalipuram is explicitly excluded from Chennai service boundary
            ("Mahabalipuram / Mamallapuram", CLLocationCoordinate2D(latitude: 12.6269, longitude: 80.1927)),
            ("Mahabalipuram (OSM town center)", CLLocationCoordinate2D(latitude: 12.61960, longitude: 80.19365)),
            ("Thiruporur", CLLocationCoordinate2D(latitude: 12.72586, longitude: 80.18952)),
            ("Thirukazhukundram", CLLocationCoordinate2D(latitude: 12.60212, longitude: 80.05915)),
            // Major Indian cities outside Chennai
            ("Bangalore, Karnataka", CLLocationCoordinate2D(latitude: 12.9716, longitude: 77.5946)),
            ("New Delhi", CLLocationCoordinate2D(latitude: 28.6139, longitude: 77.2090)),
            ("Mumbai, Maharashtra", CLLocationCoordinate2D(latitude: 19.0760, longitude: 72.8777)),
            ("Hyderabad, Telangana", CLLocationCoordinate2D(latitude: 17.3850, longitude: 78.4867)),
            ("Kolkata, West Bengal", CLLocationCoordinate2D(latitude: 22.5726, longitude: 88.3639)),
            // Nearby Tamil Nadu towns outside Chennai
            ("Pondicherry / Puducherry", CLLocationCoordinate2D(latitude: 11.9416, longitude: 79.8083)),
            ("Kanchipuram", CLLocationCoordinate2D(latitude: 12.8342, longitude: 79.7036)),
            // International cities
            ("London, UK", CLLocationCoordinate2D(latitude: 51.5074, longitude: -0.1278)),
            ("New York, USA", CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)),
            ("Tokyo, Japan", CLLocationCoordinate2D(latitude: 35.6762, longitude: 139.6503)),
            ("Sydney, Australia", CLLocationCoordinate2D(latitude: -33.8688, longitude: 151.2093))
        ]

        for (name, coord) in outsideCoordinates {
            XCTAssertFalse(serviceArea.validate(coordinate: coord), "Outside location '\(name)' MUST be rejected")
        }
    }

    func testArchitecturalDecisionAndConfigVerification() {
        let serviceArea = ChennaiServiceArea.shared
        XCTAssertFalse(ChennaiServiceArea.isMahabalipuramIncluded, "Mahabalipuram must be explicitly excluded (isMahabalipuramIncluded == false)")
        XCTAssertEqual(serviceArea.serviceCity, "Chennai", "Service city must be Chennai")
        XCTAssertEqual(serviceArea.serviceState, "Tamil Nadu", "Service state must be Tamil Nadu")
        XCTAssertEqual(serviceArea.serviceCountry, "India", "Service country must be India")
        XCTAssertEqual(serviceArea.serviceCountryCode, "IN", "Service country code must be IN")
    }

    func testUserLocationAwareness() {
        let serviceArea = ChennaiServiceArea.shared
        let userInSF = CLLocation(latitude: 37.7749, longitude: -122.4194)
        let userInMahabalipuram = CLLocation(latitude: 12.6269, longitude: 80.1927)
        let userInMarina = CLLocation(latitude: 13.0500, longitude: 80.2824)
        let userInTNagar = CLLocation(latitude: 13.0418, longitude: 80.2341)

        XCTAssertFalse(serviceArea.isUserInChennai(location: userInSF), "User in SF is detected outside Chennai")
        XCTAssertFalse(serviceArea.isUserInChennai(location: userInMahabalipuram), "User in Mahabalipuram is detected outside Chennai")
        XCTAssertTrue(serviceArea.isUserInChennai(location: userInMarina), "User in Marina Beach is detected inside Chennai")
        XCTAssertTrue(serviceArea.isUserInChennai(location: userInTNagar), "User in T. Nagar is detected inside Chennai")
        XCTAssertFalse(serviceArea.isUserInChennai(location: nil), "Nil location is safely handled as false")
    }

    func testMapItemFiltering() {
        let serviceArea = ChennaiServiceArea.shared
        let sfMapItem = MKMapItem.raahaItem(
            coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            name: "Golden Gate Grill, San Francisco"
        )
        let chennaiMapItem = MKMapItem.raahaItem(
            coordinate: CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341),
            name: "Murugan Idli Shop, T. Nagar, Chennai"
        )

        XCTAssertFalse(serviceArea.validate(mapItem: sfMapItem), "San Francisco MapItem is rejected by mapItem validator")
        XCTAssertTrue(serviceArea.validate(mapItem: chennaiMapItem), "Chennai MapItem is accepted by mapItem validator")

        let filteredItems = serviceArea.filterMapItems([sfMapItem, chennaiMapItem])
        XCTAssertEqual(filteredItems.count, 1, "filterMapItems must filter out SF item")
        XCTAssertEqual(filteredItems.first?.name, "Murugan Idli Shop, T. Nagar, Chennai", "filterMapItems retains Chennai item")
    }

    func testExplorePlaceDomainModelAndCacheRevalidation() {
        let serviceArea = ChennaiServiceArea.shared
        let sfMapItem = MKMapItem.raahaItem(
            coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            name: "Golden Gate Grill, San Francisco"
        )
        let chennaiMapItem = MKMapItem.raahaItem(
            coordinate: CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341),
            name: "Murugan Idli Shop, T. Nagar, Chennai"
        )

        let chennaiPlace = ExplorePlace(mapItem: chennaiMapItem)
        let sfPlace = ExplorePlace(mapItem: sfMapItem)

        XCTAssertTrue(chennaiPlace.isValidChennaiLocation, "Chennai ExplorePlace isValidChennaiLocation must be true")
        XCTAssertFalse(sfPlace.isValidChennaiLocation, "San Francisco ExplorePlace isValidChennaiLocation must be false")

        let validatedPlaces = serviceArea.filterPlaces([chennaiPlace, sfPlace])
        XCTAssertEqual(validatedPlaces.count, 1, "filterPlaces must discard SF place")
        XCTAssertEqual(validatedPlaces.first?.name, "Murugan Idli Shop, T. Nagar, Chennai", "filterPlaces retains Chennai place")

        let revalidatedCache = serviceArea.revalidate(cachedPlaces: [chennaiPlace, sfPlace])
        XCTAssertEqual(revalidatedCache.count, 1, "revalidate(cachedPlaces:) must purge outside-area items from cache")
    }

    func testBoundingBoxEfficiency() {
        let serviceArea = ChennaiServiceArea.shared
        XCTAssertEqual(serviceArea.polygon.count, 39, "Approved service area must have 39 vertices")
        XCTAssertEqual(serviceArea.boundingBox.minLat, 12.65200, accuracy: 1e-9)
        XCTAssertEqual(serviceArea.boundingBox.maxLat, 13.23360, accuracy: 1e-9)
        XCTAssertEqual(serviceArea.boundingBox.minLon, 79.90500, accuracy: 1e-9)
        XCTAssertEqual(serviceArea.boundingBox.maxLon, 80.33450, accuracy: 1e-9)

        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0)), "Null island rejected")
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: -80, longitude: 80)), "Antarctica rejected")
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: 48.8566, longitude: 2.3522)), "Paris, France rejected")
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: .nan, longitude: 80.2)))
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: 13.0, longitude: .infinity)))
    }

    func testExploreMockPlacesRemainInsideServiceArea() {
        let serviceArea = ChennaiServiceArea.shared
        for place in ExploreMockData.allPlaces {
            XCTAssertTrue(
                serviceArea.validate(place: place),
                "Existing Explore mock place '\(place.name)' must stay inside service area"
            )
        }
    }

    func testDeterministicBoundaryInclusiveVerticesAndEdges() {
        let serviceArea = ChennaiServiceArea.shared
        let polygon = serviceArea.polygon
        XCTAssertEqual(polygon.count, 39)

        // All 39 vertices must be deterministically inside
        for (idx, vertex) in polygon.enumerated() {
            XCTAssertTrue(serviceArea.contains(coordinate: vertex), "Vertex \(idx) must be inside")
        }

        // 195 interpolated edge points (5 fractions across 39 edges) must all be inside
        let fractions: [Double] = [0.25, 0.3, 0.5, 0.7, 1.0 / 3.0]
        var testedEdgePoints = 0
        for i in 0..<polygon.count {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            for t in fractions {
                let point = CLLocationCoordinate2D(
                    latitude: a.latitude + (b.latitude - a.latitude) * t,
                    longitude: a.longitude + (b.longitude - a.longitude) * t
                )
                XCTAssertTrue(
                    serviceArea.contains(coordinate: point),
                    "Edge \(i) at t=\(t) must be boundary-inclusive"
                )
                testedEdgePoints += 1
            }

            // Test immediate 1e-11° inward vs 2e-9° outward normal offsets from edge midpoint
            let mid = CLLocationCoordinate2D(
                latitude: (a.latitude + b.latitude) * 0.5,
                longitude: (a.longitude + b.longitude) * 0.5
            )
            let dLat = b.latitude - a.latitude
            let dLon = b.longitude - a.longitude
            let len = hypot(dLat, dLon)
            let normalA = CLLocationCoordinate2D(latitude: -dLon / len, longitude: dLat / len)
            let probe = CLLocationCoordinate2D(
                latitude: mid.latitude + 1e-5 * normalA.latitude,
                longitude: mid.longitude + 1e-5 * normalA.longitude
            )
            let sign: Double = serviceArea.contains(coordinate: probe) ? 1.0 : -1.0
            let inwardPoint = CLLocationCoordinate2D(
                latitude: mid.latitude + sign * 1e-11 * normalA.latitude,
                longitude: mid.longitude + sign * 1e-11 * normalA.longitude
            )
            let outwardPoint = CLLocationCoordinate2D(
                latitude: mid.latitude - sign * 2e-9 * normalA.latitude,
                longitude: mid.longitude - sign * 2e-9 * normalA.longitude
            )
            XCTAssertTrue(serviceArea.contains(coordinate: inwardPoint), "1e-11 deg inward on edge \(i) must be inside")
            XCTAssertFalse(serviceArea.contains(coordinate: outwardPoint), "2e-9 deg outward on edge \(i) must be outside")
        }
        XCTAssertEqual(testedEdgePoints, 195)
    }

    func testBoundingBoxPaddingToleranceAtExtrema() {
        let serviceArea = ChennaiServiceArea.shared
        let maxLatVertex = CLLocationCoordinate2D(latitude: 13.23360, longitude: 80.33450) // E17 (maxLat, maxLon)
        let minLatVertex = CLLocationCoordinate2D(latitude: 12.65200, longitude: 79.99000) // S1 (minLat)
        let minLonVertex = CLLocationCoordinate2D(latitude: 12.90000, longitude: 79.90500) // W2 (minLon)

        // Points ~5e-10° outside the extrema must pass both the ±1e-9° padded BBox and segment tolerance
        XCTAssertTrue(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: maxLatVertex.latitude + 5e-10, longitude: maxLatVertex.longitude)))
        XCTAssertTrue(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: minLatVertex.latitude - 5e-10, longitude: minLatVertex.longitude)))
        XCTAssertTrue(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: minLonVertex.latitude, longitude: minLonVertex.longitude - 5e-10)))

        // Points ~2e-9° outside those extrema must be rejected
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: maxLatVertex.latitude + 2e-9, longitude: maxLatVertex.longitude)))
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: minLatVertex.latitude - 2e-9, longitude: minLatVertex.longitude)))
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: minLonVertex.latitude, longitude: minLonVertex.longitude - 2e-9)))

        // Diagonal offset (8e-10°, 8e-10°) lies inside the padded BBox but > 1e-9° (hypot ≈ 1.131e-9°) from E17
        XCTAssertFalse(serviceArea.contains(coordinate: CLLocationCoordinate2D(latitude: maxLatVertex.latitude + 8e-10, longitude: maxLatVertex.longitude + 8e-10)))
    }
}
