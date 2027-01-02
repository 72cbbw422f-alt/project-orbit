import Foundation

enum WatchRiskKind: String, Codable, CaseIterable, Identifiable {
    case ice, wind, thunder, snow, frost, heat, heavyRain, highWater, storm, smhi, combined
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
        case .smhi: return "SMHI-varning"
        case .combined: return "Vädervakterna"
        }
    }

    var symbol: String {
        switch self {
        case .ice: return "car.side.fill"
        case .wind: return "wind"
        case .thunder: return "cloud.bolt.rain.fill"
        case .snow: return "cloud.snow.fill"
        case .frost: return "thermometer.snowflake"
        case .heat: return "thermometer.sun.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .highWater: return "water.waves"
        case .storm: return "tornado"
        case .smhi: return "exclamationmark.triangle.fill"
        case .combined: return "square.grid.2x2.fill"
        }
    }

    var priority: Int {
        switch self {
        case .smhi: return 110
        case .storm: return 100
        case .thunder: return 90
        case .ice: return 80
        case .wind: return 70
        case .frost: return 60
        case .heavyRain: return 50
        case .snow: return 40
        case .heat: return 30
        case .highWater: return 20
        case .combined: return 0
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
    var activeRisks: [WatchRisk] {
        risks.filter { $0.isAvailable && $0.isActive }
            .sorted { $0.kind.priority > $1.kind.priority }
    }

    init(place: String, condition: String, temperature: Int, feelsLike: Int, wind: Double,
         windDirection: String, humidity: Int, updatedAt: Date, risks: [WatchRisk], hours: [WatchHour]) {
        self.place = place
        self.condition = condition
        self.temperature = temperature
        self.feelsLike = feelsLike
        self.wind = wind
        self.windDirection = windDirection
        self.humidity = humidity
        self.updatedAt = updatedAt
        self.risks = risks
        self.hours = hours
    }

    private enum CodingKeys: String, CodingKey {
        case place, condition, temperature, feelsLike, wind, windDirection, humidity, updatedAt, risks, hours
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        place = try values.decode(String.self, forKey: .place)
        condition = try values.decode(String.self, forKey: .condition)
        temperature = try values.decode(Int.self, forKey: .temperature)
        feelsLike = try values.decode(Int.self, forKey: .feelsLike)
        wind = try values.decode(Double.self, forKey: .wind)
        windDirection = try values.decode(String.self, forKey: .windDirection)
        humidity = try values.decode(Int.self, forKey: .humidity)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        risks = try values.decodeIfPresent([WatchRisk].self, forKey: .risks) ?? []
        hours = try values.decode([WatchHour].self, forKey: .hours)
    }
}

struct WatchHour: Codable, Identifiable {
    var id: String
    var time: String
    var symbol: String
    var temperature: Int
    var precipitationChance: Int
}
