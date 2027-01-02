import Foundation
import CoreLocation

/// A Foundation-only representation of one validated SMHI warning area.
/// Keeping payload decoding separate from networking makes the API contract testable.
struct SMHIWarningPayload: Identifiable {
    let id: String
    let title: String
    let level: String
    let severityRank: Int
    let area: String
    let start: String
    let end: String
    let description: String
    let advice: String
    let geometryType: String
    let geometryCoordinates: Any
}

enum SMHIWarningPayloadParser {
    static func parse(
        _ data: Data,
        filterCoordinates: [CLLocationCoordinate2D]? = nil,
        includeUpcoming: Bool = true,
        now: Date = Date()
    ) throws -> [SMHIWarningPayload] {
        guard let items = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }

        var result: [SMHIWarningPayload] = []
        for item in items {
            let event = item["event"] as? [String: Any] ?? [:]
            let eventName = event["sv"] as? String ?? "Vädervarning"
            let warningID = String(describing: item["id"] ?? eventName)
            let areas = item["warningAreas"] as? [[String: Any]] ?? []

            for area in areas {
                guard let feature = area["area"] as? [String: Any],
                      let geometry = feature["geometry"] as? [String: Any],
                      let geometryType = geometry["type"] as? String,
                      let geometryCoordinates = geometry["coordinates"] else { continue }

                let featureProperties = feature["properties"] as? [String: Any] ?? [:]
                let areaName = (area["areaName"] as? [String: Any])?["sv"] as? String ?? "Berört område"
                let areaCode = featureProperties["code"] as? String ?? ""
                let isMarine = SMHIWarningNotificationPolicy.isMarineWarningArea(
                    areaCode: areaCode,
                    areaName: areaName
                )
                if let filterCoordinates, !filterCoordinates.contains(where: { coordinate in
                    SMHIWarningGeometry.matches(
                        latitude: coordinate.latitude,
                        longitude: coordinate.longitude,
                        geometryType: geometryType,
                        coordinates: geometryCoordinates,
                        maximumDistanceMeters: isMarine ? 75_000 : 5_000
                    )
                }) { continue }

                let levelObject = area["warningLevel"] as? [String: Any] ?? [:]
                let level = levelObject["sv"] as? String ?? "Meddelande"
                let levelCode = (levelObject["code"] as? String ?? "").uppercased()
                guard ["YELLOW", "ORANGE", "RED"].contains(levelCode) ||
                      ["gul", "orange", "röd", "rod"].contains(level.lowercased()) else { continue }

                let eventDescription = (area["eventDescription"] as? [String: Any])?["sv"] as? String ?? eventName
                let details = area["descriptions"] as? [[String: Any]] ??
                    (item["descriptions"] as? [[String: Any]] ?? [])
                func text(for code: String) -> String {
                    guard let entry = details.first(where: {
                        (($0["title"] as? [String: Any])?["code"] as? String) == code
                    }) else { return "" }
                    return (entry["text"] as? [String: Any])?["sv"] as? String ?? ""
                }

                let start = area["approximateStart"] as? String ?? ""
                let end = area["approximateEnd"] as? String ?? ""
                guard let startDate = SMHIWarningNotificationPolicy.parseDate(start) else { continue }
                if !end.isEmpty {
                    guard let endDate = SMHIWarningNotificationPolicy.parseDate(end),
                          endDate >= now, endDate > startDate else { continue }
                }
                if includeUpcoming {
                    guard startDate <= now.addingTimeInterval(4 * 24 * 3600) else { continue }
                } else if startDate > now {
                    continue
                }

                let whereText = text(for: "WHERE").trimmingCharacters(in: .whitespacesAndNewlines)
                let displayArea = whereText.isEmpty ? areaName : whereText
                let areaID = String(describing: area["id"] ?? "\(displayArea)-\(start)")
                result.append(SMHIWarningPayload(
                    id: warningID + "-" + areaID,
                    title: eventDescription.isEmpty ? eventName : eventDescription,
                    level: level,
                    severityRank: rank(levelCode: levelCode, level: level),
                    area: displayArea,
                    start: start,
                    end: end,
                    description: text(for: "INCIDENT"),
                    advice: text(for: "AFFECT"),
                    geometryType: geometryType,
                    geometryCoordinates: geometryCoordinates
                ))
            }
        }

        let unique = Dictionary(result.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return unique.values.sorted {
            let left = $0.severityRank, right = $1.severityRank
            if left != right { return left > right }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.id < $1.id
        }
    }

    private static func rank(levelCode: String, level: String) -> Int {
        switch levelCode {
        case "RED": return 3
        case "ORANGE": return 2
        case "YELLOW": return 1
        default:
            switch level.lowercased() {
            case let value where value.contains("röd") || value == "red": return 3
            case let value where value.contains("orange"): return 2
            case let value where value.contains("gul") || value == "yellow": return 1
            default: return 0
            }
        }
    }
}
