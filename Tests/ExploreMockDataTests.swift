import CoreLocation
import MapKit
import XCTest
@testable import Raaha

final class ExploreMockDataTests: XCTestCase {

    func testStaticChennaiMockDataCompleteness() {
        XCTAssertFalse(ExploreMockData.allPlaces.isEmpty, "ExploreMockData contains static places")
        XCTAssertGreaterThanOrEqual(ExploreMockData.allPlaces.count, 15, "ExploreMockData has rich collection of places (count: \(ExploreMockData.allPlaces.count))")
        XCTAssertGreaterThanOrEqual(ExploreMockData.featuredPlaces.count, 4, "ExploreMockData contains featured destinations")
        XCTAssertFalse(ExploreMockData.nearbySpots.isEmpty, "ExploreMockData contains nearby spots")
        XCTAssertFalse(ExploreMockData.restaurants.isEmpty, "ExploreMockData contains restaurants and cafes")
    }

    func testStrictChennaiBoundaryValidation() {
        for place in ExploreMockData.allPlaces {
            let isValid = ChennaiServiceArea.shared.validate(place: place)
            XCTAssertTrue(isValid, "Place '\(place.name)' at (\(place.coordinate.latitude), \(place.coordinate.longitude)) must be inside Chennai boundary")
        }
    }

    func testCategoryFiltering() {
        let restaurants = ExploreMockData.filter(filter: .restaurants)
        XCTAssertFalse(restaurants.isEmpty, "Restaurant filter returns places")
        XCTAssertTrue(restaurants.allSatisfy { $0.category == .restaurant }, "Restaurant filter returns only restaurants")

        let cafes = ExploreMockData.filter(filter: .cafes)
        XCTAssertFalse(cafes.isEmpty, "Cafe filter returns places")
        XCTAssertTrue(cafes.allSatisfy { $0.category == .cafe }, "Cafe filter returns only cafes")

        let beaches = ExploreMockData.filter(filter: .beaches)
        XCTAssertFalse(beaches.isEmpty, "Beach filter returns places")
        XCTAssertTrue(beaches.allSatisfy { $0.category == .beach }, "Beach filter returns only beaches")

        let parks = ExploreMockData.filter(filter: .parks)
        XCTAssertFalse(parks.isEmpty, "Park filter returns places")
        XCTAssertTrue(parks.allSatisfy { $0.category == .park }, "Park filter returns only parks")

        let touristSpots = ExploreMockData.filter(filter: .touristSpots)
        XCTAssertFalse(touristSpots.isEmpty, "Tourist Spots filter returns places")
        XCTAssertTrue(touristSpots.allSatisfy { $0.category == .landmark || $0.category == .attraction }, "Tourist Spots filter returns only landmarks and attractions")

        let shopping = ExploreMockData.filter(filter: .shopping)
        XCTAssertFalse(shopping.isEmpty, "Shopping filter returns places")
        XCTAssertTrue(shopping.allSatisfy { $0.category == .shopping }, "Shopping filter returns only shopping")

        let combined = ExploreMockData.filter(query: "idli", filter: .restaurants)
        XCTAssertTrue(combined.contains { $0.name.contains("Murugan Idli") }, "Search + restaurant filter returns Murugan Idli Shop")
    }

    func testLocalityFiltering() {
        let mylaporePlaces = ExploreMockData.filter(locality: "Mylapore")
        XCTAssertFalse(mylaporePlaces.isEmpty, "Mylapore filter returns places")
        XCTAssertTrue(mylaporePlaces.contains { $0.name.contains("Kapaleeshwarar") }, "Mylapore contains Kapaleeshwarar Temple")

        let tnagarPlaces = ExploreMockData.filter(locality: "T. Nagar")
        XCTAssertFalse(tnagarPlaces.isEmpty, "T. Nagar filter returns places")
        XCTAssertTrue(tnagarPlaces.contains { $0.name.contains("Murugan Idli") }, "T. Nagar contains Murugan Idli Shop")
    }

    func testSearchQueryFiltering() {
        let idliSearch = ExploreMockData.filter(query: "idli")
        XCTAssertTrue(idliSearch.contains { $0.name.contains("Murugan Idli") }, "Searching 'idli' returns Murugan Idli Shop")

        let beachSearch = ExploreMockData.filter(query: "beach")
        XCTAssertTrue(beachSearch.contains { $0.name == "Marina Beach" }, "Searching 'beach' returns Marina Beach")
        XCTAssertTrue(beachSearch.contains { $0.name == "Besant Nagar Beach" }, "Searching 'beach' returns Besant Nagar Beach")

        let coffeeSearch = ExploreMockData.filter(query: "coffee")
        XCTAssertFalse(coffeeSearch.isEmpty, "Searching 'coffee' returns cafes/restaurants")
    }

    func testAutocompleteSuggestions() {
        let suggestions = ExploreMockData.searchSuggestions(for: "mar")
        XCTAssertTrue(suggestions.contains("Marina Beach"), "Suggests 'Marina Beach' for 'mar'")

        let idliSuggestions = ExploreMockData.searchSuggestions(for: "idli")
        XCTAssertFalse(idliSuggestions.isEmpty, "Generates suggestions for 'idli'")
    }

    func testPlaceDetailsRatingsAndDistances() {
        let marina = ExploreMockData.marinaBeach
        XCTAssertNotNil(marina.distanceText, "Marina Beach has distance text ('\(marina.distanceText ?? "")')")
        XCTAssertEqual(marina.ratingText, "4.6", "Marina Beach has rating 4.6")
        XCTAssertEqual(marina.localAssetImageName, "place_marina_beach", "Marina Beach has bundled image asset 'place_marina_beach'")
        XCTAssertNotNil(marina.openingStatus, "Marina Beach has opening status")
    }
}
