import CoreLocation
import Foundation

struct TripPreviewWeather: Equatable {
    let condition: String
    let temperatureCelsius: Int
    let rainChancePercent: Int

    var summaryLine: String {
        "\(condition) · \(temperatureCelsius)°C"
    }

    var rainLine: String {
        if rainChancePercent <= 15 {
            return "Low chance of rain (\(rainChancePercent)%)"
        }
        if rainChancePercent <= 45 {
            return "Moderate chance of rain (\(rainChancePercent)%)"
        }
        return "High chance of rain (\(rainChancePercent)%)"
    }
}

enum TripPreviewWeatherService {
    static func forecast(
        for coordinate: CLLocationCoordinate2D,
        on day: Date
    ) async -> TripPreviewWeather? {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let dayString = formatter.string(from: dayStart)

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "start_date", value: dayString),
            URLQueryItem(name: "end_date", value: dayString)
        ]

        guard let url = components?.url else { return nil }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(OpenMeteoDailyResponse.self, from: data)
            guard
                let code = decoded.daily.weather_code.first,
                let temp = decoded.daily.temperature_2m_max.first
            else { return nil }
            let rain = decoded.daily.precipitation_probability_max?.first ?? 0
            return TripPreviewWeather(
                condition: conditionName(for: code),
                temperatureCelsius: Int(temp.rounded()),
                rainChancePercent: rain
            )
        } catch {
            return nil
        }
    }

    private static func conditionName(for code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1, 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Foggy"
        case 51, 53, 55, 56, 57: return "Drizzle"
        case 61, 63, 65, 66, 67, 80, 81, 82: return "Rain"
        case 71, 73, 75, 77, 85, 86: return "Snow"
        case 95, 96, 99: return "Thunderstorm"
        default: return "Cloudy"
        }
    }
}

private struct OpenMeteoDailyResponse: Decodable {
    let daily: Daily

    struct Daily: Decodable {
        let weather_code: [Int]
        let temperature_2m_max: [Double]
        let precipitation_probability_max: [Int]?
    }
}
