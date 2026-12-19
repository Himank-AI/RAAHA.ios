import CoreLocation
import Foundation

// MARK: - Proxy Request DTO

struct PlacesProxyRequestDTO: Encodable, Sendable {
    struct CoordinateDTO: Encodable, Sendable {
        let latitude: Double
        let longitude: Double
    }

    let action: String
    let center: CoordinateDTO?
    let radiusMeters: Double?
    let filter: String?
    let placeId: String?
    let detailsToken: String?
    let photoName: String?
    let photoToken: String?
    let maxWidthPx: Int?

    static func nearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) -> PlacesProxyRequestDTO {
        PlacesProxyRequestDTO(
            action: "nearby",
            center: CoordinateDTO(latitude: center.latitude, longitude: center.longitude),
            radiusMeters: radiusMeters,
            filter: filter.rawValue,
            placeId: nil,
            detailsToken: nil,
            photoName: nil,
            photoToken: nil,
            maxWidthPx: nil
        )
    }

    static func details(placeId: String, detailsToken: String? = nil) -> PlacesProxyRequestDTO {
        PlacesProxyRequestDTO(
            action: "details",
            center: nil,
            radiusMeters: nil,
            filter: nil,
            placeId: placeId,
            detailsToken: detailsToken,
            photoName: nil,
            photoToken: nil,
            maxWidthPx: nil
        )
    }

    static func photo(photoName: String, maxWidthPx: Int, photoToken: String? = nil) -> PlacesProxyRequestDTO {
        PlacesProxyRequestDTO(
            action: "photo",
            center: nil,
            radiusMeters: nil,
            filter: nil,
            placeId: nil,
            detailsToken: nil,
            photoName: photoName,
            photoToken: photoToken,
            maxWidthPx: maxWidthPx
        )
    }
}

// MARK: - Proxy Error Envelope

struct PlacesProxyErrorEnvelopeDTO: Decodable, Sendable {
    struct Detail: Decodable, Sendable {
        let code: String
        let message: String
    }

    let error: Detail
}

// MARK: - Proxy Place Response DTOs

struct PlaceAuthorAttributionDTO: Decodable, Sendable {
    let displayName: String
    let uri: String?
}

struct PlacePhotoDTO: Decodable, Sendable {
    let name: String
    let photoToken: String?
    let googleMapsUri: String?
    let flagContentUri: String?
    let authorAttributions: [PlaceAuthorAttributionDTO]?

    init(
        name: String,
        photoToken: String? = nil,
        googleMapsUri: String? = nil,
        flagContentUri: String? = nil,
        authorAttributions: [PlaceAuthorAttributionDTO]? = nil
    ) {
        self.name = name
        self.photoToken = photoToken
        self.googleMapsUri = googleMapsUri
        self.flagContentUri = flagContentUri
        self.authorAttributions = authorAttributions
    }
}

struct PlaceDTO: Decodable, Sendable {
    let id: String
    let name: String
    let primaryType: String?
    let types: [String]?
    let address: String?
    let locality: String?
    let latitude: Double
    let longitude: Double
    let businessStatus: String?
    let googleMapsUri: String?
    let detailsToken: String?
    let rating: Double?
    let reviewCount: Int?
    let openNow: Bool?
    let weekdayHours: [String]?
    let phoneNumber: String?
    let websiteUrl: String?
    let photo: PlacePhotoDTO?

    init(
        id: String,
        name: String,
        primaryType: String? = nil,
        types: [String]? = nil,
        address: String? = nil,
        locality: String? = nil,
        latitude: Double,
        longitude: Double,
        businessStatus: String? = nil,
        googleMapsUri: String? = nil,
        detailsToken: String? = nil,
        rating: Double? = nil,
        reviewCount: Int? = nil,
        openNow: Bool? = nil,
        weekdayHours: [String]? = nil,
        phoneNumber: String? = nil,
        websiteUrl: String? = nil,
        photo: PlacePhotoDTO? = nil
    ) {
        self.id = id
        self.name = name
        self.primaryType = primaryType
        self.types = types
        self.address = address
        self.locality = locality
        self.latitude = latitude
        self.longitude = longitude
        self.businessStatus = businessStatus
        self.googleMapsUri = googleMapsUri
        self.detailsToken = detailsToken
        self.rating = rating
        self.reviewCount = reviewCount
        self.openNow = openNow
        self.weekdayHours = weekdayHours
        self.phoneNumber = phoneNumber
        self.websiteUrl = websiteUrl
        self.photo = photo
    }
}

struct PlacesNearbyResponseDTO: Decodable, Sendable {
    let places: [PlaceDTO]
    let nextPageToken: String?
}

struct PlaceDetailsResponseDTO: Decodable, Sendable {
    let place: PlaceDTO
}

// MARK: - Validation & Domain Mapping

enum GooglePlacesMapper {
    private static let excludedTownTokens: [String] = [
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
    ]

    /// External towns matched strictly on structured `dto.locality`, never against
    /// `dto.address`, so district mentions (e.g. Kanchipuram District in Sriperumbudur/Oragadam)
    /// do not exclude valid service-area results.
    private static let excludedLocalityOnlyTokens: [String] = [
        "kanchipuram",
        "kancheepuram",
    ]

    /// Strict resource-name validation matching Google Places API (New):
    /// `places/{placeId}/photos/{photoId}`.
    static func isValidPhotoResourceName(_ raw: String) -> Bool {
        let pattern = #"^places\/[A-Za-z0-9_-]{10,200}\/photos\/[A-Za-z0-9_-]{10,500}$"#
        return raw.range(of: pattern, options: .regularExpression) != nil
    }

