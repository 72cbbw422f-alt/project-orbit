import Foundation
import WatchConnectivity

/// Sends the current iPhone forecast to the paired Regnvakt watch app.
/// The watch keeps the last received payload for offline viewing.
final class RegnvaktWatchBridge: NSObject, WCSessionDelegate {
    static let shared = RegnvaktWatchBridge()

    private let payloadLock = NSLock()
    private var latestPayloadData: Data?

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func update(snapshot: WeatherSnapshot, hours: [HourForecast], warningTitle: String? = nil, warningLevel: String? = nil) {
        guard WCSession.isSupported() else { return }
        let payload = WatchWeatherPayload(
            place: snapshot.place,
            condition: snapshot.condition,
            temperature: snapshot.temperature,
            feelsLike: snapshot.feelsLike,
            wind: snapshot.wind,
            windDirection: snapshot.windDirectionText,
            humidity: snapshot.humidity,
            updatedAt: Date(),
            warningTitle: warningTitle,
            warningLevel: warningLevel,
            hours: hours.prefix(12).map {
                WatchHour(
                    id: $0.id,
                    time: $0.time,
                    symbol: $0.symbol,
                    temperature: $0.temperature,
                    precipitationChance: $0.precipitationChance
                )
            }
        )
        guard let data = try? JSONEncoder().encode(payload) else { return }
        payloadLock.lock()
        latestPayloadData = data
        payloadLock.unlock()
        sendLatestPayload(using: WCSession.default)
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        sendLatestPayload(using: session)
    }

    func sessionDidBecomeInactive(_ session: WCSession) {
        // Keep the newest forecast in memory; iOS may deactivate the session
        // while switching the paired watch.
    }

    private func sendLatestPayload(using session: WCSession) {
        guard session.activationState == .activated else { return }
        payloadLock.lock()
        let data = latestPayloadData
        payloadLock.unlock()
        guard let data else { return }
        do {
            try session.updateApplicationContext(["weather": data])
        } catch {
            // Keep the latest payload; activation or a later refresh can retry.
        }
        if session.isReachable {
            session.sendMessage(["weather": data], replyHandler: nil, errorHandler: nil)
        }
    }

    func sessionDidDeactivate(_ session: WCSession) {
        // Re-activate after an Apple Watch pairing change so the new paired
        // watch can receive the latest forecast without relaunching the app.
        session.activate()
    }
}
