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
    /// Timestamp for the daily forecast specifically. Older records fall back to savedAt.
    let daysSavedAt: Date?

    init(
        place: String,
        locationID: String,
        hours: [HourForecast],
        days: [DayForecast]?,
        currentTemperature: Int?,
        savedAt: Date,
        daysSavedAt: Date? = nil
    ) {
        self.place = place
        self.locationID = locationID
        self.hours = hours
        self.days = days
        self.currentTemperature = currentTemperature
        self.savedAt = savedAt
        self.daysSavedAt = daysSavedAt
    }

    var briefingSavedAt: Date? {
        guard days != nil else { return nil }
        return daysSavedAt ?? savedAt
    }
}
