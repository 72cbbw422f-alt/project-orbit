import SwiftUI
import WidgetKit

private let weatherAppGroup = "group.app.walnut8211.vadra"

private struct WeatherComplicationEntry: TimelineEntry {
    let date: Date
    let payload: WatchWeatherPayload?
}

private struct WeatherComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherComplicationEntry {
        WeatherComplicationEntry(date: .now, payload: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherComplicationEntry) -> Void) {
        completion(WeatherComplicationEntry(date: .now, payload: loadPayload()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherComplicationEntry>) -> Void) {
        let entry = WeatherComplicationEntry(date: .now, payload: loadPayload())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadPayload() -> WatchWeatherPayload? {
        guard let data = UserDefaults(suiteName: weatherAppGroup)?.data(forKey: "Regnvakt.watch.weather.v1") else {
            return nil
        }
        return try? JSONDecoder().decode(WatchWeatherPayload.self, from: data)
    }
}

private struct WeatherComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherComplicationEntry

    var body: some View {
        Group {
            if let weather = entry.payload {
                if family == .accessoryInline {
                    Text(Image(systemName: weather.condition.complicationSymbol))
                        + Text(" \(weather.temperature)°")
                        + (weather.warningTitle == nil ? Text("") : Text(Image(systemName: "exclamationmark.triangle.fill")))
                } else {
                    VStack(spacing: 5) {
                        HStack(alignment: .center, spacing: 0) {
                            metric(
                                symbol: "wind",
                                value: "\(Int(weather.wind.rounded()))",
                                unit: "m/s",
                                tint: .cyan
                            )
                            metric(
                                symbol: weather.condition.complicationSymbol,
                                value: "\(weather.temperature)°",
                                unit: "Väder",
                                tint: .white
                            )
                            VStack(spacing: 2) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: "umbrella.fill")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Color.cyan)
                                    Circle()
                                        .fill(weather.warningTitle == nil ? Color.green : warningTint(weather.warningLevel))
                                        .frame(width: 6, height: 6)
                                        .overlay(Circle().stroke(Color.black.opacity(0.65), lineWidth: 1))
                                        .offset(x: 3, y: -2)
                                }
                                Text(weather.warningTitle == nil ? "Lugn" : "Varning")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(weather.warningTitle == nil ? Color.green : warningTint(weather.warningLevel))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        Text(weather.place)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 2)
                }
            } else {
                Label("--°", systemImage: "cloud")
            }
        }
        .widgetURL(URL(string: "regnvakt://weather"))
    }
}

private extension WeatherComplicationView {
    func metric(symbol: String, value: String, unit: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(height: 19)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(unit)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    func warningTint(_ level: String?) -> Color {
        let value = (level ?? "").lowercased()
        if value.contains("röd") || value.contains("red") { return .red }
        if value.contains("orange") { return .orange }
        return .yellow
    }
}

private extension String {
    var complicationSymbol: String {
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

@main
struct RegnvaktWatchWidget: Widget {
    let kind = "RegnvaktWeatherComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherComplicationProvider()) { entry in
            WeatherComplicationView(entry: entry)
        }
        .configurationDisplayName("Väder")
        .description("Vind, väder och Vädervakts varningsstatus på urtavlan.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
