import SwiftUI
import BackgroundTasks
import UserNotifications
import UIKit

/// Makes BGTask completion idempotent when normal completion races expiration.
private final class BackgroundRefreshCompletion {
    private let lock = NSLock()
    private var hasCompleted = false

    @discardableResult
    func finish(_ task: BGAppRefreshTask, success: Bool) -> Bool {
        lock.lock()
        guard !hasCompleted else {
            lock.unlock()
            return false
        }
        hasCompleted = true
        lock.unlock()
        task.setTaskCompleted(success: success)
        return true
    }
}

@MainActor
final class RegnvaktAppDelegate: NSObject, UIApplicationDelegate {
    private static let weatherRefreshIdentifier = "app.walnut8211.vadra.weather-refresh"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = RegnvaktNotificationDelegate.shared
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.weatherRefreshIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handle(refreshTask)
        }
        scheduleNextWeatherRefresh()
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        scheduleNextWeatherRefresh()
    }

    /// Keeps the BGAppRefresh request aligned with the user's active weather watches.
    /// The persisted UUID intersection is used so stale IDs cannot keep background work alive.
    static func reconcileWeatherRefreshRequest() {
        let defaults = UserDefaults.standard
        let savedPlaces = (try? JSONDecoder().decode(
            [SavedWeatherPlace].self,
            from: defaults.data(forKey: "Regnvakt.savedPlaces.v1") ?? Data()
        )) ?? []
        let monitoredIDs = Set(
            (defaults.array(forKey: "Regnvakt.monitoredPlaces.v1") as? [String] ?? [])
                .compactMap(UUID.init(uuidString:))
        )
        let hasActiveWatch = savedPlaces.contains { monitoredIDs.contains($0.id) }

        guard hasActiveWatch else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: weatherRefreshIdentifier)
            defaults.removeObject(forKey: "Regnvakt.backgroundRefresh.earliestAt")
            defaults.set("Ingen aktiva vädervakter – bakgrundsuppdatering pausad", forKey: "Regnvakt.backgroundRefresh.status")
            return
        }

        let request = BGAppRefreshTaskRequest(identifier: weatherRefreshIdentifier)
        let earliestDate = Date(timeIntervalSinceNow: 30 * 60)
        request.earliestBeginDate = earliestDate
        defaults.set(Date().timeIntervalSince1970, forKey: "Regnvakt.backgroundRefresh.requestedAt")
        defaults.set(earliestDate.timeIntervalSince1970, forKey: "Regnvakt.backgroundRefresh.earliestAt")
        do {
            try BGTaskScheduler.shared.submit(request)
            defaults.set("Begäran registrerad hos iOS", forKey: "Regnvakt.backgroundRefresh.status")
        } catch {
            defaults.set("iOS avvisade begäran: \(error.localizedDescription)", forKey: "Regnvakt.backgroundRefresh.status")
        }
    }

    private func scheduleNextWeatherRefresh() {
        Self.reconcileWeatherRefreshRequest()
    }

    private func handle(_ task: BGAppRefreshTask) {
        let defaults = UserDefaults.standard
        defaults.set(Date().timeIntervalSince1970, forKey: "Regnvakt.backgroundRefresh.startedAt")
        // Queue the next opportunity first; this method also writes a scheduling
        // status, which must not overwrite the active-run status below.
        scheduleNextWeatherRefresh()
        defaults.set("Bakgrundsuppdatering körs", forKey: "Regnvakt.backgroundRefresh.status")
        let completion = BackgroundRefreshCompletion()
        let refresh = Task { @MainActor in
            let succeeded = await WeatherViewModel.refreshMonitoredForecastsInBackground()
            let expired = Task.isCancelled
            let didComplete = completion.finish(task, success: succeeded && !expired)
            if didComplete {
                defaults.set(Date().timeIntervalSince1970, forKey: "Regnvakt.backgroundRefresh.completedAt")
                defaults.set(expired ? "Avbruten av iOS tidsgräns" : (succeeded ? "Prognos hämtad och vakter uppdaterade" : "Ingen prognos kunde uppdateras"), forKey: "Regnvakt.backgroundRefresh.status")
            }
        }
        task.expirationHandler = {
            refresh.cancel()
            // Complete immediately when iOS revokes the execution window. The
            // async work may take time to observe cancellation while suspended
            // in URLSession or UserNotifications.
            if completion.finish(task, success: false) {
                defaults.set(Date().timeIntervalSince1970, forKey: "Regnvakt.backgroundRefresh.completedAt")
                defaults.set("Avbruten av iOS tidsgräns", forKey: "Regnvakt.backgroundRefresh.status")
            }
        }
    }
}

@MainActor
final class RegnvaktNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RegnvaktNotificationDelegate()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let route = WeatherWatchRules.notificationRoute(fromUserInfo: userInfo) {
            // Persist before publishing: on a cold launch SwiftUI may not yet
            // have installed ContentView's NotificationCenter subscription.
            NotificationRouteStore.save(locationID: route.locationID, place: route.place)
            NotificationCenter.default.post(
                name: .regnvaktOpenWeatherPlace,
                object: nil,
                userInfo: ["locationID": route.locationID, "place": route.place]
            )
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        let watch = userInfo["watch"] as? String ?? ""

        // Routine forecast notices remain in Notification Center without interrupting the user.
        if watch == "smhi" {
            let shouldPresent = SMHIWarningNotificationPolicy.shouldPresentInForeground(
                level: userInfo["level"] as? String ?? "",
                severityRank: userInfo["severityRank"] as? Int ?? 0,
                scheduledAt: userInfo["scheduledAt"] as? TimeInterval ?? 0,
                start: userInfo["start"] as? String ?? "",
                end: userInfo["end"] as? String ?? "",
                now: Date(),
                isScheduledStart: (userInfo["deliveryMode"] as? String) == "scheduledStart"
            )
            completionHandler(shouldPresent ? [.banner, .sound, .list] : [])
            return
        }

        let isSafetyCritical = (userInfo["safetyCritical"] as? Bool) ?? false
        completionHandler(isSafetyCritical ? [.banner, .sound, .list] : [])
    }
}

@main
struct VADERApp: App {
    @UIApplicationDelegateAdaptor(RegnvaktAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView().preferredColorScheme(.dark)
        }
    }
}


extension Notification.Name {
    static let regnvaktOpenWeatherPlace = Notification.Name("Regnvakt.openWeatherPlace")
}


/// Holds a notification destination until the SwiftUI root view is ready.
/// UserDefaults is used only as a tiny hand-off across app-launch timing.
enum NotificationRouteStore {
    private static let key = "Regnvakt.pendingNotificationRoute.v1"

    static func save(locationID: String, place: String) {
        UserDefaults.standard.set(
            ["locationID": locationID, "place": place],
            forKey: key
        )
    }

    static func consume() -> (locationID: String, place: String)? {
        guard let route = UserDefaults.standard.dictionary(forKey: key) else { return nil }
        let payload = Dictionary(uniqueKeysWithValues: route.map {
            (AnyHashable($0.key), $0.value)
        })
        guard let validated = WeatherWatchRules.notificationRoute(fromUserInfo: payload) else {
            // Discard malformed or stale persisted payloads rather than leaving
            // them to be retried on every subsequent cold launch.
            UserDefaults.standard.removeObject(forKey: key)
            return nil
        }
        UserDefaults.standard.removeObject(forKey: key)
        return validated
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
