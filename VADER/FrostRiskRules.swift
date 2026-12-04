import Foundation

/// Shared frost and ice thresholds used by both the watch UI and notification scheduler.
/// Forecast temperatures are supplied as whole degrees by the current forecast model.
enum FrostRiskRules {
    static func temperatureThreshold(forLocalHour hour: Int) -> Int {
        (hour >= 18 || hour < 9) ? 1 : 0
    }

    static func isFrostRisk(temperature: Int, localHour: Int) -> Bool {
        temperature <= temperatureThreshold(forLocalHour: localHour)
    }

    /// Applies the same day/night threshold using Swedish local time for a forecast timestamp.
    static func isFrostRisk(temperature: Int, at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let localHour = calendar.component(.hour, from: date)
        return isFrostRisk(temperature: temperature, localHour: localHour)
    }

    static func isWetNearFreeze(
        temperature: Int,
        hasRecentWetWeather: Bool,
        freezingPrecipitation: Bool
    ) -> Bool {
        temperature <= 1 && (hasRecentWetWeather || freezingPrecipitation)
    }
}
