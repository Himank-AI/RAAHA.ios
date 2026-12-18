import CoreLocation
import Foundation
import MapKit
import Observation

// MARK: - Journey place

/// A resolved origin or destination, the way Maps stores a chosen place:
/// a display name plus the coordinate that was fetched for it.
struct JourneyPlace: Equatable {
    var title: String
    var coordinate: CLLocationCoordinate2D?
    var isCurrentLocation: Bool

    static func == (lhs: JourneyPlace, rhs: JourneyPlace) -> Bool {
        lhs.title == rhs.title
            && lhs.isCurrentLocation == rhs.isCurrentLocation
            && lhs.coordinate?.latitude == rhs.coordinate?.latitude
            && lhs.coordinate?.longitude == rhs.coordinate?.longitude
    }

    static let unresolvedHere = JourneyPlace(
        title: "Current Location",
        coordinate: nil,
        isCurrentLocation: true
    )

    static let locating = JourneyPlace(
        title: "Locating…",
        coordinate: nil,
        isCurrentLocation: true
    )

    static let phoenixMall = JourneyPlace(
        title: "Phoenix Mall, Velachery",
        coordinate: nil,
        isCurrentLocation: false
    )

    init(title: String, coordinate: CLLocationCoordinate2D?, isCurrentLocation: Bool) {
        self.title = title
        self.coordinate = coordinate
        self.isCurrentLocation = isCurrentLocation
    }

    init(mapItem: MKMapItem, isCurrentLocation: Bool = false) {
        let neighborhood: String?
        if #available(iOS 26.0, *) {
            neighborhood = PlaceLookup.neighborhood(from: mapItem.address?.shortAddress ?? mapItem.raahaAddressLine)
        } else {
            neighborhood = mapItem.placemark.subLocality ?? mapItem.placemark.locality
        }
        // A chosen place keeps the name Maps shows in the field. GPS keeps the street and area.
        if isCurrentLocation {
            self.title = PlaceLookup.fieldTitle(name: mapItem.name, address: neighborhood)
        } else if let name = mapItem.name, !name.isEmpty {
            self.title = name
        } else {
            self.title = neighborhood ?? "Place"
        }
        self.coordinate = mapItem.raahaCoordinate
        self.isCurrentLocation = isCurrentLocation
    }
}

// MARK: - Place lookup

enum PlaceLookup {
    /// Reverse-geocodes a GPS fix into a short Maps-style label such as "Lattice Bridge Road, Adyar".
    static func reverseGeocode(_ location: CLLocation) async -> JourneyPlace {
        if #available(iOS 26.0, *) {
            if let request = MKReverseGeocodingRequest(location: location),
               let item = try? await request.mapItems.first {
                let street = item.name
                let area = neighborhood(from: item.address?.shortAddress ?? item.raahaAddressLine)
                let title = fieldTitle(name: street, address: area)
                return JourneyPlace(
                    title: title == "Current Location" ? "Current Location" : title,
                    coordinate: location.coordinate,
                    isCurrentLocation: true
                )
            }
        } else if let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
            let street = [placemark.subThoroughfare, placemark.thoroughfare]
                .compactMap { $0 }
                .joined(separator: " ")
            let name = street.isEmpty ? placemark.name : street
            let area = placemark.subLocality ?? placemark.locality
            return JourneyPlace(
                title: fieldTitle(name: name, address: area),
                coordinate: location.coordinate,
                isCurrentLocation: true
            )
        }

        return JourneyPlace(
            title: "Current Location",
            coordinate: location.coordinate,
            isCurrentLocation: true
        )
    }

    /// Resolves a typed place the way Apple Maps search does, then keeps only results inside Chennai.
    static func search(naturalLanguage query: String, near coordinate: CLLocationCoordinate2D?) async -> JourneyPlace? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let place = await searchOnce(trimmed) {
            return place
        }
        // Maps-style retry: pin the query to Chennai when a short fragment is ambiguous.
        if !trimmed.localizedCaseInsensitiveContains("chennai") {
            return await searchOnce("\(trimmed), Chennai, Tamil Nadu")
        }
        return nil
    }

    private static func searchOnce(_ query: String) async -> JourneyPlace? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if #available(iOS 18.0, *) {
            request.resultTypes = [.address, .pointOfInterest, .physicalFeature]
        } else {
            request.resultTypes = [.address, .pointOfInterest]
        }
        applyChennaiRegion(to: request)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }
        guard let item = response.mapItems.first(where: {
            ChennaiServiceArea.shared.contains(coordinate: $0.raahaCoordinate)
        }) else { return nil }
        return JourneyPlace(mapItem: item)
    }

    /// Turns an autocomplete row into a map item, matching the Maps tap-to-resolve flow.
    static func resolve(_ completion: MKLocalSearchCompletion) async -> JourneyPlace? {
        let request = MKLocalSearch.Request(completion: completion)
        applyChennaiRegion(to: request)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }
        guard let item = response.mapItems.first(where: {
            ChennaiServiceArea.shared.contains(coordinate: $0.raahaCoordinate)
        }) else { return nil }
        return JourneyPlace(mapItem: item)
    }

    /// Always search the full Chennai metro, the way Maps searches a city — never a 16 km GPS bubble.
    static func searchRegion(near coordinate: CLLocationCoordinate2D?) -> MKCoordinateRegion {
        _ = coordinate
        return ChennaiServiceArea.shared.defaultRegion
    }

    static func applyChennaiRegion(to request: MKLocalSearch.Request) {
        request.region = ChennaiServiceArea.shared.defaultRegion
        if #available(iOS 18.0, *) {
            request.regionPriority = .required
        }
    }

    static func applyChennaiRegion(to completer: MKLocalSearchCompleter) {
        completer.region = ChennaiServiceArea.shared.defaultRegion
        if #available(iOS 18.0, *) {
            completer.regionPriority = .required
        }
    }

    static func fieldTitle(name: String?, address: String?) -> String {
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let address = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if name.isEmpty { return address.isEmpty ? "Current Location" : address }
        if address.isEmpty { return name }
        if name.localizedCaseInsensitiveContains(address) || address.localizedCaseInsensitiveContains(name) {
            return name
        }
        return "\(name), \(address)"
    }

    /// Keeps the neighborhood from a short address and drops city, state, and country.
    static func neighborhood(from shortAddress: String?) -> String? {
        guard let shortAddress else { return nil }
        let ignored: Set<String> = ["chennai", "tamil nadu", "india", "in"]
        let parts = shortAddress
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !ignored.contains($0.lowercased()) }
        return parts.last
    }
}

