import Foundation

/// Persisted forecast record shared by notification scheduling and migration tests.
/// Daily data is optional so registries created by older app versions remain decodable.
struct WeatherNotificationStoredForecast: Codable {
    let place: String
    let locationID: String
    let hours: [HourForecast]
    let days: [DayForecast]?
    let currentTemperature: Int?
    let savedAt: Date
}
