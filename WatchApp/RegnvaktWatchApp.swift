import SwiftUI
import WatchKit
import WatchConnectivity

struct WatchWeatherPayload: Codable {
    var place: String
    var condition: String
    var temperature: Int
    var feelsLike: Int
    var wind: Double
    var windDirection: String
    var humidity: Int
    var updatedAt: Date
    var warningTitle: String?
    var warningLevel: String?
    var hours: [WatchHour]
}

struct WatchHour: Codable, Identifiable {
    var id: String
    var time: String
    var symbol: String
    var temperature: Int
    var precipitationChance: Int
}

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

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            connectionText = activationState == .activated ? "Ansluten till iPhone" : "Väntar på iPhone"
            if let data = session.receivedApplicationContext["weather"] as? Data {
                receive(data)
            }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        guard let data = applicationContext["weather"] as? Data else { return }
        Task { @MainActor in receive(data) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        guard let data = message["weather"] as? Data else { return }
        Task { @MainActor in receive(data) }
    }

    private func receive(_ data: Data) {
        guard let payload = try? JSONDecoder().decode(WatchWeatherPayload.self, from: data) else { return }
        weather = payload
        UserDefaults.standard.set(data, forKey: cacheKey)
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
                    if let warning = weather.warningTitle {
                        warningView(warning, level: weather.warningLevel ?? "Gul")
                    }
                }
                .tabViewStyle(.page)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(WatchPalette.cyan)
                    Text("Regnvakt").font(.headline)
                    Text("Öppna Regnvakt på iPhone för att synkronisera vädret.")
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
                if let title = weather.warningTitle {
                    Label(title, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(warningColor(weather.warningLevel ?? "Gul"))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.top, 3)
                }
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
            detail("Vind", value: "\(weather.wind, specifier: "%.1f") m/s", symbol: "wind")
            detail("Luftfuktighet", value: "\(weather.humidity)%", symbol: "humidity")
            Text("Uppdaterad \(weather.updatedAt, style: .time)")
                .font(.system(size: 9))
                .foregroundStyle(WatchPalette.muted)
        }
        .padding(.horizontal, 3)
    }

    private func warningView(_ title: String, level: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30))
                .foregroundStyle(warningColor(level))
            Text("SMHI-VARNING").font(.caption2.weight(.bold)).foregroundStyle(WatchPalette.muted)
            Text(level.uppercased()).font(.headline).foregroundStyle(warningColor(level))
            Text(title).font(.footnote).multilineTextAlignment(.center)
        }
        .padding()
    }

    private func detail(_ title: String, value: String, symbol: String) -> some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(WatchPalette.cyan).frame(width: 18)
            Text(title).font(.caption2).foregroundStyle(WatchPalette.muted)
            Spacer()
            Text(value).font(.caption.weight(.semibold))
        }
    }

    private func warningColor(_ level: String) -> Color {
        let value = level.lowercased()
        if value.contains("röd") || value.contains("red") { return .red }
        if value.contains("orange") || value.contains("orange") { return .orange }
        return .yellow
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
