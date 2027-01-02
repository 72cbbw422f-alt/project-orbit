import Foundation

/// Deterministic local-time calculations for one-shot weather briefing notifications.
/// All scheduling uses Swedish civil time, independent of the device's current time zone.
enum WeatherBriefingSchedulePolicy {
    static let timeZoneIdentifier = "Europe/Stockholm"

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        return value
    }

    /// Returns the next daily occurrence strictly after `now`.
    static func nextMorning(after now: Date, hour: Int, minute: Int) -> Date? {
        nextOccurrence(after: now, weekday: nil, hour: hour, minute: minute)
    }

    /// Returns the next occurrence of a weekday (1 = Sunday ... 7 = Saturday).
    /// Saturday is the default weekend briefing day.
    static func nextWeekend(after now: Date, hour: Int, minute: Int, weekday: Int = 7) -> Date? {
        guard (1...7).contains(weekday) else { return nil }
        return nextOccurrence(after: now, weekday: weekday, hour: hour, minute: minute)
    }

    /// Returns both weekend days only when the Saturday and Sunday forecasts exist.
    /// A partial weekend forecast must not be presented as a complete weekend report.
    static func completeWeekendDays(saturday: DayForecast?, sunday: DayForecast?) -> [DayForecast]? {
        guard let saturday, let sunday else { return nil }
        return [saturday, sunday]
    }

    /// Limits briefing requests to the remaining shared notification capacity.
    /// The caller can use the returned count to report when some briefings were omitted.
    static func schedulableBriefingCount(requestCount: Int, capacity: Int) -> Int {
        min(max(0, requestCount), max(0, capacity))
    }

    /// Returns pending briefing identifiers that were not attempted by the current
    /// scheduling generation. Call only after confirming that generation is current.
    static func obsoleteBriefingIdentifiers(
        pendingIdentifiers: [String],
        attemptedIdentifiers: Set<String>,
        prefix: String = "regnvakt.briefing."
    ) -> [String] {
        pendingIdentifiers.filter {
            $0.hasPrefix(prefix) && !attemptedIdentifiers.contains($0)
        }
    }

    /// Date components for a one-shot UNCalendarNotificationTrigger.
    /// The absolute date is resolved first, so DST transitions are handled by Calendar.
    static func notificationComponents(for date: Date) -> DateComponents {
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        components.timeZone = calendar.timeZone
        return components
    }

    private static func nextOccurrence(
        after now: Date,
        weekday: Int?,
        hour: Int,
        minute: Int
    ) -> Date? {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        var matching = DateComponents()
        matching.hour = hour
        matching.minute = minute
        matching.second = 0
        matching.weekday = weekday

        return calendar.nextDate(
            after: now,
            matching: matching,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
            direction: .forward
        )
    }
}
