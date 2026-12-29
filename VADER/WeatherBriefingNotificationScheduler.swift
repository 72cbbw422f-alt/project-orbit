import Foundation
import UserNotifications

/// Schedules low-priority, one-shot local briefings from the last fresh monitored forecast.
enum WeatherBriefingNotificationScheduler {
    private static let morningIdentifier = "regnvakt.briefing.morning"
    private static let weekendIdentifier = "regnvakt.briefing.weekend"
    private static let defaults = UserDefaults.standard
    private static let diagnosticStatusKey = "Regnvakt.briefing.lastScheduleStatus.v1"
    private static let diagnosticUpdatedKey = "Regnvakt.briefing.lastScheduleUpdated.v1"
    private static let diagnosticAddedKey = "Regnvakt.briefing.lastAddedCount.v1"
    private static let diagnosticFailureCountKey = "Regnvakt.briefing.lastFailureCount.v1"
    private static let diagnosticErrorDomainKey = "Regnvakt.briefing.lastErrorDomain.v1"
    private static let diagnosticErrorCodeKey = "Regnvakt.briefing.lastErrorCode.v1"

    private static func recordDiagnostics(
        status: String,
        added: Int,
        failures: Int,
        error: NSError? = nil,
        now: Date = Date()
    ) {
        defaults.set(status, forKey: diagnosticStatusKey)
        defaults.set(now.timeIntervalSince1970, forKey: diagnosticUpdatedKey)
        defaults.set(added, forKey: diagnosticAddedKey)
        defaults.set(failures, forKey: diagnosticFailureCountKey)
        defaults.set(error?.domain, forKey: diagnosticErrorDomainKey)
        if let error {
            defaults.set(error.code, forKey: diagnosticErrorCodeKey)
        } else {
            defaults.removeObject(forKey: diagnosticErrorCodeKey)
        }
    }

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

        let isAuthorized = authorizationStatus == .authorized ||
            authorizationStatus == .provisional ||
            authorizationStatus == .ephemeral
        guard notificationsEnabled else {
            recordDiagnostics(status: "Aviseringar är avstängda", added: 0, failures: 0, now: now)
            return 0
        }
        guard isAuthorized else {
            recordDiagnostics(status: "Notisbehörighet saknas", added: 0, failures: 0, now: now)
            return 0
        }
        guard let forecast else {
            guard isCurrent() else { return 0 }
            clearPending()
            recordDiagnostics(status: "Ingen sparad väderprognos", added: 0, failures: 0, now: now)
            return 0
        }
        guard let briefingSavedAt = forecast.briefingSavedAt else {
            guard isCurrent() else { return 0 }
            clearPending()
            recordDiagnostics(status: "Dagsprognos saknas", added: 0, failures: 0, now: now)
            return 0
        }
        guard WeatherWatchRules.isForecastFresh(savedAt: briefingSavedAt, now: now) else {
            guard isCurrent() else { return 0 }
            clearPending()
            recordDiagnostics(status: "Dagsprognosen har blivit för gammal", added: 0, failures: 0, now: now)
            return 0
        }
        guard let days = forecast.days, !days.isEmpty else {
            guard isCurrent() else { return 0 }
            clearPending()
            recordDiagnostics(status: "Dagsprognos saknas", added: 0, failures: 0, now: now)
            return 0
        }

        var requests: [UNNotificationRequest] = []
        var weekendForecastIncomplete = false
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
            if let fireDate = WeatherBriefingSchedulePolicy.nextWeekend(after: now, hour: hour, minute: minute) {
                let sundayDate = calendar.date(byAdding: .day, value: 1, to: fireDate) ?? fireDate
                let saturday = days.first(where: { calendar.isDate($0.date, inSameDayAs: fireDate) })
                let sunday = days.first(where: { calendar.isDate($0.date, inSameDayAs: sundayDate) })
                if let weekendDays = WeatherBriefingSchedulePolicy.completeWeekendDays(
                    saturday: saturday,
                    sunday: sunday
                ) {
                    let body = [
                        "Lördag: " + summary(for: weekendDays[0]),
                        "Söndag: " + summary(for: weekendDays[1])
                    ].joined(separator: "  ")
                    requests.append(makeRequest(
                        identifier: weekendIdentifier,
                        title: "Helgens väder • \(forecast.place)",
                        body: body,
                        fireDate: fireDate,
                        forecast: forecast,
                        kind: "weekend"
                    ))
                } else {
                    weekendForecastIncomplete = true
                }
            }
        }

        guard isCurrent() else { return 0 }
        guard !requests.isEmpty else {
            let anyBriefingEnabled = morningEnabled || weekendEnabled
            let status: String
            if weekendForecastIncomplete {
                status = "Helgbriefing kunde inte schemaläggas: prognos för både lördag och söndag saknas"
            } else if anyBriefingEnabled {
                status = "Ingen matchande prognosdag eller ogiltig briefingstid"
            } else {
                status = "Morgon- och helgbriefing är avstängda"
            }
            guard isCurrent() else { return 0 }
            clearPending()
            recordDiagnostics(status: status, added: 0, failures: 0, now: now)
            return 0
        }
        let pending = await center.pendingNotificationRequests()
        guard isCurrent() else { return 0 }
        let capacity = WeatherNotificationBudget.availableBriefingCapacity(
            pendingIdentifiers: pending.map(\.identifier)
        )
        guard capacity > 0 else {
            // Keep the previous valid briefings armed when higher-priority alerts
            // consume all remaining capacity.
            recordDiagnostics(status: "Notiskapaciteten är reserverad för viktigare aviseringar", added: 0, failures: 0, now: now)
            return 0
        }

        let schedulableCount = WeatherBriefingSchedulePolicy.schedulableBriefingCount(
            requestCount: requests.count,
            capacity: capacity
        )
        let capacityLimited = schedulableCount < requests.count

        var added = 0
        var failures = 0
        var lastError: NSError?
        var attemptedIdentifiers = Set<String>()
        for request in requests.prefix(schedulableCount) {
            guard isCurrent() else { return added }
            attemptedIdentifiers.insert(request.identifier)
            do {
                try await center.add(request)
                added += 1
                if !isCurrent() {
                    WeatherNotificationScheduler.refreshFromStoredForecast()
                    return added
                }
            } catch {
                // A failed briefing must never affect higher-priority weather alerts.
                failures += 1
                lastError = error as NSError
            }
        }
        let status: String
        if failures > 0 {
            status = added > 0 ? "partial_failure" : "failed"
        } else if capacityLimited {
            status = "Alla briefingar kunde inte schemaläggas: notiskapaciteten räckte inte till"
        } else if weekendForecastIncomplete {
            status = "Morgonbriefing schemalagd; helgbriefing saknar prognos för både lördag och söndag"
        } else {
            status = "scheduled"
        }
        // Requests with stable identifiers replace their previous pending versions
        // through UNUserNotificationCenter.add. Remove only obsolete briefing IDs,
        // and only after this generation has remained current through scheduling.
        guard isCurrent() else { return added }
        let obsoleteIdentifiers = WeatherBriefingSchedulePolicy.obsoleteBriefingIdentifiers(
            pendingIdentifiers: pending.map(\.identifier),
            attemptedIdentifiers: attemptedIdentifiers
        )
        if !obsoleteIdentifiers.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: obsoleteIdentifiers)
        }
        recordDiagnostics(
            status: status,
            added: added,
            failures: failures,
            error: lastError,
            now: now
        )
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
