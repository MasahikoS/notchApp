import Foundation
import Observation

/// Persisted optional Weather preferences (Spec §2.13).
/// Strictly OFF by default with zero network traffic until explicitly enabled AND given a city/region.
public struct WeatherSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var locationQuery: String

    public init(isEnabled: Bool = false, locationQuery: String = "") {
        self.isEnabled = isEnabled
        self.locationQuery = locationQuery
    }

    public var trimmedLocationQuery: String {
        locationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var canFetch: Bool {
        isEnabled && !trimmedLocationQuery.isEmpty
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public let locationName: String
    public let temperatureCelsius: Double
    public let apparentTemperatureCelsius: Double?
    public let highCelsius: Double?
    public let lowCelsius: Double?
    public let weatherCode: Int
    public let isDay: Bool
    public let fetchedAt: Date

    public init(
        locationName: String,
        temperatureCelsius: Double,
        apparentTemperatureCelsius: Double? = nil,
        highCelsius: Double? = nil,
        lowCelsius: Double? = nil,
        weatherCode: Int,
        isDay: Bool = true,
        fetchedAt: Date = Date()
    ) {
        self.locationName = locationName
        self.temperatureCelsius = temperatureCelsius
        self.apparentTemperatureCelsius = apparentTemperatureCelsius
        self.highCelsius = highCelsius
        self.lowCelsius = lowCelsius
        self.weatherCode = weatherCode
        self.isDay = isDay
        self.fetchedAt = fetchedAt
    }

    public var conditionDescription: String {
        Self.localizedCondition(for: weatherCode)
    }

    public var systemImage: String {
        Self.sfSymbol(for: weatherCode, isDay: isDay)
    }

    public var formattedTemperature: String {
        "\(Int(temperatureCelsius.rounded()))°C"
    }

    public var formattedHighLow: String? {
        guard let highCelsius, let lowCelsius else { return nil }
        return "最高 \(Int(highCelsius.rounded()))° / 最低 \(Int(lowCelsius.rounded()))°"
    }

    public var formattedUpdateTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: fetchedAt)
    }

    /// Maps WMO weather interpretation codes (Open-Meteo standard) to Japanese labels.
    nonisolated public static func localizedCondition(for wmoCode: Int) -> String {
        switch wmoCode {
        case 0: return "快晴"
        case 1: return "晴れ"
        case 2: return "晴れ時々くもり"
        case 3: return "くもり"
        case 45, 48: return "霧"
        case 51, 53, 55: return "霧雨"
        case 56, 57: return "着氷性の霧雨"
        case 61: return "小雨"
        case 63: return "雨"
        case 65: return "強い雨"
        case 66, 67: return "みぞれ"
        case 71, 73, 75, 77: return "雪"
        case 80, 81, 82: return "にわか雨"
        case 85, 86: return "にわか雪"
        case 95, 96, 99: return "雷雨"
        default: return "天気情報"
        }
    }

    nonisolated public static func sfSymbol(for wmoCode: Int, isDay: Bool) -> String {
        switch wmoCode {
        case 0, 1:
            return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 2:
            return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3:
            return "cloud.fill"
        case 45, 48:
            return "cloud.fog.fill"
        case 51, 53, 55, 56, 57:
            return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67, 80, 81, 82:
            return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86:
            return "cloud.snow.fill"
        case 95, 96, 99:
            return "cloud.bolt.rain.fill"
        default:
            return "cloud.sun.fill"
        }
    }
}

public enum WeatherFetchError: Error, Equatable, Sendable {
    case disabled
    case emptyLocation
    case locationNotFound
    case networkFailure(String)
    case invalidResponse

    public var localizedDescription: String {
        switch self {
        case .disabled:
            return "天気機能は OFF です（外部通信なし）。"
        case .emptyLocation:
            return "設定画面で地域名（例: 東京 / Osaka）を指定してください。"
        case .locationNotFound:
            return "指定された地域が見つかりませんでした。都市名を変更して再試行してください。"
        case .networkFailure(let detail):
            return "天気の取得に失敗しました: \(detail)"
        case .invalidResponse:
            return "天気データの解析に失敗しました。"
        }
    }
}

/// Pure Open-Meteo HTTPS parser & client (no API key, no cookies, ephemeral session).
public enum OpenMeteoWeatherClient {
    public struct GeocodedPlace: Equatable, Sendable {
        public let name: String
        public let latitude: Double
        public let longitude: Double
    }

    private struct GeocodeResponse: Decodable {
        struct Result: Decodable {
            let name: String
            let admin1: String?
            let latitude: Double
            let longitude: Double
        }
        let results: [Result]?
    }

