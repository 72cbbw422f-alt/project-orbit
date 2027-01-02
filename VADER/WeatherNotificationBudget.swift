import Foundation

/// Pure, deterministic selection for the future global weather-notification
/// reconciliation. Capacity is supplied by the caller after accounting for
/// SMHI and unrelated pending notifications.
enum WeatherNotificationPriority: Int, Comparable {
    case immediateFrost = 0
    case safetyCritical = 1
    case forecast = 2

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct WeatherNotificationCandidate {
    let identifier: String
    let locationID: String
    let fireDate: Date
    let priority: WeatherNotificationPriority
    let isPreservedPendingCurrentFrost: Bool
}


struct WeatherNotificationPendingCounts: Equatable {
    let smhi: Int
    let unrelated: Int
}


struct PendingForecastAlert {
    let identifier: String
    let locationID: String
    let watch: String
    let generatedAt: Date
    let eventDate: Date
    let fireDate: Date
}

struct DeliveredCurrentFrostAlert {
    let identifier: String
    let alertDay: Date?
    let isImmediate: Bool
}

enum WeatherNotificationBudget {
    /// Builds the pure priority metadata shared by request construction and
    /// global selection. Immediate frost is always ranked above other safety
    /// alerts; ordinary forecast alerts remain last.
    static func makeCandidate(
        identifier: String,
        locationID: String,
        fireDate: Date,
        isImmediateFrost: Bool,
        isSafetyCritical: Bool,
        isPreservedPendingCurrentFrost: Bool
    ) -> WeatherNotificationCandidate {
        let priority: WeatherNotificationPriority
        if isImmediateFrost {
            priority = .immediateFrost
        } else if isSafetyCritical {
            priority = .safetyCritical
        } else {
            priority = .forecast
        }
        return WeatherNotificationCandidate(
            identifier: identifier,
            locationID: locationID,
            fireDate: fireDate,
            priority: priority,
            isPreservedPendingCurrentFrost: isPreservedPendingCurrentFrost
        )
    }

    /// Converts a missed lead-time trigger into an immediate local alert only
    /// for safety-critical events. Routine forecast alerts remain scheduled or skipped.
    static func shouldDeliverImmediately(
        alreadyImmediate: Bool,
        safetyCritical: Bool,
        eventDate: Date,
        leadMinutes: Int,
        now: Date,
        minimumLeadTime: TimeInterval = 30
    ) -> Bool {
        // Forecast-derived safety events are future events, even when their
        // configured lead time has passed. They are scheduled at eventDate by
        // the scheduler. Only a separately detected current-risk event is immediate.
        return alreadyImmediate
    }

    /// Conservative Regnvakt app policy, not an iOS platform limit.
    /// The reserve is additional headroom after counting already-pending
    /// SMHI and unrelated notifications.
    static let totalPendingBudget = 52
    static let reservedHeadroom = 8

    /// Temporary safety guard for the legacy per-location scheduler.
    /// This prevents the old minimum-one rule from exceeding the app's
    /// forecast allocation when more than 44 locations are monitored.
    /// It is not a substitute for global candidate selection.
    static func interimPerPlaceLimit(registryCount: Int) -> Int {
        guard registryCount > 0 else { return 0 }
        let baseForecastCapacity = availableForecastCapacity(
            totalBudget: totalPendingBudget,
            reservedHeadroom: reservedHeadroom,
            pendingSMHI: 0,
            pendingUnrelated: 0
        )
        return min(8, baseForecastCapacity / registryCount)
    }

    /// Classifies one pending-notification snapshot. Forecast-owned requests are
    /// deliberately excluded because reconciliation replaces that namespace;
    /// SMHI and every other owner continue consuming shared pending capacity.
    static func countExternalPendingRequests(
        identifiers: [String],
        forecastPrefix: String = "regnvakt.weather.",
        smhiPrefix: String = "smhi."
    ) -> WeatherNotificationPendingCounts {
        var smhi = 0
        var unrelated = 0
        for identifier in identifiers {
            if identifier.hasPrefix(forecastPrefix) {
                continue
            } else if identifier.hasPrefix(smhiPrefix) {
                smhi += 1
            } else {
                unrelated += 1
            }
        }
        return WeatherNotificationPendingCounts(smhi: smhi, unrelated: unrelated)
    }

    /// Calculates how many new forecast requests may be added under the app's
    /// conservative budget. The reserve is headroom in addition to requests
    /// already pending in the SMHI and unrelated namespaces.
    static func availableForecastCapacity(
        totalBudget: Int,
        reservedHeadroom: Int,
        pendingSMHI: Int,
        pendingUnrelated: Int
    ) -> Int {
        max(
            0,
            max(0, totalBudget) -
                max(0, reservedHeadroom) -
                max(0, pendingSMHI) -
                max(0, pendingUnrelated)
        )
    }

