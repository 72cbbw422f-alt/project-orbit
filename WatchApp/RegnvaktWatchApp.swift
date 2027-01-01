import SwiftUI
import Foundation
import WatchKit
import WatchConnectivity
import WidgetKit

@MainActor
final class WatchWeatherStore: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchWeatherStore()
    @Published private(set) var weather: WatchWeatherPayload?
    @Published private(set) var connectionText = "Väntar på iPhone"

    private let cacheKey = "Regnvakt.watch.weather.v1"

    private override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: cacheKey) {
            weather = try? JSONDecoder().decode(WatchWeatherPayload.self, from: data)
        }
        guard WCSession.isSupported() else {
            connectionText = "Synkronisering stöds inte"
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            connectionText = activationState == .activated ? "Ansluten till iPhone" : "Väntar på iPhone"
            if let data = session.receivedApplicationContext["weather"] as? Data {
                receive(data)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        guard let data = applicationContext["weather"] as? Data else { return }
        Task { @MainActor in receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        guard let data = message["weather"] as? Data else { return }
        Task { @MainActor in receive(data) }
    }

    private func receive(_ data: Data) {
        guard let payload = try? JSONDecoder().decode(WatchWeatherPayload.self, from: data) else { return }
        weather = payload
        UserDefaults.standard.set(data, forKey: cacheKey)
        UserDefaults(suiteName: "group.app.walnut8211.vadra")?.set(data, forKey: cacheKey)
        WatchRiskKind.allCases.forEach { kind in WidgetCenter.shared.reloadTimelines(ofKind: "RegnvaktRisk-\(kind.rawValue)") }
    }
}

@main
struct RegnvaktWatchApp: App {
    @StateObject private var store = WatchWeatherStore.shared

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}

private enum WatchPalette {
    static let background = Color(red: 0.008, green: 0.025, blue: 0.055)
    static let cyan = Color(red: 0.04, green: 0.78, blue: 0.98)
    static let muted = Color(red: 0.62, green: 0.73, blue: 0.84)
}

struct WatchHomeView: View {
    @EnvironmentObject private var store: WatchWeatherStore

    var body: some View {
        Group {
            if let weather = store.weather {
                TabView {
                    currentWeather(weather)
                    hourlyForecast(weather)
                    details(weather)
                    riskWatches(weather)
                }
                .tabViewStyle(.page)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(WatchPalette.cyan)
                    Text("Vädervakten").font(.headline)
                    Text("Öppna Vädervakten på iPhone för att synkronisera vädret.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(WatchPalette.muted)
                }
                .padding()
            }
        }
        .background(WatchPalette.background.ignoresSafeArea())
    }

    private func currentWeather(_ weather: WatchWeatherPayload) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(weather.place.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(WatchPalette.muted)
                    .lineLimit(1)
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: weather.condition.watchSymbol)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(WatchPalette.cyan, .white)
                        .font(.system(size: 29))
                    Text("\(weather.temperature)°")
                        .font(.system(size: 42, weight: .medium, design: .rounded))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                Text(weather.condition)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("Känns")
                    Text("\(weather.feelsLike)°").foregroundStyle(.white)
                }
                .font(.caption2)
                .foregroundStyle(WatchPalette.muted)
                HStack(spacing: 5) {
                    Image(systemName: "wind")
                    Text("\(Int(weather.wind.rounded())) m/s")
                    Text(weather.windDirection)
                }
                .font(.caption2)
                .foregroundStyle(WatchPalette.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }

    private func hourlyForecast(_ weather: WatchWeatherPayload) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("TIMPROGNOS").font(.caption2.weight(.bold)).foregroundStyle(WatchPalette.muted)
                ForEach(weather.hours.prefix(8)) { hour in
                    HStack(spacing: 6) {
                        Text(hour.time).frame(width: 34, alignment: .leading)
                        Image(systemName: hour.symbol.watchSymbol)
                            .foregroundStyle(WatchPalette.cyan)
                            .frame(width: 20)
                        Text("\(hour.temperature)°")
                            .fontWeight(.semibold)
                            .frame(width: 34, alignment: .trailing)
                        Spacer(minLength: 2)
                        if hour.precipitationChance > 0 {
                            Text("\(hour.precipitationChance)%")
                                .foregroundStyle(WatchPalette.cyan)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    .font(.caption2)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
        }
    }

    private func details(_ weather: WatchWeatherPayload) -> some View {
        VStack(spacing: 10) {
            Text("VÄDERDETALJER").font(.caption2.weight(.bold)).foregroundStyle(WatchPalette.muted)
            detail("Känns som", value: "\(weather.feelsLike)°", symbol: "thermometer")
            detail("Vind", value: String(format: "%.1f m/s", weather.wind), symbol: "wind")
            detail("Luftfuktighet", value: "\(weather.humidity)%", symbol: "humidity")
            Text("Uppdaterad \(weather.updatedAt, style: .time)")
                .font(.system(size: 9))
                .foregroundStyle(WatchPalette.muted)
        }
        .padding(.horizontal, 3)
    }

    private func riskTint(_ risk: WatchRisk) -> Color {
        guard risk.kind == .smhi else { return WatchPalette.cyan }
        let value = risk.detail.lowercased()
        if value.contains("röd") || value.contains("red") {
            return Color(red: 0.96, green: 0.29, blue: 0.27)
        }
        if value.contains("orange") {
            return Color(red: 0.98, green: 0.56, blue: 0.20)
        }
        return Color(red: 0.96, green: 0.78, blue: 0.25)
    }

    private func riskWatches(_ weather: WatchWeatherPayload) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("VÄDERVAKTERNA").font(.caption2.weight(.bold)).foregroundStyle(WatchPalette.muted)
                if !weather.activeRisks.isEmpty {
                    Text("\(weather.activeRisks.count) AKTIVA SAMTIDIGT")
                        .font(.system(size: 9, weight: .heavy)).tracking(0.7)
                        .foregroundStyle(WatchPalette.cyan)
                }
                ForEach(weather.activeRisks) { risk in
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(
                                    colors: [WatchPalette.cyan.opacity(0.24), WatchPalette.cyan.opacity(0.05)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ))
                            Circle().stroke(WatchPalette.cyan.opacity(0.42), lineWidth: 1)
                            Image(systemName: risk.kind.symbol)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(riskTint(risk), .white.opacity(0.92))
                                .shadow(color: riskTint(risk).opacity(0.42), radius: 4)
                                .font(.system(size: 15, weight: .semibold))
                                .shadow(color: WatchPalette.cyan.opacity(0.45), radius: 4)
                        }
                        .frame(width: 31, height: 31)
                        Text(risk.kind.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 2)
                }
                if weather.activeRisks.isEmpty {
                    Label("Inga aktiva risker", systemImage: "checkmark.circle")
                        .font(.footnote.weight(.semibold)).foregroundStyle(WatchPalette.muted)
                }
                if let water = weather.risk(.highWater), !water.isAvailable {
                    Text("Högt vatten: datakälla saknas").font(.caption2).foregroundStyle(WatchPalette.muted)
                }
            }.padding(.horizontal, 5).padding(.top, 8)
        }
    }

    private func detail(_ title: String, value: String, symbol: String) -> some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(WatchPalette.cyan).frame(width: 18)
            Text(title).font(.caption2).foregroundStyle(WatchPalette.muted)
            Spacer()
            Text(value).font(.caption.weight(.semibold))
        }
    }

}

private extension String {
    var watchSymbol: String {
        let value = lowercased()
        if value.contains("åska") || value.contains("thunder") { return "cloud.bolt.rain.fill" }
        if value.contains("snö") || value.contains("snow") { return "cloud.snow.fill" }
        if value.contains("regn") || value.contains("rain") || value.contains("skur") { return "cloud.rain.fill" }
        if value.contains("dimma") || value.contains("fog") { return "cloud.fog.fill" }
        if value.contains("moln") || value.contains("cloud") { return "cloud.fill" }
        if value.contains("sol") || value.contains("clear") { return "sun.max.fill" }
        return "cloud.sun.fill"
    }
}
