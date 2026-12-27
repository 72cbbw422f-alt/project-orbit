import Foundation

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
