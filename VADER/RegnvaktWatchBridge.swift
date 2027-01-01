import Foundation
import WatchConnectivity
import OSLog

/// Sends forecast data and independently assessed Vädervakter to the paired watch.
final class RegnvaktWatchBridge: NSObject, WCSessionDelegate {
    static let shared = RegnvaktWatchBridge()
    private let logger = Logger(subsystem: "app.walnut8211.vadra", category: "WatchSync")
    private let payloadLock = NSLock()
    private var latestPayloadData: Data?

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func update(snapshot: WeatherSnapshot, hours: [HourForecast], smhiActive: Bool = false, smhiLevel: String = "") {
        guard WCSession.isSupported() else { return }
        let assessment = WeatherRiskAssessment.evaluate(weather: snapshot, hours: hours, smhiActive: smhiActive, smhiLevel: smhiLevel)
        let upcoming = hours.filter { hour in
            guard let date = hour.date else { return false }
            return date >= Date() && date <= WeatherWatchRules.forecastHorizon(from: Date())
        }
        let wetNearFreeze = assessment.wetNearFreeze
        let heavyRain = upcoming.contains { $0.precipitation >= 5.0 && $0.precipitationChance >= 50 }
        let heat = snapshot.temperature >= 30 || upcoming.contains { $0.temperature >= 30 }
        let maxGust = max(snapshot.windGust, upcoming.map(\.gust).max() ?? 0)
        // Thunder has its own watch; reserve "storm" for severe gusts so
        // one thunderstorm is not presented as two separate active events.
        let storm = maxGust >= 20 && !assessment.thunder
        let risks: [WatchRisk] = [
            WatchRisk(kind: .ice, isActive: wetNearFreeze, detail: "Fukt och temperatur nära nollan kan ge halka."),
            WatchRisk(kind: .wind, isActive: assessment.wind, detail: "Vind eller vindbyar når bevakningsgränsen."),
            WatchRisk(kind: .thunder, isActive: assessment.thunder, detail: "Åska finns i timprognosen."),
            WatchRisk(kind: .snow, isActive: assessment.snow, detail: "Snö finns i timprognosen."),
            WatchRisk(kind: .frost, isActive: assessment.frost, detail: "Temperaturen når appens frostriskgräns."),
            WatchRisk(kind: .heat, isActive: heat, detail: "Temperaturen når 30 grader."),
            WatchRisk(kind: .heavyRain, isActive: heavyRain, detail: "Timprognosen visar minst 5 mm nederbörd."),
            WatchRisk(kind: .highWater, isActive: false, isAvailable: false, detail: "Ingen vattennivådatakälla är ansluten ännu."),
            WatchRisk(kind: .storm, isActive: storm, detail: "Kraftiga vindbyar eller åska finns i prognosen."),
            WatchRisk(kind: .smhi, isActive: smhiActive,
                      detail: smhiActive ? (smhiLevel.isEmpty ? "Aktiv officiell SMHI-varning." : "Aktiv officiell SMHI-varning: \(smhiLevel).")
                                         : "Ingen aktiv officiell SMHI-varning.")
        ]
        let payload = WatchWeatherPayload(
            place: snapshot.place, condition: snapshot.condition, temperature: snapshot.temperature,
            feelsLike: snapshot.feelsLike, wind: snapshot.wind, windDirection: snapshot.windDirectionText,
            humidity: snapshot.humidity, updatedAt: Date(), risks: risks,
            hours: hours.prefix(12).map {
                WatchHour(id: $0.id, time: $0.time, symbol: $0.symbol, temperature: $0.temperature,
                          precipitationChance: $0.precipitationChance)
            }
        )
        guard let data = try? JSONEncoder().encode(payload) else { return }
        payloadLock.lock(); latestPayloadData = data; payloadLock.unlock()
        sendLatestPayload(using: WCSession.default)
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error { logger.error("WatchConnectivity activation failed: \(error.localizedDescription, privacy: .public)") }
        guard activationState == .activated else { return }
        sendLatestPayload(using: session)
    }
    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable { sendLatestPayload(using: session) }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    private func sendLatestPayload(using session: WCSession) {
        guard session.activationState == .activated else { return }
        payloadLock.lock(); let data = latestPayloadData; payloadLock.unlock()
        guard let data else { return }
        do { try session.updateApplicationContext(["weather": data]) }
        catch { logger.error("Watch application-context update failed: \(error.localizedDescription, privacy: .public)") }
        if session.isReachable {
            session.sendMessage(["weather": data], replyHandler: nil) { [logger] error in
                logger.error("Immediate Watch message failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
