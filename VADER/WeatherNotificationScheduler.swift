import Foundation
import UserNotifications

/// Forecast-based local notifications. iOS may defer app execution in the background,
/// so future alerts are scheduled whenever a fresh forecast is available.
enum WeatherNotificationScheduler {
    private static let prefix = "regnvakt.weather."
    private static let swedishTimeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current

    private static var swedishCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = swedishTimeZone
        return calendar
    }
    private static let forecastKey = "Regnvakt.notifications.lastForecast.v1"
    private static let placeKey = "Regnvakt.notifications.lastPlace.v1"
    private static let locationKey = "Regnvakt.notifications.lastLocation.v1"
    private static let scheduleTokenKey = "Regnvakt.notifications.scheduleToken.v1"
    private static let globalScheduleTokenKey = "Regnvakt.notifications.globalScheduleToken.v1"
    private static let currentFrostAlertDayKey = "Regnvakt.notifications.currentFrostAlertDay.v1"
    private static let scheduleStatusKey = "Regnvakt.notifications.scheduleStatus"
    private static let scheduledCountKey = "Regnvakt.notifications.scheduledCount"
    private static let scheduleUpdatedKey = "Regnvakt.notifications.scheduleUpdated"
    private static let currentTemperatureKey = "Regnvakt.notifications.lastCurrentTemperature.v1"
    private static let currentTemperatureUpdatedKey = "Regnvakt.notifications.lastCurrentTemperatureUpdated.v1"
    private static let forecastRegistryKey = "Regnvakt.notifications.forecastRegistry.v1"
    // Process-local guard: it intentionally resets after termination so a
    // killed app can retry an unfinished one-time migration on next launch.
    private static let legacyCleanupLock = NSLock()
    private static var legacyCleanupInFlight = false

    private static func beginLegacyCleanup() -> Bool {
        legacyCleanupLock.lock()
        defer { legacyCleanupLock.unlock() }
        guard !legacyCleanupInFlight else { return false }
        legacyCleanupInFlight = true
        return true
    }

    private static func endLegacyCleanup() {
        legacyCleanupLock.lock()
        legacyCleanupInFlight = false
        legacyCleanupLock.unlock()
    }

    private static func isLegacyCleanupInFlight() -> Bool {
        legacyCleanupLock.lock()
        defer { legacyCleanupLock.unlock() }
        return legacyCleanupInFlight
    }

    struct ForecastUpdate {
        let place: String
        let placeID: UUID
        let latitude: Double
        let longitude: Double
        let hours: [HourForecast]
        let days: [DayForecast]
        let currentTemperature: Int?
    }

    private struct Event {
        let type: String
        let title: String
        let body: String
        let date: Date
        let safetyCritical: Bool
        var immediate: Bool = false
    }

    static func refresh(place: String, latitude: Double, longitude: Double, hours: [HourForecast], days: [DayForecast]? = nil, currentTemperature: Int? = nil) {
        guard let locationKey = storeForecast(place: place, latitude: latitude, longitude: longitude,
                                              hours: hours, days: days, currentTemperature: currentTemperature) else { return }
        // Foreground refreshes can schedule asynchronously; iOS keeps the app active.
        refreshFromStoredForecast(allowImmediateCurrentFrost: true, immediateFrostLocationIDs: [locationKey])
    }

    /// Background refresh must not report completion while notification scheduling
    /// is still running in an unstructured Task. Await the global reconciliation
    /// so iOS does not suspend the app between forecast fetch and notification add.
    static func refreshAndWait(place: String, latitude: Double, longitude: Double,
                               hours: [HourForecast], days: [DayForecast]? = nil, currentTemperature: Int? = nil) async -> Bool {
        // A revoked background execution must not persist a late response or
        // begin a new reconciliation after its task has been cancelled.
        guard !Task.isCancelled else { return false }
        guard let locationKey = storeForecast(place: place, latitude: latitude, longitude: longitude,
                                              hours: hours, days: days, currentTemperature: currentTemperature) else { return false }
        let defaults = UserDefaults.standard
        let globalToken = UUID().uuidString
        defaults.set(globalToken, forKey: globalScheduleTokenKey)
        let registryData = defaults.data(forKey: forecastRegistryKey)
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(registryData)
        guard let registry = decodedRegistry,
              !registry.isEmpty else { return false }
        return await reconcileGlobally(
            registry: registry,
            registrySnapshot: registryData,
            globalToken: globalToken,
            allowImmediateCurrentFrost: true,
            immediateFrostLocationIDs: [locationKey]
        )
    }

    /// Persist all successful background forecasts first, then reconcile the
    /// complete registry once. This avoids repeating notification-center
    /// snapshots and invalidating a completed global batch for every place.
    @MainActor
    static func refreshManyAndWait(updates: [ForecastUpdate]) async -> Int? {
        guard !updates.isEmpty, !Task.isCancelled else { return nil }

        guard !Task.isCancelled,
              let updatedLocationIDs = storeForecastBatch(updates) else { return nil }

        guard !Task.isCancelled else { return nil }
        let defaults = UserDefaults.standard
        let globalToken = UUID().uuidString
        defaults.set(globalToken, forKey: globalScheduleTokenKey)
        let registryData = defaults.data(forKey: forecastRegistryKey)
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(registryData)
        guard let registry = decodedRegistry,
              !registry.isEmpty else { return nil }

        let completed = await reconcileGlobally(
            registry: registry,
            registrySnapshot: registryData,
            globalToken: globalToken,
            allowImmediateCurrentFrost: true,
            immediateFrostLocationIDs: updatedLocationIDs
        )
        return completed ? updates.count : nil
    }

    @discardableResult
    private static func storeForecast(place: String, latitude: Double, longitude: Double,
                                      hours: [HourForecast], days: [DayForecast]?, currentTemperature: Int?) -> String? {
        guard let data = try? JSONEncoder().encode(hours) else { return nil }
        let defaults = UserDefaults.standard
        let locationKey = String(format: "%.4f,%.4f", latitude, longitude)
        let existingRegistryData = defaults.data(forKey: forecastRegistryKey)
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(existingRegistryData)
        guard var registry = decodedRegistry else {
            // Corrupt persisted state must never be treated as an empty registry.
            return nil
        }
        let now = Date()
        let previous = registry[locationKey]
        let storedDays = days ?? previous?.days
        let daysSavedAt = days != nil ? now : (previous?.daysSavedAt ?? previous?.savedAt)
        registry[locationKey] = WeatherNotificationStoredForecast(
            place: place,
            locationID: locationKey,
            hours: hours,
            days: storedDays,
            currentTemperature: currentTemperature,
            savedAt: now,
            daysSavedAt: daysSavedAt
        )
        guard let registryData = try? JSONEncoder().encode(registry) else { return nil }

        // Commit only after the complete registry has been validated and encoded.
        // This keeps the legacy cache and registry from diverging on a failed save.
        defaults.set(locationKey, forKey: Self.locationKey)
        defaults.set(data, forKey: forecastKey)
        defaults.set(place, forKey: placeKey)
        defaults.set(registryData, forKey: forecastRegistryKey)
        if let currentTemperature {
            defaults.set(currentTemperature, forKey: currentTemperatureKey)
            defaults.set(Date().timeIntervalSince1970, forKey: currentTemperatureUpdatedKey)
        }
        return locationKey
    }

    /// Persist a background batch with one registry read and one registry write.
    /// Validate every forecast before mutating UserDefaults so a bad payload cannot
    /// leave a partially updated registry.
    private static func storeForecastBatch(_ updates: [ForecastUpdate]) -> Set<String>? {
        guard !updates.isEmpty, !Task.isCancelled else { return nil }

        let encodedUpdates: [(ForecastUpdate, Data, String)] = updates.compactMap { update in
            guard let data = try? JSONEncoder().encode(update.hours),
                  (try? JSONEncoder().encode(update.days)) != nil else { return nil }
            let locationID = String(format: "%.4f,%.4f", update.latitude, update.longitude)
            return (update, data, locationID)
        }
        guard encodedUpdates.count == updates.count, !Task.isCancelled else { return nil }

        let defaults = UserDefaults.standard
        let existingRegistryData = defaults.data(forKey: forecastRegistryKey)
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(existingRegistryData)
        guard var registry = decodedRegistry else {
            // Fail closed rather than overwriting a malformed multi-place registry.
            return nil
        }
        let savedAt = Date()

        for (update, _, locationID) in encodedUpdates {
            registry[locationID] = WeatherNotificationStoredForecast(
                place: update.place,
                locationID: locationID,
                hours: update.hours,
                days: update.days,
                currentTemperature: update.currentTemperature,
                savedAt: savedAt,
                daysSavedAt: savedAt
            )
        }

        guard !Task.isCancelled,
              let registryData = try? JSONEncoder().encode(registry) else { return nil }

        // Preserve the legacy single-place cache fields using the final update,
        // matching the previous sequential storeForecast behavior.
        if let (lastUpdate, lastHoursData, lastLocationID) = encodedUpdates.last {
            defaults.set(lastLocationID, forKey: locationKey)
            defaults.set(lastHoursData, forKey: forecastKey)
            defaults.set(lastUpdate.place, forKey: placeKey)
            if let currentTemperature = lastUpdate.currentTemperature {
                defaults.set(currentTemperature, forKey: currentTemperatureKey)
                defaults.set(savedAt.timeIntervalSince1970, forKey: currentTemperatureUpdatedKey)
            }
        }
        defaults.set(registryData, forKey: forecastRegistryKey)
        return Set(encodedUpdates.map { $0.2 })
    }

    static func refreshFromStoredForecast() {
        refreshFromStoredForecast(allowImmediateCurrentFrost: false, immediateFrostLocationIDs: nil)
    }

    /// Reconcile persisted forecasts after a background fetch failure.
    /// This lets stale pending alerts expire even when no place produced a new forecast.
    static func reconcileStoredForecastsAndWait() async -> Bool {
        guard !Task.isCancelled else { return false }
        let defaults = UserDefaults.standard
        let globalToken = UUID().uuidString
        defaults.set(globalToken, forKey: globalScheduleTokenKey)
        let registryData = defaults.data(forKey: forecastRegistryKey)
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(registryData)
        guard let registry = decodedRegistry,
              !registry.isEmpty else { return false }
        return await reconcileGlobally(
            registry: registry,
            registrySnapshot: registryData,
            globalToken: globalToken,
            allowImmediateCurrentFrost: false,
            immediateFrostLocationIDs: nil
        )
    }

    private static func refreshFromStoredForecast(allowImmediateCurrentFrost: Bool, immediateFrostLocationIDs: Set<String>?) {
        let defaults = UserDefaults.standard
        // Every new batch invalidates any older batch before it can continue
        // after an asynchronous notification-center operation.
        let globalToken = UUID().uuidString
        defaults.set(globalToken, forKey: globalScheduleTokenKey)
        let registryData = defaults.data(forKey: forecastRegistryKey)
        // Missing data means a new/migrating installation; corrupt data must stop
        // before legacy fallback or orphan cleanup can remove valid alerts.
        let decodedRegistry: [String: WeatherNotificationStoredForecast]? = WeatherWatchRules.decodeForecastRegistry(registryData)
        guard let registry = decodedRegistry else { return }

        if !registry.isEmpty {
            Task {
                await reconcileGlobally(
                    registry: registry,
                    registrySnapshot: registryData,
                    globalToken: globalToken,
                    allowImmediateCurrentFrost: allowImmediateCurrentFrost,
                    immediateFrostLocationIDs: immediateFrostLocationIDs
                )
            }
            return
        }

        // Startup begins this cleanup asynchronously. Do not schedule from the
        // legacy single-place cache while its pending-request snapshot is in flight:
        // those just-created requests would be indistinguishable from legacy orphans
        // and could be removed by the cleanup callback.
        guard !isLegacyCleanupInFlight() else { return }
        WeatherBriefingNotificationScheduler.clearPending()
        defaults.set(0, forKey: "Regnvakt.briefing.scheduledCount")

        // The migration flag is committed only after iOS returns the pending
        // snapshot and the cleanup request is issued.
        let migrationKey = "Regnvakt.notifications.explicitPlaceMonitoringMigration.v1"
        if defaults.bool(forKey: migrationKey) {
            // No registered forecasts means no monitored place currently has a
            // schedulable forecast. Clear orphaned forecast requests only if this
            // batch is still current.
            let registrySnapshot = registryData
            Task {
                let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
                guard (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken,
                      defaults.data(forKey: forecastRegistryKey) == registrySnapshot else { return }
                let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
                defaults.set(0, forKey: scheduledCountKey)
                defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
                defaults.set("Inga bevakade platser med sparad prognos", forKey: scheduleStatusKey)
            }
            return
        }

        // Migrate installations that only have the former single-place cache.
        let storedLocationID = defaults.string(forKey: locationKey) ?? "unknown"
        let token = UUID().uuidString
        defaults.set(token, forKey: scheduleTokenKey + "." + storedLocationID.replacingOccurrences(of: ",", with: "_"))
        if let data = defaults.data(forKey: forecastKey),
           let hours = try? JSONDecoder().decode([HourForecast].self, from: data) {
            let place = defaults.string(forKey: placeKey) ?? "vald plats"
            let temperatureAge = Date().timeIntervalSince1970 - defaults.double(forKey: currentTemperatureUpdatedKey)
            let recentTemperature = temperatureAge >= 0 && temperatureAge <= 2 * 60 * 60
                ? defaults.object(forKey: currentTemperatureKey) as? Int
                : nil
            Task {
                guard (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
                await schedule(place: place, hours: hours, currentTemperature: recentTemperature,
                               token: token, globalToken: globalToken, locationID: storedLocationID)
            }
        } else {
            Task {
                guard (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
                await schedule(place: "vald plats", hours: [], currentTemperature: nil,
                               token: token, globalToken: globalToken, locationID: storedLocationID)
            }
        }
    }

    /// Reconciles every monitored location against one notification-center snapshot.
    /// Only Regnvakt forecast requests are replaced; SMHI and other owners are untouched.
    private static func reconcileGlobally(
        registry: [String: WeatherNotificationStoredForecast],
        registrySnapshot: Data?,
        globalToken: String,
        allowImmediateCurrentFrost: Bool,
        immediateFrostLocationIDs: Set<String>?
    ) async -> Bool {
        let defaults = UserDefaults.standard
        let center = UNUserNotificationCenter.current()
        func isCurrentBatch() -> Bool {
            !Task.isCancelled &&
                (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken &&
                defaults.data(forKey: forecastRegistryKey) == registrySnapshot
        }
        guard isCurrentBatch() else { return false }

        let globallyEnabled = defaults.object(forKey: "Regnvakt.notifications.enabled") as? Bool ?? true
        let authorization = await center.notificationSettings()
        guard isCurrentBatch() else { return false }
        let allowed = authorization.authorizationStatus == .authorized ||
            authorization.authorizationStatus == .provisional ||
            authorization.authorizationStatus == .ephemeral

        // Keep existing briefings pending while allocating capacity. The budget
        // excludes the briefing namespace, and stable identifiers let the later
        // briefing pass replace requests only after higher-priority alerts are armed.
        guard isCurrentBatch() else { return false }

        // A single pending and delivered snapshot is shared by all locations.
        let pending = await center.pendingNotificationRequests()
        guard isCurrentBatch() else { return false }
        let delivered = await center.deliveredNotifications()
        guard isCurrentBatch() else { return false }

        let pendingIDs = pending.map(\.identifier)
        let deliveredIDs = Set(delivered.map { $0.request.identifier })
        // Keep daily frost deduplication in sync in the global path too.
        // The legacy per-location scheduler did this; global reconciliation must
        // remember delivered immediate frost alerts across app launches as well.
        let deliveredFrostAlerts = delivered.map { notification in
            DeliveredCurrentFrostAlert(
                identifier: notification.request.identifier,
                alertDay: notification.request.content.userInfo["alertDay"] as? Date,
                isImmediate: (notification.request.content.userInfo["immediate"] as? Bool) == true &&
                    (notification.request.content.userInfo["watch"] as? String) == "frost"
            )
        }
        let deliveredFrostDays = WeatherNotificationBudget.latestDeliveredCurrentFrostDays(
            alerts: deliveredFrostAlerts,
            registeredLocationIDs: Set(registry.values.map(\.locationID)),
            forecastPrefix: prefix
        )
        for (locationID, alertDay) in deliveredFrostDays {
            let key = currentFrostAlertDayKey + "." + locationID.replacingOccurrences(of: ",", with: "_")
            let previous = defaults.object(forKey: key) as? Date
            if previous.map({ $0 < alertDay }) ?? true {
                defaults.set(alertDay, forKey: key)
            }
        }
        let preserveFrost = defaults.object(forKey: "Regnvakt.notifications.frost") as? Bool ?? true
        let preservedFrostIDs = WeatherNotificationBudget.preservedPendingCurrentFrostIdentifiers(
            pendingIdentifiers: pendingIDs,
            registeredLocationIDs: Set(registry.values.map(\.locationID)),
            isEnabled: preserveFrost,
            forecastPrefix: prefix
        )

        guard globallyEnabled, allowed else {
            let staleIDs = pendingIDs.filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            WeatherBriefingNotificationScheduler.clearPending()
            defaults.set(0, forKey: "Regnvakt.briefing.scheduledCount")
            guard isCurrentBatch() else { return false }
            defaults.set(0, forKey: scheduledCountKey)
            defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
            defaults.set(globallyEnabled
                ? (authorization.authorizationStatus == .denied
                    ? "iPhone blockerar notiser – inga väderaviseringar är schemalagda"
                    : "Notisbehörighet saknas – inga väderaviseringar är schemalagda")
                : "Aviseringar avstängda i Regnvakt", forKey: scheduleStatusKey)
            return false
        }

        var requestsByID: [String: UNNotificationRequest] = [:]
        var candidates: [WeatherNotificationCandidate] = []
        var freshForecastCount = 0
        var staleForecastCount = 0
        var staleLocationIDs = Set<String>()
        for stored in registry.values.sorted(by: { $0.locationID < $1.locationID }) {
            guard isCurrentBatch() else { return false }
            let fresh = WeatherWatchRules.isForecastFresh(savedAt: stored.savedAt, now: Date())
            if fresh { freshForecastCount += 1 } else {
                staleForecastCount += 1
                staleLocationIDs.insert(stored.locationID)
            }
            let liveTemperature = allowImmediateCurrentFrost &&
                immediateFrostLocationIDs?.contains(stored.locationID) == true && fresh ? stored.currentTemperature : nil
            let requests = makeRequests(
                place: stored.place,
                hours: fresh ? stored.hours : [],
                currentTemperature: liveTemperature,
                defaults: defaults,
                locationID: stored.locationID
            )
            for request in requests {
                requestsByID[request.identifier] = request
            }
            candidates.append(contentsOf: makeCandidates(
                requests: requests,
                locationID: stored.locationID,
                pendingIdentifiers: Set(pendingIDs)
            ))
        }

        // Existing pending current-frost alerts are preserved even if the
        // refreshed forecast no longer emits a current-frost event.
        // For an older stored forecast, retain only previously scheduled requests
        // with explicit snapshot metadata and a still-future event/trigger.
        let enabledWatchTypes = Set(["rain", "snow", "wind", "thunder", "frost", "ice"].filter {
            defaults.object(forKey: "Regnvakt.notifications.\($0)") as? Bool ?? true
        })
        let stalePendingAlerts = pending.compactMap { request -> PendingForecastAlert? in
            let info = request.content.userInfo
            guard let locationID = registry.values.first(where: {
                request.identifier.hasPrefix(prefix + $0.locationID.replacingOccurrences(of: ",", with: "_") + ".")
            })?.locationID,
            staleLocationIDs.contains(locationID),
            (info["immediate"] as? Bool) != true,
            let watch = info["watch"] as? String,
            let generatedAt = info["forecastSnapshotAt"] as? Date,
            let eventTimestamp = info["forecastEventDate"] as? TimeInterval else { return nil }

            // Forecast alerts are scheduled against an absolute weather-event time.
            // Do not infer a remaining fire time from a time-interval trigger's
            // original delay: that value is not the request's remaining lifetime.
            guard let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger,
                  let nextFireDate = calendarTrigger.nextTriggerDate() else { return nil }
            return PendingForecastAlert(
                identifier: request.identifier, locationID: locationID, watch: watch,
                generatedAt: generatedAt, eventDate: Date(timeIntervalSince1970: eventTimestamp),
                fireDate: nextFireDate
            )
        }
        let preservedStaleForecastIDs = WeatherNotificationBudget.preservablePendingForecastIdentifiers(
            alerts: stalePendingAlerts,
            registeredLocationIDs: Set(registry.values.map(\.locationID)),
            enabledWatchTypes: enabledWatchTypes,
            now: Date()
        )
        let preservedPendingIDs = preservedFrostIDs.union(preservedStaleForecastIDs)
        let availableCapacity = WeatherNotificationBudget.availableForecastCapacity(pendingIdentifiers: pendingIDs)
        let candidateIdentifiers = Set(candidates.map(\.identifier))
        let selectionCapacity = WeatherNotificationBudget.selectionCapacity(
            availableCapacity: availableCapacity,
            preservedPendingIdentifiers: preservedPendingIDs,
            candidateIdentifiers: candidateIdentifiers
        )
        let selectedIDs = WeatherNotificationBudget.select(
            candidates: candidates,
            capacity: selectionCapacity,
            deliveredIdentifiers: deliveredIDs
        )
        let plan = WeatherNotificationReconciliationPlan.make(
            selectedIdentifiers: selectedIDs,
            pendingIdentifiers: pendingIDs,
            deliveredIdentifiers: deliveredIDs,
            preservedPendingIdentifiers: preservedPendingIDs,
            forecastPrefix: prefix
        )

        guard isCurrentBatch() else { return false }
        center.removePendingNotificationRequests(withIdentifiers: plan.pendingIdentifiersToRemove)

        var schedulingFailureCount = 0
        var firstSchedulingError: String?
        for identifier in plan.identifiersToAdd {
            guard isCurrentBatch(), let request = requestsByID[identifier] else { return false }
            do {
                try await center.add(request)
                // A newer reconciliation may have taken its pending snapshot
                // while this add was suspended. If this batch became obsolete,
                // immediately reconcile the latest registry again so this late
                // add cannot remain as an orphan outside the newer snapshot.
                guard isCurrentBatch() else {
                    // Remove the late request only while this batch still owns
                    // the registry generation. If a newer batch superseded it,
                    // start a fresh reconciliation: its pending snapshot may have
                    // been taken before iOS accepted this late request.
                    let sameGeneration =
                        (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken &&
                        defaults.data(forKey: forecastRegistryKey) == registrySnapshot
                    switch WeatherWatchRules.lateNotificationAddRecovery(sameGeneration: sameGeneration) {
                    case .removeLateRequest:
                        center.removePendingNotificationRequests(withIdentifiers: [identifier])
                    case .reconcileCurrentRegistry:
                        // Even a cancelled batch must trigger recovery when a newer
                        // generation may have snapshotted pending requests too early.
                        refreshFromStoredForecast()
                    }
                    return false
                }
                // Persist the current-frost daily deduplication as soon as iOS
                // accepts the immediate request. Relying only on delivered
                // notifications allows a foreground refresh to re-arm the same
                // alert if iOS has already cleared it from Notification Center.
                let info = request.content.userInfo
                if (info["immediate"] as? Bool) == true,
                   (info["watch"] as? String) == "frost",
                   let alertDay = info["alertDay"] as? Date,
                   let locationID = registry.values.first(where: { request.identifier.hasPrefix(
                       prefix + $0.locationID.replacingOccurrences(of: ",", with: "_") + "."
                   ) })?.locationID {
                    let key = currentFrostAlertDayKey + "." + locationID.replacingOccurrences(of: ",", with: "_")
                    let previous = defaults.object(forKey: key) as? Date
                    if previous.map({ $0 < alertDay }) ?? true {
                        defaults.set(alertDay, forKey: key)
                    }
                }
            } catch {
                guard isCurrentBatch() else { return false }
                schedulingFailureCount += 1
                if firstSchedulingError == nil {
                    firstSchedulingError = error.localizedDescription
                }
            }
            guard isCurrentBatch() else { return false }
        }

        let finalPending = await center.pendingNotificationRequests()
        guard isCurrentBatch() else { return false }
        let briefingCount = await WeatherBriefingNotificationScheduler.reconcile(
            forecast: preferredBriefingForecast(from: registry),
            notificationsEnabled: globallyEnabled,
            authorizationStatus: authorization.authorizationStatus,
            now: Date(),
            isCurrent: { isCurrentBatch() }
        )
        guard isCurrentBatch() else { return false }
        defaults.set(briefingCount, forKey: "Regnvakt.briefing.scheduledCount")
        let finalCount = finalPending.filter { $0.identifier.hasPrefix(prefix) }.count
        defaults.set(finalCount, forKey: scheduledCountKey)
        defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
        let outcome: String
        if schedulingFailureCount > 0 {
            let detail = firstSchedulingError.map { ": \($0)" } ?? ""
            outcome = "\(schedulingFailureCount) väderavisering(ar) kunde inte schemaläggas\(detail)"
        } else if finalCount == 0 {
            outcome = "Inga kommande vädernotiser schemalagda"
        } else {
            outcome = "\(finalCount) väderavisering(ar) schemalagda i iPhone"
        }
        let diagnostics = "\(registry.count) bevakade platser • \(freshForecastCount) färska prognoser • \(staleForecastCount) för gamla prognoser • \(candidates.count) riskhändelser • \(selectedIDs.count) valda"
        defaults.set("\(outcome) • \(diagnostics)", forKey: scheduleStatusKey)
        return isCurrentBatch()
    }

    private static func preferredBriefingForecast(
        from registry: [String: WeatherNotificationStoredForecast]
    ) -> WeatherNotificationStoredForecast? {
        guard !registry.isEmpty else { return nil }
        if let placesData = UserDefaults.standard.data(forKey: "Regnvakt.savedPlaces.v1"),
           let places = try? JSONDecoder().decode([SavedWeatherPlace].self, from: placesData),
           let favorite = places.first(where: \.isFavorite) {
            let locationID = String(format: "%.4f,%.4f", favorite.latitude, favorite.longitude)
            if let forecast = registry[locationID] { return forecast }
        }
        return registry.values.sorted {
            $0.place.localizedStandardCompare($1.place) == .orderedAscending
        }.first
    }

    static func removeAll() {
        // This scheduler owns Regnvakt forecast alerts and its two scheduled briefings.
        // SMHI cleanup must remain explicit in SMHIWarningService / notification settings.
        // Capture a generation so delayed callbacks cannot erase requests created
        // by a newer refresh after this full cleanup was superseded.
        let defaults = UserDefaults.standard
        let cleanupToken = UUID().uuidString
        defaults.set(cleanupToken, forKey: globalScheduleTokenKey)
        let center = UNUserNotificationCenter.current()
        WeatherBriefingNotificationScheduler.clearPending()
        defaults.set(0, forKey: "Regnvakt.briefing.scheduledCount")
        center.getPendingNotificationRequests { requests in
            guard defaults.string(forKey: globalScheduleTokenKey) == cleanupToken else { return }
            let ids = WeatherNotificationBudget.forecastIdentifiers(in: requests.map(\.identifier), forecastPrefix: prefix)
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
        center.getDeliveredNotifications { notifications in
            guard defaults.string(forKey: globalScheduleTokenKey) == cleanupToken else { return }
            let ids = WeatherNotificationBudget.forecastIdentifiers(in: notifications.map { $0.request.identifier }, forecastPrefix: prefix)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    static func removeNotifications(latitude: Double, longitude: Double) {
        let rawLocationID = String(format: "%.4f,%.4f", latitude, longitude)
        let locationID = rawLocationID.replacingOccurrences(of: ",", with: "_")
        let defaults = UserDefaults.standard

        // Commit the registry removal and invalidate every batch that may still
        // contain this location before any notification-center await occurs.
        defaults.set(UUID().uuidString, forKey: scheduleTokenKey + "." + locationID)
        if let data = defaults.data(forKey: forecastRegistryKey) {
            // Do not continue with destructive cleanup when persisted state is
            // unreadable; the registry is the source of truth for all places.
            guard var registry = try? JSONDecoder().decode([String: WeatherNotificationStoredForecast].self, from: data) else { return }
            registry = WeatherWatchRules.removingForecastLocation(rawLocationID, from: registry)
            guard let updated = try? JSONEncoder().encode(registry) else { return }
            defaults.set(updated, forKey: forecastRegistryKey)
        }
        let removalToken = UUID().uuidString
        defaults.set(removalToken, forKey: globalScheduleTokenKey)

        let center = UNUserNotificationCenter.current()
        Task {
            // Finish cleanup before starting the replacement global batch. This
            // avoids an old callback deleting a newly scheduled request that
            // reuses the same stable identifier after a rapid re-add.
            let pending = await center.pendingNotificationRequests()
            guard defaults.string(forKey: globalScheduleTokenKey) == removalToken else { return }
            let pendingIDs = WeatherNotificationBudget.forecastIdentifiers(
                for: rawLocationID,
                in: pending.map(\.identifier),
                forecastPrefix: prefix
            )
            center.removePendingNotificationRequests(withIdentifiers: pendingIDs)

            let delivered = await center.deliveredNotifications()
            // A rapid re-add of the same coordinates must retain delivered alerts:
            // the next global reconciliation uses them to restore frost deduplication.
            // A newer batch for another location may supersede this cleanup, but
            // removal is still safe while this location remains absent from registry.
            let latestRegistryData = defaults.data(forKey: forecastRegistryKey)
            let latestRegistry: [String: WeatherNotificationStoredForecast]
            if let latestRegistryData {
                // A missing registry is a valid empty/migrating state, but a
                // malformed registry cannot prove that this location is absent.
                // Fail closed rather than deleting delivered alerts on bad state.
                guard let decoded = try? JSONDecoder().decode(
                    [String: WeatherNotificationStoredForecast].self,
                    from: latestRegistryData
                ) else { return }
                latestRegistry = decoded
            } else {
                latestRegistry = [:]
            }
            guard latestRegistry[rawLocationID] == nil else { return }
            let deliveredIDs = WeatherNotificationBudget.forecastIdentifiers(
                for: rawLocationID,
                in: delivered.map { $0.request.identifier },
                forecastPrefix: prefix
            )
            center.removeDeliveredNotifications(withIdentifiers: deliveredIDs)

            guard defaults.string(forKey: globalScheduleTokenKey) == removalToken else { return }
            refreshFromStoredForecast()
        }
    }

    static func clearLegacyWeatherNotificationsOnce() {
        let key = "Regnvakt.notifications.explicitPlaceMonitoringMigration.v1"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }

        let registrySnapshot = defaults.data(forKey: forecastRegistryKey)
        let registry: [String: WeatherNotificationStoredForecast]
        if let registrySnapshot {
            // An unreadable registry cannot safely identify legacy requests.
            // Leave notifications untouched and allow a later healthy launch to retry.
            guard let decoded = try? JSONDecoder().decode([String: WeatherNotificationStoredForecast].self, from: registrySnapshot) else { return }
            registry = decoded
        } else {
            registry = [:]
        }
        let validPlacePrefixes = registry.values.map {
            prefix + $0.locationID.replacingOccurrences(of: ",", with: "_") + "."
        }
        guard beginLegacyCleanup() else { return }
        // Keep legacy fallback scheduling disabled while the asynchronous
        // notification-center snapshot is in flight. If the process is killed,
        // the next launch retries because the completion flag remains unset.
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            // A place can be added while this asynchronous legacy cleanup is
            // waiting for iOS. Never apply the old prefix snapshot to a newer
            // registry, or its newly scheduled notifications could be deleted.
            guard defaults.data(forKey: forecastRegistryKey) == registrySnapshot else {
                // Keep migration incomplete and retry against the latest registry.
                endLegacyCleanup()
                clearLegacyWeatherNotificationsOnce()
                return
            }
            let ids = requests.map(\.identifier).filter { identifier in
                identifier.hasPrefix(prefix) &&
                    !validPlacePrefixes.contains(where: { identifier.hasPrefix($0) })
            }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            defaults.set(true, forKey: key)
            endLegacyCleanup()
        }
    }

    private static func schedule(place: String, hours: [HourForecast], currentTemperature: Int?, token: String, globalToken: String, locationID: String) async {
        let defaults = UserDefaults.standard
        let center = UNUserNotificationCenter.current()
        let tokenKey = scheduleTokenKey + "." + locationID.replacingOccurrences(of: ",", with: "_")
        let frostDayKey = currentFrostAlertDayKey + "." + locationID.replacingOccurrences(of: ",", with: "_")
        guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
        let globallyEnabled = defaults.object(forKey: "Regnvakt.notifications.enabled") as? Bool ?? true
        guard globallyEnabled else {
            
            let pending = await center.pendingNotificationRequests()
            guard defaults.string(forKey: tokenKey) == token,
                  (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
            let staleIDs = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            // SMHI owns its notification namespace; the master settings handler
            // performs explicit SMHI cleanup when the user disables all alerts.
            defaults.set("Aviseringar avstängda i Regnvakt", forKey: scheduleStatusKey)
            defaults.set(0, forKey: scheduledCountKey)
            defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
            return
        }

        let authorization = await center.notificationSettings()
        guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }

        let allowed = authorization.authorizationStatus == .authorized ||
            authorization.authorizationStatus == .provisional ||
            authorization.authorizationStatus == .ephemeral
        guard allowed else {
            // Remove previously armed weather alerts immediately if permission was revoked.
            let pending = await center.pendingNotificationRequests()
            guard defaults.string(forKey: tokenKey) == token,
                  (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
            let staleIDs = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            let status = authorization.authorizationStatus == .denied
                ? "iPhone blockerar notiser – inga väderaviseringar är schemalagda"
                : "Notisbehörighet saknas – inga väderaviseringar är schemalagda"
            defaults.set(status, forKey: scheduleStatusKey)
            defaults.set(0, forKey: scheduledCountKey)
            defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
            return
        }


        let requests = makeRequests(
            place: place,
            hours: hours,
            currentTemperature: currentTemperature,
            defaults: defaults,
            locationID: locationID
        )

        // Read the notification center once for this scheduling pass. The
        // global reconciler will later lift this same snapshot/selection flow
        // across all registered locations.
        let pending = await center.pendingNotificationRequests()
        guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
        let delivered = await center.deliveredNotifications()
        guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }

        // Temporary per-place capacity remains until the global reconciler is
        // integrated, but candidate ranking now uses the shared pure selector.
        let registryCount: Int
        if let data = defaults.data(forKey: forecastRegistryKey),
           let registry = try? JSONDecoder().decode([String: WeatherNotificationStoredForecast].self, from: data) {
            registryCount = registry.count
        } else {
            registryCount = 1
        }
        let perPlaceLimit = WeatherNotificationBudget.interimPerPlaceLimit(registryCount: registryCount)
        let pendingIdentifiers = Set(pending.map(\.identifier))
        let deliveredIdentifiers = Set(delivered.map { $0.request.identifier })
        let candidates = makeCandidates(
            requests: requests,
            locationID: locationID,
            pendingIdentifiers: pendingIdentifiers
        )
        let selectedIdentifiers = WeatherNotificationBudget.select(
            candidates: candidates,
            capacity: perPlaceLimit,
            deliveredIdentifiers: deliveredIdentifiers
        )
        let requestsByIdentifier = Dictionary(requests.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        let selected = selectedIdentifiers.compactMap { requestsByIdentifier[$0] }

        let locationPrefix = prefix + locationID.replacingOccurrences(of: ",", with: "_") + "."
        // Recover a current-frost alert delivered since the previous refresh,
        // even if the live temperature has warmed and makeEvents no longer
        // emits an immediate event. This prevents a second forecast-frost
        // notification for the same Swedish calendar day.
        let deliveredCurrentFrostDays = delivered.compactMap { notification -> Date? in
            let request = notification.request
            guard request.identifier.hasPrefix(locationPrefix),
                  request.identifier.contains(".frost.current."),
                  (request.content.userInfo["immediate"] as? Bool) == true else { return nil }
            return request.content.userInfo["alertDay"] as? Date
        }
        if let latestDeliveredCurrentFrostDay = deliveredCurrentFrostDays.max() {
            defaults.set(latestDeliveredCurrentFrostDay, forKey: frostDayKey)
        }

        // Keep a current-frost request pending until iOS confirms delivery.
        // A fresh forecast must not cancel an immediate safety alert already queued.
        let preserveCurrentFrost = defaults.object(forKey: "Regnvakt.notifications.frost") as? Bool ?? true

        // Replace pending requests for this location even when their stable
        // identifier is unchanged. Forecast refreshes can revise the event's
        // fire time, probability and wording while retaining the same local hour.
        // Keep a current-frost request armed when no fresh current temperature
        // is available; it must not be silently cancelled by a partial refresh.
        let preservedPendingIDs = Set(pending.map(\.identifier).filter {
            $0.hasPrefix(locationPrefix) && preserveCurrentFrost && $0.contains(".frost.current.")
        })
        let pendingIDsToReplace = pending.map(\.identifier).filter {
            $0.hasPrefix(locationPrefix) && !preservedPendingIDs.contains($0)
        }
        center.removePendingNotificationRequests(withIdentifiers: pendingIDsToReplace)

        // Delivered identifiers are retained as daily/event deduplication.
        // Pending identifiers are deliberately not included: those were just
        // replaced above and should be re-added with the latest forecast data.
        let deliveredIDs = Set(delivered.map { $0.request.identifier })
        for request in selected {
            guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
            let isImmediate = (request.content.userInfo["immediate"] as? Bool) ?? false
            if deliveredIDs.contains(request.identifier) {
                // Deduplicate only after iOS has actually delivered the alert.
                if isImmediate, let alertDay = request.content.userInfo["alertDay"] as? Date {
                    defaults.set(alertDay, forKey: frostDayKey)
                }
                continue
            }
            if preservedPendingIDs.contains(request.identifier) {
                // Keep the original near-immediate trigger and stable identifier.
                continue
            }
            do {
                try await center.add(request)
                guard defaults.string(forKey: tokenKey) == token,
                      (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else {
                    center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                    return
                }
                // Enqueueing is not delivery. The daily marker is set only
                // when this identifier appears in deliveredNotifications().
            } catch {
                // A failed add from an obsolete per-location task must not
                // overwrite status written by a newer refresh/reconciliation.
                guard defaults.string(forKey: tokenKey) == token,
                      (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
                defaults.set("Fel vid schemaläggning: \(error.localizedDescription)", forKey: scheduleStatusKey)
            }
        }
        let finalPending = await center.pendingNotificationRequests()
        guard defaults.string(forKey: tokenKey) == token,
              (defaults.string(forKey: globalScheduleTokenKey) ?? "initial") == globalToken else { return }
        let finalCount = finalPending.filter { $0.identifier.hasPrefix(prefix) }.count
        defaults.set(finalCount, forKey: scheduledCountKey)
        defaults.set(Date().timeIntervalSince1970, forKey: scheduleUpdatedKey)
        if defaults.string(forKey: scheduleStatusKey)?.hasPrefix("Fel vid schemaläggning:") != true {
            defaults.set(finalCount == 0
                ? "Inga framtida risker passerade aviseringsgränserna"
                : "\(finalCount) väderavisering(ar) schemalagda i iPhone", forKey: scheduleStatusKey)
        }
    }

    /// Converts one stored forecast into stable notification requests.
    /// Kept separate from scheduling so the global reconciler can build one
    /// candidate pool across every monitored location.
    private static func makeRequests(
        place: String,
        hours: [HourForecast],
        currentTemperature: Int?,
        defaults: UserDefaults,
        locationID: String
    ) -> [UNNotificationRequest] {
        let frostDayKey = currentFrostAlertDayKey + "." + locationID.replacingOccurrences(of: ",", with: "_")
        let events = makeEvents(hours: hours, currentTemperature: currentTemperature, defaults: defaults, frostDayKey: frostDayKey)
        let lead = defaults.object(forKey: "Regnvakt.notifications.leadMinutes") == nil
            ? 30 : max(0, defaults.integer(forKey: "Regnvakt.notifications.leadMinutes"))
        let quietSetting = defaults.string(forKey: "Regnvakt.notifications.quietHours") ?? "22–07"

        var requests: [UNNotificationRequest] = []
        for event in events {
            let now = Date()
            let plannedFireDate = event.immediate
                ? now.addingTimeInterval(2)
                : event.date.addingTimeInterval(-Double(lead) * 60)
            // Safety-critical frost/ice events must not disappear merely because
            // their lead-time trigger has already passed when a fresh forecast arrives.
            let deliverImmediately = WeatherNotificationBudget.shouldDeliverImmediately(
                alreadyImmediate: event.immediate,
                safetyCritical: event.safetyCritical,
                eventDate: event.date,
                leadMinutes: lead,
                now: now
            )
            // A forecast event inside its lead-time window is still a future event.
            // Arm it for the event time instead of delivering immediately on app launch.
            // Explicit current-frost events remain immediate through event.immediate.
            let fireDate = deliverImmediately
                ? now.addingTimeInterval(2)
                : (event.safetyCritical && plannedFireDate <= now.addingTimeInterval(30)
                    ? event.date
                    : plannedFireDate)
            guard deliverImmediately || fireDate > now.addingTimeInterval(30) else { continue }
            // Frost and ice alerts are safety-critical and intentionally bypass quiet hours.
            guard event.safetyCritical || !WeatherWatchRules.isQuietTime(fireDate, setting: quietSetting) else { continue }

            let content = UNMutableNotificationContent()
            let weatherIcon: String
            switch event.type {
            case "rain": weatherIcon = "🌧️"
            case "snow": weatherIcon = "❄️"
            case "wind": weatherIcon = "💨"
            case "thunder": weatherIcon = "⛈️"
            case "frost": weatherIcon = "🥶"
            case "ice": weatherIcon = "🧊"
            default: weatherIcon = "🌦️"
            }
            let probabilityText = event.body.components(separatedBy: "Sannolikhet ").last?.components(separatedBy: "%").first
            let probability = probabilityText.flatMap { Int($0) }
            let riskLabel: String
            if event.safetyCritical {
                riskLabel = " • Hög risk"
            } else if let probability, probability >= 70 {
                riskLabel = " • Hög sannolikhet"
            } else if let probability, probability >= 50 {
                riskLabel = " • Medelhög sannolikhet"
            } else {
                riskLabel = " • Risk i prognosen"
            }
            content.title = "\(weatherIcon) \(event.title)\(riskLabel)"
            content.body = "\(event.body) • \(place)"
            content.sound = .default
            content.userInfo = ["watch": event.type, "place": place, "locationID": locationID, "safetyCritical": event.safetyCritical, "immediate": deliverImmediately, "alertDay": swedishCalendar.startOfDay(for: event.date), "forecastEventDate": event.date.timeIntervalSince1970, "forecastSnapshotAt": now, "leadMinutes": lead]
            var components = swedishCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            components.timeZone = swedishTimeZone
            let trigger: UNNotificationTrigger
            if deliverImmediately {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            } else {
                trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            }
            let stamp: String
            if deliverImmediately {
                let day = DateFormatter()
                day.calendar = swedishCalendar
                day.timeZone = swedishTimeZone
                day.dateFormat = "yyyyMMdd"
                stamp = day.string(from: swedishCalendar.startOfDay(for: event.date))
            } else if event.type == "frost" {
                // Stable local-day identity: refreshed hourly forecasts must
                // update one frost warning, never create a new alert per hour.
                let day = DateFormatter()
                day.calendar = swedishCalendar
                day.timeZone = swedishTimeZone
                day.dateFormat = "yyyyMMdd"
                stamp = day.string(from: swedishCalendar.startOfDay(for: event.date))
            } else {
                // Forecast feeds can revise the exact timestamp by a few
                // seconds/minutes while still describing the same displayed
                // local-hour event. Key the notification by Swedish local hour
                // so a refresh replaces that event instead of delivering a copy.
                // Include UTC offset so the two real instances of the autumn repeated hour remain distinct.
                stamp = WeatherWatchRules.forecastHourIdentifier(for: event.date)
            }
            let locationToken = locationID.replacingOccurrences(of: ",", with: "_")
            let identifier = prefix + locationToken + "." + event.type + (deliverImmediately ? ".current." : ".") + stamp
            requests.append(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
        return requests
    }

    /// Converts generated requests into pure metadata for global selection.
    /// Pending current-frost requests are marked so the selector can preserve
    /// their original near-immediate trigger rather than recreating them.
    private static func makeCandidates(
        requests: [UNNotificationRequest],
        locationID: String,
        pendingIdentifiers: Set<String>
    ) -> [WeatherNotificationCandidate] {
        requests.map { request in
            let userInfo = request.content.userInfo
            let isImmediate = (userInfo["immediate"] as? Bool) ?? false
            let isFrost = (userInfo["watch"] as? String) == "frost"
            let isImmediateFrost = isImmediate && isFrost
            let fireDate: Date
            if let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger,
               let nextDate = calendarTrigger.nextTriggerDate() {
                fireDate = nextDate
            } else if let intervalTrigger = request.trigger as? UNTimeIntervalNotificationTrigger {
                fireDate = Date().addingTimeInterval(intervalTrigger.timeInterval)
            } else {
                fireDate = Date().addingTimeInterval(2)
            }
            let isPreserved = isImmediateFrost && pendingIdentifiers.contains(request.identifier)
            return WeatherNotificationBudget.makeCandidate(
                identifier: request.identifier,
                locationID: locationID,
                fireDate: fireDate,
                isImmediateFrost: isImmediateFrost,
                isSafetyCritical: (userInfo["safetyCritical"] as? Bool) ?? false,
                isPreservedPendingCurrentFrost: isPreserved
            )
        }
    }

    private static func makeEvents(hours: [HourForecast], currentTemperature: Int?, defaults: UserDefaults, frostDayKey: String) -> [Event] {
        var result: [Event] = []
        var emittedTypes = Set<String>()
        var forecastFrostDays = Set<Date>()
        var lastWetForecastDate: Date?

        // Current frost is a separate, immediate safety alert. It is deduplicated
        // by a stable daily identifier and remains armed across forecast refreshes.
        let now = Date()
        let swedishCalendar = Self.swedishCalendar
        let orderedHours = hours.compactMap { hour -> (HourForecast, Date)? in
            guard let date = hour.date else { return nil }
            return (hour, date)
        }.sorted { $0.1 < $1.1 }
        // Only schedule forecast-driven alerts inside the configured notification horizon.
        // The current-temperature frost check above remains immediate and separate.
        let forecastHorizon = WeatherWatchRules.notificationForecastHorizon(from: now)
        let currentHour = swedishCalendar.component(.hour, from: now)
        let currentFrost = (defaults.object(forKey: "Regnvakt.notifications.frost") as? Bool ?? true)
            && (currentTemperature.map { FrostRiskRules.isFrostRisk(temperature: $0, localHour: currentHour) } ?? false)
        let lastCurrentFrostAlertDay = defaults.object(forKey: frostDayKey) as? Date
        let alreadyAlertedForCurrentFrostToday = lastCurrentFrostAlertDay.map {
            swedishCalendar.isDate($0, inSameDayAs: now)
        } ?? false
        if currentFrost {
            // Seed the transition detector even when today's immediate alert was
            // already delivered, so the same continuous frost episode is not re-armed.
            emittedTypes.insert("frost")
        }
        // A current frost alert and a forecast frost alert must never coexist
        // for the same monitored place and local calendar day. The stored day
        // also covers a previously armed current alert when cached temperature
        // has become stale and currentTemperature is temporarily nil.
        if currentFrost || alreadyAlertedForCurrentFrostToday {
            forecastFrostDays.insert(swedishCalendar.startOfDay(for: now))
        }
        if currentFrost && !alreadyAlertedForCurrentFrostToday {
            result.append(Event(
                type: "frost",
                title: "Frostrisk just nu",
                body: "Den aktuella temperaturen är omkring \(currentTemperature ?? 0)°. Frost kan bildas även utan nederbörd. Detta är en riskbedömning.",
                date: now,
                safetyCritical: true,
                immediate: true
            ))
        }

        for (hour, date) in orderedHours {
            guard date > now, date <= forecastHorizon else { continue }

            let condition = hour.condition.lowercased()
            let isRain = condition.contains("regn") || condition.contains("dugg") || condition.contains("skur")
            let isSnow = condition.contains("snö")
            let isThunder = condition.contains("åska")
            let isFreezingPrecipitation = condition.contains("underkylt")
            let hasPrecipitation = hour.precipitation >= 0.2
            let forecastShowsWetWeather = isRain || isSnow || isFreezingPrecipitation
            let wetNow = hasPrecipitation ||
                (hour.precipitationChance >= 50 && forecastShowsWetWeather)
            let wetWithinThreeHours = wetNow ||
                (lastWetForecastDate.map {
                    let elapsed = date.timeIntervalSince($0)
                    return elapsed >= 0 && elapsed <= 3 * 60 * 60
                } ?? false)
            var active: [Event] = []

            // Rain: notify for a meaningful forecast probability or measurable amount.
            if defaults.object(forKey: "Regnvakt.notifications.rain") as? Bool ?? true,
               WeatherWatchRules.isRainRisk(hour) {
                active.append(Event(type: "rain", title: "Regn väntas",
                    body: "Regn väntas omkring \(hour.time). Sannolikhet \(hour.precipitationChance)%, mängd cirka \(String(format: "%.1f", hour.precipitation)) mm.",
                    date: date, safetyCritical: false))
            }
            // Snow: require either a reasonable probability or measurable snowfall.
            if defaults.object(forKey: "Regnvakt.notifications.snow") as? Bool ?? true,
               WeatherWatchRules.isSnowRisk(hour) {
                active.append(Event(type: "snow", title: "Snöfall väntas",
                    body: "Snöfall väntas omkring \(hour.time). Sannolikhet \(hour.precipitationChance)%.",
                    date: date, safetyCritical: false))
            }
            // Wind: consider both sustained wind and gusts; gusts carry the higher threshold.
            if (defaults.object(forKey: "Regnvakt.notifications.wind") as? Bool ?? true),
               WeatherWatchRules.isWindRisk(hour) {
                active.append(Event(type: "wind", title: "Kraftig vind väntas",
                    body: String(format: "Vind cirka %.0f m/s med byar upp mot %.0f m/s omkring %@.", hour.wind, hour.gust, hour.time),
                    date: date, safetyCritical: false))
            }
            if defaults.object(forKey: "Regnvakt.notifications.thunder") as? Bool ?? true, isThunder {
                active.append(Event(type: "thunder", title: "Åskrisk",
                    body: "Åska finns i prognosen omkring \(hour.time). Kontrollera SMHI:s lokala varningar och sök skydd vid åska.",
                    date: date, safetyCritical: false))
            }

            if defaults.object(forKey: "Regnvakt.notifications.frost") as? Bool ?? true {
                let localHour = swedishCalendar.component(.hour, from: date)
                // Forecast temperatures are whole degrees. A 1°C buffer is used
                // overnight; during daytime, require freezing temperature.
                if FrostRiskRules.isFrostRisk(temperature: hour.temperature, localHour: localHour) {
                    let calendar = swedishCalendar
                    let eventDay = calendar.startOfDay(for: date)
                    // One forecast frost warning per local calendar day and
                    // monitored place. Hourly temperatures can oscillate around
                    // 0–1°C; do not create several near-identical alerts for
                    // the same overnight frost episode.
                    if forecastFrostDays.insert(eventDay).inserted {
                        let today = swedishCalendar.startOfDay(for: Date())
                        let dayOffset = calendar.dateComponents([.day], from: today, to: eventDay).day ?? 99
                        let currentHour = calendar.component(.hour, from: Date())
                        let isTonight = (dayOffset == 0 && (localHour >= 18 || (currentHour < 9 && localHour < 9)))
                            || (dayOffset == 1 && currentHour >= 9 && localHour < 9)
                        let dateLabel = date.formatted(date: .abbreviated, time: .omitted)
                        active.append(Event(
                            type: "frost",
                            title: isTonight ? "Möjlig frostrisk i natt" : "Möjlig frostrisk",
                            body: "Prognosen visar omkring \(hour.temperature)° den \(dateLabel) kl. \(hour.time). Frost kan bildas även utan nederbörd. Detta är en riskprognos, inte en säker händelse.",
                            date: date,
                            safetyCritical: true
                        ))
                    }
                }

                // Ice risk is distinct from frost: moisture must be present now,
                // or have occurred within the previous three forecast hours.
                // Freezing drizzle/rain is treated as wet even at low amounts.
                if hour.temperature <= 1 && (wetWithinThreeHours || isFreezingPrecipitation) {
                    active.append(Event(
                        type: "ice",
                        title: "Möjlig halkrisk",
                        body: "Fukt eller nederbörd kan frysa när temperaturen ligger kring \(hour.temperature)°. Det finns risk för halka – var extra försiktig på vägar och gångbanor.",
                        date: date,
                        safetyCritical: true
                    ))
                }
            }

            // Emit the first *schedulable* alert per risk type. Previously the
            // first matching hour claimed the type before lead-time and quiet-hour
            // filtering in makeRequests. If that first trigger was already in the
            // past, every later hour of the same rain/wind/snow episode was lost.
            // Evaluate the same scheduling gates here before consuming the type.
            let leadMinutes = defaults.object(forKey: "Regnvakt.notifications.leadMinutes") == nil
                ? 30 : max(0, defaults.integer(forKey: "Regnvakt.notifications.leadMinutes"))
            let quietSetting = defaults.string(forKey: "Regnvakt.notifications.quietHours") ?? "22–07"
            // Frost is deduplicated by local calendar day above, not globally
            // by risk type: a frost warning tonight must not suppress tomorrow's.
            // Other risk types still emit only their first schedulable event.
            for event in active where event.type == "frost" || !emittedTypes.contains(event.type) {
                guard WeatherWatchRules.canScheduleForecastEvent(
                    eventDate: event.date,
                    safetyCritical: event.safetyCritical,
                    leadMinutes: leadMinutes,
                    now: now,
                    quietHours: quietSetting
                ) else { continue }
                if event.type != "frost" {
                    emittedTypes.insert(event.type)
                }
                result.append(event)
            }

            if wetNow {
                lastWetForecastDate = date
            }
        }
        return result
    }

}
