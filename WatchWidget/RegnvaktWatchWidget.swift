import SwiftUI
import WidgetKit

private let weatherAppGroup = "group.app.walnut8211.vadra"

private struct WeatherComplicationEntry: TimelineEntry {
    let date: Date
    let payload: WatchWeatherPayload?
}

private struct WeatherComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherComplicationEntry { .init(date: .now, payload: nil) }
    func getSnapshot(in context: Context, completion: @escaping (WeatherComplicationEntry) -> Void) {
        completion(.init(date: .now, payload: loadPayload()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherComplicationEntry>) -> Void) {
        completion(Timeline(entries: [.init(date: .now, payload: loadPayload())],
                           policy: .after(Date.now.addingTimeInterval(30 * 60))))
    }
    private func loadPayload() -> WatchWeatherPayload? {
        guard let data = UserDefaults(suiteName: weatherAppGroup)?.data(forKey: "Regnvakt.watch.weather.v1") else { return nil }
        return try? JSONDecoder().decode(WatchWeatherPayload.self, from: data)
    }
}

private struct RiskComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherComplicationEntry
    let kind: WatchRiskKind

    private var selected: WatchRisk? { entry.payload?.risk(kind) }
    private var active: Bool { selected?.isActive == true && selected?.isAvailable == true }
    private var tint: Color {
        guard active else { return .secondary }
        if kind == .smhi {
            let value = selected?.detail.lowercased() ?? ""
            if value.contains("röd") || value.contains("red") {
                return Color(red: 0.96, green: 0.29, blue: 0.27)
            }
            if value.contains("orange") {
                return Color(red: 0.98, green: 0.56, blue: 0.20)
            }
            return Color(red: 0.96, green: 0.78, blue: 0.25)
        }
        return kind == .ice || kind == .heat || kind == .storm ? .orange : .cyan
    }

    var body: some View {
        Group {
            if kind == .combined {
                combined
            } else {
                individual
            }
        }
        .widgetURL(URL(string: "vadervakt://weather-watches"))
    }

    @ViewBuilder private var individual: some View {
        switch family {
        case .accessoryInline:
            Label(selected?.isAvailable == false ? "\(kind.title): Ej tillgänglig" : (active ? "\(kind.title): Risk" : "\(kind.title): Lugnt"),
                  systemImage: kind.symbol)
        case .accessoryCircular:
            VStack(spacing: 2) {
                Image(systemName: kind.symbol).font(.system(size: 19, weight: .semibold))
                Text(selected?.isAvailable == false ? "—" : (active ? "RISK" : "OK"))
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .foregroundStyle(tint)
        default:
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: kind.symbol).foregroundStyle(tint)
                    Text(kind.title.uppercased()).font(.system(size: 10, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Circle().fill(tint).frame(width: 6, height: 6)
                }
                Text(selected?.isAvailable == false ? "Datakälla saknas" : (active ? "Risk upptäckt" : "Ingen risk just nu"))
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(entry.payload?.place ?? "Vädervakten")
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder private var combined: some View {
        let risks = entry.payload?.activeRisks ?? []
        switch family {
        case .accessoryInline:
            if risks.isEmpty { Label("Vädervakterna: Lugnt", systemImage: "checkmark.circle") }
            else { Label("\(risks.count) aktiva väderrisker", systemImage: "exclamationmark.triangle.fill") }
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: risks.isEmpty ? "checkmark" : "exclamationmark.triangle.fill")
                    .font(.system(size: 17, weight: .bold))
                Text("\(risks.count)").font(.system(size: 11, weight: .bold, design: .rounded))
            }.foregroundStyle(risks.isEmpty ? Color.secondary : Color.orange)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("VÄDERVAKTERNA").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                if risks.isEmpty {
                    Label("Inga aktiva risker", systemImage: "checkmark.circle").font(.system(size: 12, weight: .semibold))
                } else {
                    ForEach(Array(risks.prefix(3))) { risk in
                        Label(risk.kind.title, systemImage: risk.kind.symbol)
                            .font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    }
                    if risks.count > 3 { Text("+\(risks.count - 3) till").font(.system(size: 9)).foregroundStyle(.secondary) }
                }
            }.padding(.horizontal, 2)
        }
    }
}

private struct RiskWidget: Widget {
    let kind: WatchRiskKind

    // WidgetKit instantiates Widget types through init(). The bundle also
    // supplies explicit kinds so each complication keeps its own identifier.
    init() {
        self.kind = .ice
    }

    init(kind: WatchRiskKind) {
        self.kind = kind
    }

    var widgetKind: String { "RegnvaktRisk-\(kind.rawValue)" }
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: widgetKind, provider: WeatherComplicationProvider()) { entry in
            RiskComplicationView(entry: entry, kind: kind)
        }
        .configurationDisplayName(kind.title)
        .description("Vädervakten för \(kind.title.lowercased()).")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct RegnvaktWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        RiskWidget(kind: .ice)
        RiskWidget(kind: .wind)
        RiskWidget(kind: .thunder)
        RiskWidget(kind: .snow)
        RiskWidget(kind: .frost)
        RiskWidget(kind: .heat)
        RiskWidget(kind: .heavyRain)
        RiskWidget(kind: .highWater)
        RiskWidget(kind: .storm)
        RiskWidget(kind: .smhi)
        RiskWidget(kind: .combined)
    }
}