    /// Remaining low-priority briefing slots after higher-priority weather alerts
    /// have been selected. Existing briefings are replaced and do not consume their
    /// own allocation; weather, SMHI, unrelated requests and reserved headroom do.
    static func availableBriefingCapacity(
        pendingIdentifiers: [String],
        briefingPrefix: String = "regnvakt.briefing.",
        forecastPrefix: String = "regnvakt.weather.",
        smhiPrefix: String = "smhi."
    ) -> Int {
        let withoutBriefings = pendingIdentifiers.filter { !$0.hasPrefix(briefingPrefix) }
        let external = countExternalPendingRequests(
            identifiers: withoutBriefings,
            forecastPrefix: forecastPrefix,
            smhiPrefix: smhiPrefix
        )
        let weatherCount = withoutBriefings.filter { $0.hasPrefix(forecastPrefix) }.count
        return max(
            0,
            totalPendingBudget - reservedHeadroom - external.smhi - external.unrelated - weatherCount
        )
    }

    /// Derives the global forecast allocation from one pending-request snapshot.
    /// Forecast-owned identifiers are excluded because reconciliation replaces them;
    /// SMHI and unrelated pending requests reduce the available capacity.
    static func availableForecastCapacity(pendingIdentifiers: [String]) -> Int {
        let external = countExternalPendingRequests(identifiers: pendingIdentifiers)
        return availableForecastCapacity(
            totalBudget: totalPendingBudget,
            reservedHeadroom: reservedHeadroom,
            pendingSMHI: external.smhi,
            pendingUnrelated: external.unrelated
        )
    }

    /// Identifies pending immediate-frost requests that may survive a global
    /// reconciliation. A request is preserved only while its exact monitored
    /// location remains registered and the frost watch is enabled.
    static func preservedPendingCurrentFrostIdentifiers(
        pendingIdentifiers: [String],
        registeredLocationIDs: Set<String>,
        isEnabled: Bool,
        forecastPrefix: String = "regnvakt.weather."
    ) -> Set<String> {
        guard isEnabled, !registeredLocationIDs.isEmpty else { return [] }
        let registeredPrefixes = registeredLocationIDs.map {
            forecastPrefix + $0.replacingOccurrences(of: ",", with: "_") + "."
        }
        return Set(pendingIdentifiers.filter { identifier in
            identifier.contains(".frost.current.") &&
                registeredPrefixes.contains(where: { identifier.hasPrefix($0) })
        })
    }

    /// Finds the latest delivered immediate-frost day for each still-registered location.
    /// Delivered alerts are the source of truth after a foreground/global reconciliation;
    /// a queued request alone must not mark the day as already alerted.
    static func latestDeliveredCurrentFrostDays(
        alerts: [DeliveredCurrentFrostAlert],
        registeredLocationIDs: Set<String>,
        forecastPrefix: String = "regnvakt.weather."
    ) -> [String: Date] {
        var latestByLocation: [String: Date] = [:]
        for locationID in registeredLocationIDs {
            let locationPrefix = forecastPrefix + locationID.replacingOccurrences(of: ",", with: "_") + ".frost.current."
            for alert in alerts where alert.isImmediate && alert.identifier.hasPrefix(locationPrefix) {
                guard let alertDay = alert.alertDay else { continue }
                if latestByLocation[locationID].map({ $0 < alertDay }) ?? true {
                    latestByLocation[locationID] = alertDay
                }
            }
        }
        return latestByLocation
    }

    /// Selects every identifier owned by the Regnvakt forecast scheduler.
    /// SMHI and unrelated notification namespaces are intentionally excluded.
    static func forecastIdentifiers(
        in identifiers: [String],
        forecastPrefix: String = "regnvakt.weather."
    ) -> [String] {
        identifiers.filter { $0.hasPrefix(forecastPrefix) }
    }

    /// Selects only this location's Regnvakt forecast identifiers.
    /// The trailing separator prevents coordinate-prefix collisions (e.g. 60_10
    /// must not match a location whose identifier begins with 60_100).
    static func forecastIdentifiers(
        for locationID: String,
        in identifiers: [String],
        forecastPrefix: String = "regnvakt.weather."
    ) -> [String] {
        let normalizedID = locationID.replacingOccurrences(of: ",", with: "_")
        let locationPrefix = forecastPrefix + normalizedID + "."
        return identifiers.filter { $0.hasPrefix(locationPrefix) }
    }