    static func isValidPlaceID(_ raw: String) -> Bool {
        let pattern = #"^[A-Za-z0-9_-]{10,200}$"#
        return raw.range(of: pattern, options: .regularExpression) != nil
    }

    /// Non-coordinate administrative defense-in-depth (never runs point-in-polygon
    /// on Google coordinates and preserves CMA hubs across Chengalpattu/Tiruvallur/Kanchipuram).
    static func isExcludedByAdministrativeText(_ dto: PlaceDTO) -> Bool {
        let localityLower = (dto.locality ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let addressLower = (dto.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if excludedLocalityOnlyTokens.contains(localityLower) {
            return true
        }

        for town in excludedTownTokens {
            if localityLower == town {
                return true
            }
            let escaped = NSRegularExpression.escapedPattern(for: town)
            if addressLower.range(of: "\\b\(escaped)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                return true
            }
        }
        return false
    }

    static func mapToExplorePlace(
        _ dto: PlaceDTO,
        distanceOrigin: CLLocationCoordinate2D? = nil
    ) -> ExplorePlace? {
        guard !isExcludedByAdministrativeText(dto),
              dto.latitude.isFinite,
              dto.longitude.isFinite else {
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: dto.latitude, longitude: dto.longitude)
        let computedDistance: CLLocationDistance? = distanceOrigin.map { origin in
            ChennaiServiceArea.haversineDistanceMeters(from: origin, to: coordinate)
        }

        let category = mapCategory(primaryType: dto.primaryType, types: dto.types ?? [])
        let mappedStatus = dto.businessStatus.flatMap { BusinessStatus(rawValue: $0) }
        let openingStatus: String? = {
            if let openNow = dto.openNow {
                return openNow ? "Open now" : "Closed now"
            }
            switch mappedStatus {
            case .closedTemporarily: return "Temporarily closed"
            case .closedPermanently: return "Permanently closed"
            case .operational, .none: return nil
            }
        }()

        let validPhotoRef = dto.photo.flatMap { isValidPhotoResourceName($0.name) ? $0.name : nil }
        let attribution: PlacePhotoAttribution? = dto.photo.flatMap { photo in
            guard validPhotoRef != nil else { return nil }
            let primaryAuthor = photo.authorAttributions?.first
            let displayName = primaryAuthor?.displayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let authorURL = primaryAuthor?.uri.flatMap(URL.init(string:))
            let mapsPhotoURL = photo.googleMapsUri.flatMap(URL.init(string:))
            let flagURL = photo.flagContentUri.flatMap(URL.init(string:))
            guard !displayName.isEmpty || mapsPhotoURL != nil || flagURL != nil else {
                return nil
            }
            return PlacePhotoAttribution(
                displayName: displayName,
                authorURL: authorURL,
                googleMapsPhotoURL: mapsPhotoURL,
                flagContentURL: flagURL
            )
        }

        let readableTags = (dto.types ?? [])
            .filter { !$0.isEmpty && $0 != "point_of_interest" && $0 != "establishment" }
            .prefix(6)
            .map { $0.replacingOccurrences(of: "_", with: " ").capitalized }

        return ExplorePlace(
            id: dto.id,
            name: dto.name,
            category: category,
            address: dto.address ?? "",
            locality: dto.locality ?? "Chennai",
            phoneNumber: dto.phoneNumber,
            website: dto.websiteUrl.flatMap(URL.init(string:)),
            distance: computedDistance,
            rating: dto.rating,
            reviewCount: dto.reviewCount,
            openingStatus: openingStatus,
            openNowFlag: dto.openNow,
            businessStatus: mappedStatus,
            weekdayHours: dto.weekdayHours ?? [],
            coordinate: coordinate,
            localAssetImageName: nil,
            photoURL: nil,
            photoReference: validPhotoRef,
            tags: readableTags,
            source: .googlePlaces,
            googleMapsURL: dto.googleMapsUri.flatMap(URL.init(string:)),
            photoAttribution: attribution,
            detailsToken: dto.detailsToken,
            photoToken: validPhotoRef != nil ? dto.photo?.photoToken : nil
        )
    }

    static func mapCategory(primaryType: String?, types: [String]) -> PlaceCategory {
        let all = ([primaryType].compactMap { $0 } + types).map { $0.lowercased() }
        if all.contains(where: { $0.contains("cafe") || $0.contains("coffee") || $0 == "bakery" }) {
            return .cafe
        }
        if all.contains(where: { $0.contains("restaurant") || $0 == "meal_takeaway" || $0 == "food" }) {
            return .restaurant
        }
        if all.contains(where: { $0.contains("beach") || $0 == "natural_feature" }) {
            return .beach
        }
        if all.contains(where: { $0.contains("park") || $0.contains("garden") }) {
            return .park
        }
        if all.contains(where: { $0.contains("shopping") || $0.contains("mall") || $0.contains("store") || $0 == "market" }) {
            return .shopping
        }
        if all.contains(where: { $0.contains("movie") || $0.contains("amusement") || $0.contains("bowling") || $0.contains("theater") }) {
            return .entertainment
        }
        if all.contains(where: { $0.contains("temple") || $0.contains("church") || $0.contains("mosque") || $0.contains("landmark") }) {
            return .landmark
        }
        if all.contains(where: { $0.contains("tourist_attraction") || $0.contains("museum") }) {
            return .attraction
        }
        return .other
    }
}
