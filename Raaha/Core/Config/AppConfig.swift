import Foundation

/// Centralized runtime configuration for external integrations.
/// Values are read from `Info.plist` (populated via `.xcconfig` build settings in later phases)
/// so API secrets never need to be hardcoded in Swift source files.
struct AppConfig: Sendable, Equatable {
    let supabaseURL: URL?
    let supabaseAnonKey: String?
    let placesProxyFunctionName: String
    let openMeteoBaseURL: URL

    var isSupabaseConfigured: Bool {
        guard let supabaseURL, let supabaseAnonKey else { return false }
        return !supabaseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !supabaseAnonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(
        supabaseURL: URL? = nil,
        supabaseAnonKey: String? = nil,
        placesProxyFunctionName: String = "places-proxy",
        openMeteoBaseURL: URL = URL(string: "https://api.open-meteo.com/v1")!
    ) {
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.placesProxyFunctionName = placesProxyFunctionName
        self.openMeteoBaseURL = openMeteoBaseURL
    }

    init(bundle: Bundle) {
        let info = bundle.infoDictionary ?? [:]

        let rawSupabaseURL = (info[PlistKeys.supabaseURL] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedSupabaseURL = rawSupabaseURL.flatMap { raw -> URL? in
            guard !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
            return URL(string: raw)
        }

        let rawAnonKey = (info[PlistKeys.supabaseAnonKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let validAnonKey = rawAnonKey.flatMap { raw -> String? in
            guard !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
            return raw
        }

        let rawProxyName = (info[PlistKeys.placesProxyFunction] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let proxyName = (rawProxyName?.isEmpty == false && rawProxyName?.hasPrefix("$(") == false)
            ? rawProxyName!
            : "places-proxy"

        let rawWeatherURL = (info[PlistKeys.openMeteoBaseURL] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let weatherURL = rawWeatherURL.flatMap { raw -> URL? in
            guard !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
            return URL(string: raw)
        } ?? URL(string: "https://api.open-meteo.com/v1")!

        self.init(
            supabaseURL: parsedSupabaseURL,
            supabaseAnonKey: validAnonKey,
            placesProxyFunctionName: proxyName,
            openMeteoBaseURL: weatherURL
        )
    }

    static let current = AppConfig(bundle: .main)

    private enum PlistKeys {
        static let supabaseURL = "RAAHA_SUPABASE_URL"
        static let supabaseAnonKey = "RAAHA_SUPABASE_ANON_KEY"
        static let placesProxyFunction = "RAAHA_PLACES_PROXY_FUNCTION"
        static let openMeteoBaseURL = "RAAHA_OPEN_METEO_BASE_URL"
    }
}