    /// Keeps an already-armed forecast alert only while its source forecast is
    /// within a short grace window and both its event and delivery time remain ahead.
    /// Missing metadata is deliberately rejected so legacy requests cannot live forever.
    static func preservablePendingForecastIdentifiers(
        alerts: [PendingForecastAlert],
        registeredLocationIDs: Set<String>,
        enabledWatchTypes: Set<String>,
        now: Date,
        maximumForecastAge: TimeInterval = 4 * 60 * 60
    ) -> Set<String> {
        guard maximumForecastAge >= 0 else { return [] }
        return Set(alerts.compactMap { alert in
            let age = now.timeIntervalSince(alert.generatedAt)
            let locationToken = alert.locationID.replacingOccurrences(of: ",", with: "_")
            let expectedIdentifierPrefix = "regnvakt.weather.\(locationToken).\(alert.watch)."
            guard !alert.identifier.isEmpty,
                  alert.identifier.hasPrefix(expectedIdentifierPrefix),
                  registeredLocationIDs.contains(alert.locationID),
                  enabledWatchTypes.contains(alert.watch),
                  age >= 0, age <= maximumForecastAge,
                  alert.eventDate > now,
                  alert.fireDate > now else { return nil }
            return alert.identifier
        })
    }

    /// Reserves shared capacity for already-pending current-frost requests
    /// that are not represented in the freshly generated candidate pool.
    /// Those requests are preserved by the reconciliation plan and must still
    /// consume budget so new alerts cannot overfill the app's queue policy.
    static func selectionCapacity(
        availableCapacity: Int,
        preservedPendingIdentifiers: Set<String>,
        candidateIdentifiers: Set<String>
    ) -> Int {
        let unrepresentedPreserved = preservedPendingIdentifiers.subtracting(candidateIdentifiers).count
        return max(0, max(0, availableCapacity) - unrepresentedPreserved)
    }

    /// Returns stable identifiers in delivery priority order.
    ///
    /// Existing pending current-frost requests are retained even if they
    /// already exceed the supplied capacity: this selector must never silently
    /// cancel an already armed safety alert to satisfy a forecast budget.
    /// Delivered identifiers are excluded unless they are also explicitly
    /// preserved pending requests (a defensive guard for inconsistent input).
    static func select(
        candidates: [WeatherNotificationCandidate],
        capacity: Int,
        deliveredIdentifiers: Set<String> = []
    ) -> [String] {
        let ordered = candidates.sorted(by: comesBefore)
        var seen = Set<String>()
        var preserved: [WeatherNotificationCandidate] = []
        var eligible: [WeatherNotificationCandidate] = []

        for candidate in ordered {
            guard !candidate.identifier.isEmpty,
                  seen.insert(candidate.identifier).inserted else { continue }
            if candidate.isPreservedPendingCurrentFrost {
                preserved.append(candidate)
            } else if !deliveredIdentifiers.contains(candidate.identifier) {
                eligible.append(candidate)
            }
        }

        let remainingCapacity = max(0, capacity - preserved.count)
        return (preserved + eligible.prefix(remainingCapacity)).map(\.identifier)
    }

    private static func comesBefore(
        _ lhs: WeatherNotificationCandidate,
        _ rhs: WeatherNotificationCandidate
    ) -> Bool {
        if lhs.isPreservedPendingCurrentFrost != rhs.isPreservedPendingCurrentFrost {
            return lhs.isPreservedPendingCurrentFrost
        }
        if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
        if lhs.fireDate != rhs.fireDate { return lhs.fireDate < rhs.fireDate }
        if lhs.locationID != rhs.locationID { return lhs.locationID < rhs.locationID }
        return lhs.identifier < rhs.identifier
    }
}

/// Pure reconciliation plan for a single global notification-center snapshot.
/// Non-preserved forecast requests are replaced so refreshed wording and
/// trigger dates take effect; preserved current-frost requests remain untouched.
struct WeatherNotificationReconciliationPlan: Equatable {
    let preservedPendingIdentifiers: [String]
    let pendingIdentifiersToRemove: [String]
    let identifiersToAdd: [String]

    static func make(
        selectedIdentifiers: [String],
        pendingIdentifiers: [String],
        deliveredIdentifiers: Set<String>,
        preservedPendingIdentifiers: Set<String>,
        forecastPrefix: String = "regnvakt.weather."
    ) -> WeatherNotificationReconciliationPlan {
        let pendingForecast = Set(pendingIdentifiers.filter { $0.hasPrefix(forecastPrefix) })
        let preserved = pendingForecast.intersection(preservedPendingIdentifiers).sorted()
        let preservedSet = Set(preserved)
        let toRemove = pendingForecast.subtracting(preservedSet).sorted()

        var seen = Set<String>()
        let toAdd = selectedIdentifiers.filter { identifier in
            identifier.hasPrefix(forecastPrefix) &&
                !preservedSet.contains(identifier) &&
                !deliveredIdentifiers.contains(identifier) &&
                seen.insert(identifier).inserted
        }

        return WeatherNotificationReconciliationPlan(
            preservedPendingIdentifiers: preserved,
            pendingIdentifiersToRemove: toRemove,
            identifiersToAdd: toAdd
        )
    }
}
