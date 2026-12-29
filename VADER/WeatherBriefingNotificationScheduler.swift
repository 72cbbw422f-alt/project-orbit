import Foundation
import UserNotifications

/// Schedules low-priority, one-shot local briefings from the last fresh monitored forecast.
enum WeatherBriefingNotificationScheduler {
    private static let morningIdentifier = "regnvakt.briefing.morning"
    private static let weekendIdentifier = "regnvakt.briefing.weekend"
    private static let defaults = UserDefaults.standard

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: WeatherBriefingSchedulePolicy.timeZoneIdentifier) ?? .current
        value.locale = Locale(identifier: "sv_SE")
        return value
    }

    static func clearPending() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [morningIdentifier, weekendIdentifier]
        )
    }

    @discardableResult
    static func reconcile(
        forecast: WeatherNotificationStoredForecast?,
        notificationsEnabled: Bool,
        authorizationStatus: UNAuthorizationStatus,
        now: Date = Date(),
        isCurrent: () -> Bool
    ) async -> Int {
        let center = UNUserNotificationCenter.current()
        guard isCurrent() else { return 0 }
        clearPending()
        guard isCurrent() else { return 0 }

        let isAuthorized = authorizationStatus == .authorized ||
            authorizationStatus == .provisional ||
            authorizationStatus == .ephemeral
        guard notificationsEnabled, isAuthorized,
              let forecast,
              let briefingSavedAt = forecast.briefingSavedAt,
              WeatherWatchRules.isForecastFresh(savedAt: briefingSavedAt, now: now),
              let days = forecast.days, !days.isEmpty else { return 0 }

        var requests: [UNNotificationRequest] = []
        let morningEnabled = defaults.object(forKey: "Regnvakt.briefing.morning.enabled") as? Bool ?? false
        let weekendEnabled = defaults.object(forKey: "Regnvakt.briefing.weekend.enabled") as? Bool ?? false

        if morningEnabled {
            let hour = defaults.object(forKey: "Regnvakt.briefing.morning.hour") as? Int ?? 7
            let minute = defaults.object(forKey: "Regnvakt.briefing.morning.minute") as? Int ?? 0
            if let fireDate = WeatherBriefingSchedulePolicy.nextMorning(after: now, hour: hour, minute: minute),
               let day = days.first(where: { calendar.isDate($0.date, inSameDayAs: fireDate) }) {
                requests.append(makeRequest(
                    identifier: morningIdentifier,
                    title: "Morgonens väder • \(forecast.place)",
                    body: summary(for: day),
                    fireDate: fireDate,
                    forecast: forecast,
                    kind: "morning"
                ))
            }
        }

        if weekendEnabled {
            let hour = defaults.object(forKey: "Regnvakt.briefing.weekend.hour") as? Int ?? 8
            let minute = defaults.object(forKey: "Regnvakt.briefing.weekend.minute") as? Int ?? 0
            if let fireDate = WeatherBriefingSchedulePolicy.nextWeekend(after: now, hour: hour, minute: minute),
               let saturday = days.first(where: { calendar.isDate($0.date, inSameDayAs: fireDate) }) {
                let sundayDate = calendar.date(byAdding: .day, value: 1, to: fireDate) ?? fireDate
                let sunday = days.first(where: { calendar.isDate($0.date, inSameDayAs: sundayDate) })
                let weekendParts = [summary(for: saturday)] + (sunday.map { ["Söndag: " + summary(for: $0)] } ?? [])
                let body = weekendParts.joined(separator: "  ")
                requests.append(makeRequest(
                    identifier: weekendIdentifier,
                    title: "Helgens väder • \(forecast.place)",
                    body: body,
                    fireDate: fireDate,
                    forecast: forecast,
                    kind: "weekend"
                ))
            }
        }

        guard !requests.isEmpty, isCurrent() else { return 0 }
        let pending = await center.pendingNotificationRequests()
        guard isCurrent() else { return 0 }
        let capacity = WeatherNotificationBudget.availableBriefingCapacity(
            pendingIdentifiers: pending.map(\.identifier)
        )
        guard capacity > 0 else { return 0 }

        var added = 0
        for request in requests.prefix(capacity) {
            guard isCurrent() else { return added }
            do {
                try await center.add(request)
                added += 1
                if !isCurrent() {
                    WeatherNotificationScheduler.refreshFromStoredForecast()
                    return added
                }
            } catch {
                // A failed briefing must never affect higher-priority weather alerts.
            }
        }
        return added
    }

    private static func makeRequest(
        identifier: String,
        title: String,
        body: String,
        fireDate: Date,
        forecast: WeatherNotificationStoredForecast,
        kind: String
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [
            "watch": "briefing",
            "briefingType": kind,
            "place": forecast.place,
            "locationID": forecast.locationID
        ]
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: WeatherBriefingSchedulePolicy.notificationComponents(for: fireDate),
            repeats: false
        )
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    private static func summary(for day: DayForecast) -> String {
        var parts = [
            day.condition,
            WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)
        ]
        if day.precipitationChance > 0 {
            parts.append("\(day.precipitationChance) % nederbörd")
        }
        if day.precipitation >= 0.1 {
            let amount = String(format: "%.1f", day.precipitation)
                .replacingOccurrences(of: ".", with: ",")
            parts.append("\(amount) mm")
        }
        return parts.joined(separator: " · ")
    }
}
