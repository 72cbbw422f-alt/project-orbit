import Foundation

enum WeatherWatchRules {
    enum LateNotificationAddRecovery: Equatable {
        case removeLateRequest
        case reconcileCurrentRegistry
    }

    /// A late notification add is safe to remove directly only while its batch
    /// still owns the same registry generation. If a newer generation exists,
    /// reconcile again: that newer batch may have taken its pending snapshot
    /// before the late add was accepted by iOS.
    static func lateNotificationAddRecovery(sameGeneration: Bool) -> LateNotificationAddRecovery {
        sameGeneration ? .removeLateRequest : .reconcileCurrentRegistry
    }

    static let forecastHorizonHours: TimeInterval = 8
    static let notificationHorizonHours: TimeInterval = 24
    static let windGustThreshold = 15.0
    static let windSpeedThreshold = 11.0

    /// Shared precipitation thresholds keep hourly and daily summaries in sync.
    static func isRainRisk(condition: String, precipitationChance: Int, precipitation: Double) -> Bool {
        let normalized = condition.lowercased()
        let isRain = normalized.contains("regn") || normalized.contains("dugg") || normalized.contains("skur")
        return isRain && (precipitationChance >= 40 || precipitation >= 0.3)
    }

    static func isSnowRisk(condition: String, precipitationChance: Int, precipitation: Double) -> Bool {
        condition.localizedCaseInsensitiveContains("snö")
            && (precipitationChance >= 40 || precipitation >= 0.2)
    }

    static func isRainRisk(_ hour: HourForecast) -> Bool {
        isRainRisk(condition: hour.condition, precipitationChance: hour.precipitationChance, precipitation: hour.precipitation)
    }

    static func isSnowRisk(_ hour: HourForecast) -> Bool {
        isSnowRisk(condition: hour.condition, precipitationChance: hour.precipitationChance, precipitation: hour.precipitation)
    }

    static func isPrecipitationRisk(condition: String, precipitationChance: Int, precipitation: Double) -> Bool {
        isRainRisk(condition: condition, precipitationChance: precipitationChance, precipitation: precipitation)
            || isSnowRisk(condition: condition, precipitationChance: precipitationChance, precipitation: precipitation)
    }

    static func isWindRisk(_ hour: HourForecast) -> Bool {
        isWindRisk(wind: hour.wind, gust: hour.gust)
    }

    static func isWindRisk(wind: Double, gust: Double) -> Bool {
        gust >= windGustThreshold || wind >= windSpeedThreshold
    }

    static func isPrecipitationRisk(_ hour: HourForecast) -> Bool {
        isRainRisk(hour) || isSnowRisk(hour)
    }

    /// A missing registry is a valid empty state; malformed persisted data is not.
    /// Returning nil for corrupt data lets callers fail closed without destructive cleanup.
    static func decodeForecastRegistry<Value: Decodable>(_ data: Data?) -> [String: Value]? {
        guard let data else { return [:] }
        return try? JSONDecoder().decode([String: Value].self, from: data)
    }

    /// Removes exactly one coordinate-keyed forecast while preserving every
    /// other monitored location in the registry.
    static func removingForecastLocation<Value>(
        _ locationID: String,
        from registry: [String: Value]
    ) -> [String: Value] {
        var updated = registry
        updated.removeValue(forKey: locationID)
        return updated
    }

    /// Parses the stable coordinate identifier stored in weather notification payloads.
    /// Rejects malformed or out-of-range values so a tapped notification cannot route
    /// the app to an unintended location.
    static func coordinates(fromLocationID locationID: String) -> (latitude: Double, longitude: Double)? {
        let components = locationID.split(separator: ",", omittingEmptySubsequences: false)
        guard components.count == 2,
              let latitude = Double(components[0]),
              let longitude = Double(components[1]),
              (-90.0...90.0).contains(latitude),
              (-180.0...180.0).contains(longitude) else { return nil }
        return (latitude, longitude)
    }