    private struct ForecastResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double?
            let weather_code: Int
            let is_day: Int?
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double]?
            let temperature_2m_min: [Double]?
        }
        let current: Current
        let daily: Daily?
    }

    nonisolated public static func parseGeocodeResponse(_ data: Data) throws -> GeocodedPlace {
        let decoded = try JSONDecoder().decode(GeocodeResponse.self, from: data)
        guard let first = decoded.results?.first else {
            throw WeatherFetchError.locationNotFound
        }
        return GeocodedPlace(name: first.name, latitude: first.latitude, longitude: first.longitude)
    }

    nonisolated public static func parseForecastResponse(
        _ data: Data,
        locationName: String,
        fetchedAt: Date = Date()
    ) throws -> WeatherSnapshot {
        let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
        return WeatherSnapshot(
            locationName: locationName,
            temperatureCelsius: decoded.current.temperature_2m,
            apparentTemperatureCelsius: decoded.current.apparent_temperature,
            highCelsius: decoded.daily?.temperature_2m_max?.first,
            lowCelsius: decoded.daily?.temperature_2m_min?.first,
            weatherCode: decoded.current.weather_code,
            isDay: (decoded.current.is_day ?? 1) != 0,
            fetchedAt: fetchedAt
        )
    }

    nonisolated public static func fetchWeather(for query: String) async throws -> WeatherSnapshot {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw WeatherFetchError.emptyLocation
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var geoComponents = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        geoComponents?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "ja"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let geoURL = geoComponents?.url else {
            throw WeatherFetchError.invalidResponse
        }

        let geoData: Data
        do {
            let (data, response) = try await session.data(from: geoURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw WeatherFetchError.invalidResponse
            }
            geoData = data
        } catch let err as WeatherFetchError {
            throw err
        } catch {
            throw WeatherFetchError.networkFailure(error.localizedDescription)
        }

        let place = try parseGeocodeResponse(geoData)

        var forecastComponents = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        forecastComponents?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let forecastURL = forecastComponents?.url else {
            throw WeatherFetchError.invalidResponse
        }

        let forecastData: Data
        do {
            let (data, response) = try await session.data(from: forecastURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw WeatherFetchError.invalidResponse
            }
            forecastData = data
        } catch let err as WeatherFetchError {
            throw err
        } catch {
            throw WeatherFetchError.networkFailure(error.localizedDescription)
        }

        do {
            return try parseForecastResponse(forecastData, locationName: place.name)
        } catch {
            throw WeatherFetchError.invalidResponse
        }
    }
}

/// Optional Weather store (Spec §2.13):
/// - Strictly OFF by default (`isEnabled == false`, zero network calls, zero timers).
/// - Never polls in background while collapsed or asleep.
/// - On-demand refresh with 30-min TTL cache (60-min TTL in macOS Low Power Mode).
@Observable
@MainActor
public final class WeatherStore {
    public var settings: WeatherSettings {
        didSet {
            persistSettings()
            if !settings.isEnabled {
                snapshot = nil
                errorMessage = nil
                isLoading = false
            }
        }
    }

    public private(set) var snapshot: WeatherSnapshot?
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let fetcher: @Sendable (String) async throws -> WeatherSnapshot
    @ObservationIgnored private var isPreviewMode: Bool = false

    private static let settingsKey = "MacNoPocket.WeatherSettings.v1"

    public init(
        defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = Date.init,
        fetcher: @escaping @Sendable (String) async throws -> WeatherSnapshot = OpenMeteoWeatherClient.fetchWeather
    ) {
        self.defaults = defaults
        self.clock = clock
        self.fetcher = fetcher

        if let data = defaults.data(forKey: Self.settingsKey),
           let decoded = try? JSONDecoder().decode(WeatherSettings.self, from: data) {
            self.settings = decoded
        } else {
            // Strictly OFF by default (Spec §2.13: zero network on launch)
            self.settings = WeatherSettings(isEnabled: false, locationQuery: "")
        }
    }

    /// Cache TTL: 30 minutes normally, 60 minutes in macOS Low Power Mode.
    public static func cacheTTL(isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) -> TimeInterval {
        isLowPowerMode ? 3600 : 1800
    }

    public func isCacheFresh(
        now: Date? = nil,
        isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    ) -> Bool {
        guard let snapshot else { return false }
        let reference = now ?? clock()
        return reference.timeIntervalSince(snapshot.fetchedAt) < Self.cacheTTL(isLowPowerMode: isLowPowerMode)
    }

    /// Refreshes weather ONLY if explicitly enabled + region configured + cache expired (or forced).
    /// Zero background timers; strictly called on demand when panel is open or user clicks refresh.
    public func refreshIfNeeded(force: Bool = false) async {
        guard !isPreviewMode else { return }
        guard settings.isEnabled else {
            snapshot = nil
            errorMessage = nil
            return
        }
        let query = settings.trimmedLocationQuery
        guard !query.isEmpty else {
            snapshot = nil
            errorMessage = WeatherFetchError.emptyLocation.localizedDescription
            return
        }
        if !force && isCacheFresh() {
            return
        }
        guard !isLoading else { return }

        isLoading = true
        errorMessage = nil
        do {
            let fetched = try await fetcher(query)
            if settings.isEnabled {
                snapshot = fetched
                errorMessage = nil
            }
        } catch let err as WeatherFetchError {
            errorMessage = err.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    public func loadPreviewState(locationQuery: String, snapshot: WeatherSnapshot) {
        isPreviewMode = true
        settings = WeatherSettings(isEnabled: true, locationQuery: locationQuery)
        self.snapshot = snapshot
        self.isLoading = false
        self.errorMessage = nil
    }

    private func persistSettings() {
        guard !isPreviewMode else { return }
        if let encoded = try? JSONEncoder().encode(settings) {
            defaults.set(encoded, forKey: Self.settingsKey)
        }
    }
}
