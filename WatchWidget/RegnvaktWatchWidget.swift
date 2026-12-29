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
                    HStack(spacing: 3) {
                        Image(systemName: weather.condition.complicationSymbol)
                        Text("\(weather.temperature)°")
                        if weather.warningTitle != nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: weather.condition.complicationSymbol)
                            Text("\(weather.temperature)°")
                                .font(.headline)
                            if weather.warningTitle != nil {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.yellow)
                            }
                        }
                        Text(weather.place)
                            .font(.caption2)
                            .lineLimit(1)
                        if let warning = weather.warningTitle {
                            Text(warning)
                                .font(.caption2)
                                .lineLimit(1)
                        }
                    }
                }
            } else {
                Label("--°", systemImage: "cloud")
            }
        }
        .widgetURL(URL(string: "regnvakt://weather"))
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
        .description("Visa väder och SMHI-varning på urtavlan.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
