import Foundation
import WatchConnectivity

/// Sends the current iPhone forecast to the paired Regnvakt watch app.
/// The watch keeps the last received payload for offline viewing.
final class RegnvaktWatchBridge: NSObject, WCSessionDelegate {
    static let shared = RegnvaktWatchBridge()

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
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        do {
            try session.updateApplicationContext(["weather": data])
        } catch {
            // The watch retains its previous cached forecast until the next successful sync.
        }
        if session.isReachable {
            session.sendMessage(["weather": data], replyHandler: nil, errorHandler: nil)
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Re-activate after an Apple Watch pairing change so the new paired
        // watch can receive the latest forecast without relaunching the app.
        session.activate()
    }
}