// MARK: - Device GPS

/// One-shot GPS fix plus reverse geocode, matching the first "Your location" lookup in Maps.
@MainActor
@Observable
final class DeviceLocation: NSObject, CLLocationManagerDelegate {
    private let manager: CLLocationManager

    private(set) var authorization: CLAuthorizationStatus
    private(set) var coordinate: CLLocationCoordinate2D?
    private(set) var resolved: JourneyPlace?
    private(set) var isLocating = false
    private(set) var isDenied = false
    /// True when GPS is available but the fix is outside the Chennai service area.
    private(set) var isOutsideServiceArea = false

    override init() {
        let manager = CLLocationManager()
        self.manager = manager
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined:
            isLocating = true
            manager.requestWhenInUseAuthorization()
            stopIfStillWaiting()
        case .authorizedAlways, .authorizedWhenInUse:
            requestFix()
        case .denied, .restricted:
            isDenied = true
            isLocating = false
        default:
            break
        }
    }

    private func requestFix() {
        isDenied = false
        isLocating = true
        manager.requestLocation()
        stopIfStillWaiting()
    }

    /// A permission sheet or a missed GPS fix should not leave the field on "Locating…" forever.
    private func stopIfStillWaiting() {
        Task {
            try? await Task.sleep(for: .seconds(12))
            guard isLocating, resolved == nil else { return }
            isLocating = false
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            switch status {
            case .authorizedAlways, .authorizedWhenInUse:
                self.requestFix()
            case .denied, .restricted:
                self.isDenied = true
                self.isLocating = false
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            self.coordinate = location.coordinate
            if ChennaiServiceArea.shared.contains(coordinate: location.coordinate) {
                self.isOutsideServiceArea = false
                self.resolved = await PlaceLookup.reverseGeocode(location)
            } else {
                // Simulator default is often Cupertino. Never treat that as a Chennai origin.
                self.isOutsideServiceArea = true
                self.resolved = nil
            }
            self.isLocating = false
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isLocating = false
        }
    }
}

// MARK: - Autocomplete

/// Apple Maps-style autocomplete, biased to the user when they are in Chennai.
@MainActor
@Observable
final class ChennaiPlaceCompleter: NSObject, MKLocalSearchCompleterDelegate {
    private let completer = MKLocalSearchCompleter()

    var results: [MKLocalSearchCompletion] = []

    override init() {
        super.init()
        completer.delegate = self
        if #available(iOS 18.0, *) {
            completer.resultTypes = [.address, .pointOfInterest, .query, .physicalFeature]
        } else {
            completer.resultTypes = [.address, .pointOfInterest, .query]
        }
        PlaceLookup.applyChennaiRegion(to: completer)
    }

    func update(query: String, near coordinate: CLLocationCoordinate2D?) {
        _ = coordinate
        PlaceLookup.applyChennaiRegion(to: completer)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            results = []
            completer.queryFragment = ""
            return
        }
        completer.queryFragment = trimmed
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = completer.results.filter { ChennaiPlaceCompleter.isUseful($0) }
        Task { @MainActor in
            self.results = found
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.results = []
        }
    }

    /// Keeps Chennai / Tamil Nadu rows. Drops other countries, states, and cities.
    nonisolated static func isUseful(_ completion: MKLocalSearchCompletion) -> Bool {
        isUseful(title: completion.title, subtitle: completion.subtitle)
    }

    nonisolated static func isUseful(title: String, subtitle: String) -> Bool {
        let blob = "\(title) \(subtitle)".lowercased()
        if blob.contains("chennai") || blob.contains("tamil nadu") { return true }

        let elsewhere = [
            "mumbai", "delhi", "bengaluru", "bangalore", "hyderabad", "kolkata",
            "pune", "kochi", "san francisco", "new york", "london", "singapore",
            "cupertino", "california", "arizona", "phoenix, az",
            "thailand", "phetchabun", "phetchaburi",
            "united states", "usa", "united kingdom",
            "kerala", "karnataka", "andhra", "telangana", "maharashtra",
            "pondicherry", "puducherry", "kanchipuram", "chengalpattu",
            "mahabalipuram", "mamallapuram"
        ]
        if elsewhere.contains(where: { blob.contains($0) }) { return false }

        // A subtitle that names a country other than India is outside the service area.
        let country = subtitle.split(separator: ",").last?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        if !country.isEmpty, country != "india", country != "in" {
            return false
        }
        return true
    }
}
