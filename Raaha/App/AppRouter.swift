import CoreLocation
import SwiftUI
import Observation

enum AppTab: Int, CaseIterable, Identifiable {
    case home, trips, explore, profile

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .trips: return "Trips"
        case .explore: return "Explore"
        case .profile: return "Profile"
        }
    }

    func symbol(selected: Bool) -> String {
        switch self {
        case .home: return selected ? "house.fill" : "house"
        case .trips: return selected ? "map.fill" : "map"
        case .explore: return selected ? "safari.fill" : "safari"
        case .profile: return selected ? "person.fill" : "person"
        }
    }
}

enum Route: Hashable {
    case routeOptions
    case routeDetail(RouteKind)
    case live(RouteKind, Int)
    case missedTrain
    case arrived
    case tripPreview
    case tripSaved
    case login
}

@Observable
final class AppRouter {
    var tab: AppTab = .home
    var homePath: [Route] = []
    var tripsPath: [Route] = []
    var explorePath: [Route] = []
    var profilePath: [Route] = []

    /// Presentation state for Login / Sign Up screen
    var showLogin: Bool = true

    /// Clears all navigation state and returns to the login screen.
    func logout() {
        homePath = []
        tripsPath = []
        explorePath = []
        profilePath = []
        tab = .home
        withAnimation(.easeInOut(duration: 0.3)) {
            showLogin = true
        }
    }

    /// Active journey origin & destination shared across the planning flow.
    var journeyFrom: String = "Current Location"
    var journeyTo: String = "Phoenix Mall, Velachery"
    var journeyFromCoordinate: CLLocationCoordinate2D?
    var journeyToCoordinate: CLLocationCoordinate2D?

    /// Shared state for the Plan Ahead → Trip Preview → Trip Saved flow.
    var plan = TripPlan()

    /// Opens an existing Explore category, and optionally a place detail.
    var exploreRequest: ExploreRequest?
    /// The category the user last chose in Explore. Nil means no category preference.
    var lastExploreFilter: ExploreFilter?

    func openExplore(filter: ExploreFilter, placeID: String?) {
        exploreRequest = ExploreRequest(placeID: placeID, filter: filter, token: UUID())
        tab = .explore
    }

    func push(_ route: Route) {
        switch tab {
        case .home: homePath.append(route)
        case .trips: tripsPath.append(route)
        case .explore: explorePath.append(route)
        case .profile: profilePath.append(route)
        }
    }

    /// Opens what a Dynamic Island / Lock Screen tap asked for.
    /// `raaha://journey` just brings the app forward; `raaha://missed-train` opens the missed-train options.
    func handleLiveActivityLink(_ url: URL) {
        guard url.scheme == "raaha" else { return }
        guard url.host == "missed-train" else { return }

        let path: [Route]
        switch tab {
        case .home: path = homePath
        case .trips: path = tripsPath
        case .explore: path = explorePath
        case .profile: path = profilePath
        }
        let isOnLiveJourney = path.contains { route in
            if case .live = route { return true }
            return false
        }
        if isOnLiveJourney, path.last != .missedTrain {
            push(.missedTrain)
        }
    }

    func popToRoot() {
        switch tab {
        case .home: homePath = []
        case .trips: tripsPath = []
        case .explore: explorePath = []
        case .profile: profilePath = []
        }
    }

    func showTrips() {
        homePath = []
        explorePath = []
        tab = .trips
    }

    func showHome() {
        popToRoot()
        tab = .home
    }

    /// Set endpoints then push routeOptions in one call.
    func planJourney(
        from: String,
        to: String,
        fromCoordinate: CLLocationCoordinate2D? = nil,
        toCoordinate: CLLocationCoordinate2D? = nil
    ) {
        journeyFrom = from
        journeyTo = to
        journeyFromCoordinate = fromCoordinate
        journeyToCoordinate = toCoordinate
        push(.routeOptions)
    }
}
