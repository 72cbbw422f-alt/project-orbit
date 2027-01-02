import Foundation
import UserNotifications

/// Narrow queue boundary for briefing scheduling. The app scheduler owns only its
/// two briefing identifiers; other notification namespaces remain untouched.
protocol WeatherBriefingNotificationQueue {
    func pendingRequests() async -> [UNNotificationRequest]
    func addRequest(_ request: UNNotificationRequest) async throws
    func removePendingRequests(withIdentifiers identifiers: [String])
}

struct SystemWeatherBriefingNotificationQueue: WeatherBriefingNotificationQueue {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func pendingRequests() async -> [UNNotificationRequest] {
        await center.pendingNotificationRequests()
    }

    func addRequest(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

struct WeatherBriefingQueueReconcileOutcome: Equatable {
    let addedCount: Int
    let failureCount: Int
    let attemptedIdentifiers: Set<String>
    let removedIdentifiers: [String]
    let aborted: Bool
}

enum WeatherBriefingNotificationQueueReconciler {
    /// Replaces stable IDs first, then removes only obsolete IDs after the batch
    /// is still current. Failed adds remain attempted so their previous request
    /// is retained by the cleanup policy.
    static func apply(
        requests: [UNNotificationRequest],
        pendingIdentifiers: [String],
        queue: any WeatherBriefingNotificationQueue,
        isCurrent: () -> Bool
    ) async -> WeatherBriefingQueueReconcileOutcome {
        guard isCurrent() else {
            return .init(addedCount: 0, failureCount: 0, attemptedIdentifiers: [],
                         removedIdentifiers: [], aborted: true)
        }

        var added = 0
        var failures = 0
        var attempted = Set<String>()

        for request in requests {
            guard isCurrent() else {
                return .init(addedCount: added, failureCount: failures,
                             attemptedIdentifiers: attempted, removedIdentifiers: [], aborted: true)
            }
            attempted.insert(request.identifier)
            do {
                try await queue.addRequest(request)
                added += 1
            } catch {
                failures += 1
            }
        }

        guard isCurrent() else {
            return .init(addedCount: added, failureCount: failures,
                         attemptedIdentifiers: attempted, removedIdentifiers: [], aborted: true)
        }

        let obsolete = WeatherBriefingSchedulePolicy.obsoleteBriefingIdentifiers(
            pendingIdentifiers: pendingIdentifiers,
            attemptedIdentifiers: attempted
        )
        if !obsolete.isEmpty {
            queue.removePendingRequests(withIdentifiers: obsolete)
        }
        return .init(addedCount: added, failureCount: failures,
                     attemptedIdentifiers: attempted, removedIdentifiers: obsolete, aborted: false)
    }
}
