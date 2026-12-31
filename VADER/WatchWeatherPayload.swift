import Foundation

enum WatchRiskKind: String, Codable, CaseIterable, Identifiable {
    case ice, wind, thunder, snow, frost, heat, heavyRain, highWater, storm, combined
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ice: return "Halka"
        case .wind: return "Vind"
        case .thunder: return "Åska"
        case .snow: return "Snö"
        case .frost: return "Frost"
        case .heat: return "Värme"
        case .heavyRain: return "Kraftigt regn"
        case .highWater: return "Högt vatten"
        case .storm: return "Storm"
        case .combined: return "Vädervakterna"
        }
    }

    var symbol: String {
        switch self {
        case .ice: return "car.side.fill"
        case .wind: return "wind"
        case .thunder: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .frost: return "thermometer.snowflake"
        case .heat: return "thermometer.sun.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .highWater: return "water.waves"
        case .storm: return "tornado"
        case .combined: return "exclamationmark.triangle.fill"
        }
    }
}

struct WatchRisk: Codable, Identifiable {
    var kind: WatchRiskKind
    var isActive: Bool
    var isAvailable: Bool = true
    var detail: String
    var id: String { kind.rawValue }
}

struct WatchWeatherPayload: Codable {
    var place: String
    var condition: String
    var temperature: Int
    var feelsLike: Int
    var wind: Double
    var windDirection: String
    var humidity: Int
    var updatedAt: Date
    var risks: [WatchRisk]
    var hours: [WatchHour]

    func risk(_ kind: WatchRiskKind) -> WatchRisk? { risks.first { $0.kind == kind } }
    var activeRisks: [WatchRisk] { risks.filter { $0.isAvailable && $0.isActive } }
}

struct WatchHour: Codable, Identifiable {
    var id: String
    var time: String
    var symbol: String
    var temperature: Int
    var precipitationChance: Int
}