    /// Validates the destination carried by a tapped weather notification before it is
    /// persisted for cold-launch routing. The service validates coordinates again at use.
    static func notificationRoute(fromUserInfo userInfo: [AnyHashable: Any]) -> (locationID: String, place: String)? {
        guard let locationID = userInfo["locationID"] as? String,
              coordinates(fromLocationID: locationID) != nil,
              let place = userInfo["place"] as? String else { return nil }
        let normalizedPlace = place.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedPlace.isEmpty else { return nil }
        return (locationID, normalizedPlace)
    }

    /// Stable forecast identity distinguishes the repeated local hour at the autumn clock change.
    static func forecastHourIdentifier(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        formatter.dateFormat = "yyyyMMddHHmmXXX"
        return formatter.string(from: date)
    }

    static func forecastHorizon(from date: Date) -> Date {
        date.addingTimeInterval(forecastHorizonHours * 60 * 60)
    }

    static func notificationForecastHorizon(from date: Date) -> Date {
        date.addingTimeInterval(notificationHorizonHours * 60 * 60)
    }

    /// A stored forecast may generate new notification candidates for two hours.
    /// Future-dated snapshots are rejected to avoid accepting a bad device clock/write.
    static func isForecastFresh(savedAt: Date, now: Date, maximumAge: TimeInterval = 2 * 60 * 60) -> Bool {
        guard maximumAge >= 0 else { return false }
        let age = now.timeIntervalSince(savedAt)
        return age >= 0 && age <= maximumAge
    }

    /// A response may update a watch only if no later enable/disable action
    /// has replaced the generation captured when its request began.
    static func isCurrentMonitoringGeneration(expected: String?, current: String?) -> Bool {
        expected == current
    }

    /// Validates that a fetched forecast still belongs to the exact saved,
    /// actively monitored place and to the same enable/disable generation.
    static func isCurrentMonitoredPlaceResponse(
        expectedPlaceID: UUID,
        currentPlaceID: UUID?,
        isMonitored: Bool,
        expectedLatitude: Double,
        expectedLongitude: Double,
        currentLatitude: Double?,
        currentLongitude: Double?,
        expectedGeneration: String?,
        currentGeneration: String?,
        coordinateTolerance: Double = 0.000001
    ) -> Bool {
        guard currentPlaceID == expectedPlaceID,
              isMonitored,
              let currentLatitude,
              let currentLongitude,
              coordinateTolerance >= 0,
              abs(currentLatitude - expectedLatitude) < coordinateTolerance,
              abs(currentLongitude - expectedLongitude) < coordinateTolerance,
              isCurrentMonitoringGeneration(expected: expectedGeneration, current: currentGeneration)
        else { return false }
        return true
    }

    /// Determines whether an event can claim the first-alert slot for its risk
    /// type. Routine alerts need their configured lead time. Safety-critical
    /// forecast events may still claim the slot after the lead time has passed;
    /// the notification scheduler arms them for the forecast event time.
    static func canScheduleForecastEvent(
        eventDate: Date,
        safetyCritical: Bool,
        leadMinutes: Int,
        now: Date,
        quietHours: String,
        minimumLeadTime: TimeInterval = 30
    ) -> Bool {
        let plannedFireDate = eventDate.addingTimeInterval(-Double(max(0, leadMinutes)) * 60)
        let safetyEventPastLeadTime = safetyCritical &&
            plannedFireDate <= now.addingTimeInterval(max(0, minimumLeadTime))
        let fireDate = plannedFireDate
        guard safetyEventPastLeadTime || fireDate > now.addingTimeInterval(max(0, minimumLeadTime)) else {
            return false
        }
        return safetyCritical || !isQuietTime(fireDate, setting: quietHours)
    }

    static func isQuietTime(_ date: Date, setting: String) -> Bool {
        guard setting != "none" else { return false }
        let parts = setting.split(separator: "–").compactMap { Int($0) }
        guard parts.count == 2,
              (0...23).contains(parts[0]),
              (0...23).contains(parts[1]),
              parts[0] != parts[1] else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let hour = calendar.component(.hour, from: date)
        let start = parts[0], end = parts[1]
        return start < end ? (hour >= start && hour < end) : (hour >= start || hour < end)
    }
}
