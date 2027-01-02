import Foundation


/// A validated coordinate used to build one deduplicated SMHI location snapshot.
struct SMHIWarningCoordinate: Equatable {
    let latitude: Double
    let longitude: Double

    init?(latitude: Double, longitude: Double) {
        guard latitude.isFinite, longitude.isFinite,
              (-90.0...90.0).contains(latitude),
              (-180.0...180.0).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }
}

enum SMHIWarningLocationSnapshot {
    /// Includes the selected location first, then monitored places in their
    /// persisted order. Nearby coordinates share one SMHI lookup.
    static func uniqueCoordinates(
        current: SMHIWarningCoordinate?,
        monitored: [SMHIWarningCoordinate],
        duplicateThreshold: Double = 0.015
    ) -> [SMHIWarningCoordinate] {
        guard duplicateThreshold.isFinite, duplicateThreshold >= 0 else { return [] }
        var result: [SMHIWarningCoordinate] = []
        if let current { result.append(current) }
        for coordinate in monitored {
            let isDuplicate = result.contains {
                abs($0.latitude - coordinate.latitude) < duplicateThreshold &&
                abs($0.longitude - coordinate.longitude) < duplicateThreshold
            }
            if !isDuplicate { result.append(coordinate) }
        }
        return result
    }
}

enum SMHIWarningNotificationPolicy {
    /// Preserves a recognized Swedish label; falls back to canonical SMHI severity.
    static func displayLevel(_ level: String, severityRank: Int) -> String {
        switch severityRank {
        case 3 where !level.localizedCaseInsensitiveContains("röd") && !level.localizedCaseInsensitiveContains("rod"): return "Röd"
        case 2 where !level.localizedCaseInsensitiveContains("orange"): return "Orange"
        case 1 where !level.localizedCaseInsensitiveContains("gul"): return "Gul"
        default: return level
        }
    }

    /// Identifies marine warning districts. Vänern is intentionally excluded:
    /// it is an inland lake and must not receive the broad coastal catchment.
    static func isMarineWarningArea(areaCode: String, areaName: String) -> Bool {
        if areaCode == "SWE_SEA_DISTRICTS" { return true }
        let marineNames = [
            "Bottenhavet", "Bottenviken", "Skagerrak", "Kattegatt", "Östersjön",
            "Kvarken", "Ålands hav", "Rigabukten", "Skärgårdshavet",
            "Finska Viken", "Bälten", "Öresund"
        ]
        return marineNames.contains { areaName.localizedCaseInsensitiveContains($0) }
    }

    /// Returns true only for the newest SMHI location-snapshot check.
    static func isCurrentCheck(_ generation: String, storedGeneration: String?) -> Bool {
        storedGeneration == generation
    }

    /// Rejects stale asynchronous inbox refreshes after a newer load has started.
    static func isCurrentInboxLoad(_ generation: UUID, currentGeneration: UUID) -> Bool {
        generation == currentGeneration
    }

    /// Computes the notification transition and the baseline to persist.
    /// Ended warnings are removed; a later reappearance is treated as new.
    static func activeWarningTransition(
        current: Set<String>,
        previous: Set<String>,
        hasBaseline: Bool
    ) -> (newlyActive: Set<String>, retainedBaseline: Set<String>) {
        guard hasBaseline else { return ([], current) }
        // A newly active warning must stay outside the baseline until iOS
        // accepts its notification (or an existing pending request is recovered).
        // Otherwise warnings beyond the eight-request reserve are silently consumed.
        return (current.subtracting(previous), previous.intersection(current))
    }

    /// Gives each SMHI warning-area episode a stable inbox identity.
    /// Notification wording and severity may change while the underlying warning remains the same.
    static func smhiEventFingerprint(warningID: String?, start: String?) -> String? {
        guard let warningID, !warningID.isEmpty,
              let start, !start.isEmpty else { return nil }
        return "smhi|\(warningID)|\(start)"
    }

    /// Compares national warning episodes while safely migrating the former id|level|title baseline.
    /// During the one-time migration, compare current legacy signatures against the stored legacy set
    /// so already-known warnings do not all appear new merely because the fingerprint format changed.
    static func hasNewNationalWarnings(
        current: Set<String>,
        previous: Set<String>,
        legacyCurrent: Set<String>,
        hasBaseline: Bool
    ) -> Bool {
        guard hasBaseline else { return false }
        let hasLegacyBaseline = previous.contains { !$0.hasPrefix("smhi|") }
        if hasLegacyBaseline {
            return !legacyCurrent.subtracting(previous).isEmpty
        }
        return !current.subtracting(previous).isEmpty
    }

    /// Retains in-memory notification claims only while their warning remains active.
    /// This lets a warning be notified again if it ends and later reappears.
    static func retainedScheduledSignatures(scheduled: Set<String>, current: Set<String>) -> Set<String> {
        scheduled.intersection(current)
    }

    static func newlyActiveSignatures(current: Set<String>, previous: Set<String>, hasBaseline: Bool) -> Set<String> {
        activeWarningTransition(current: current, previous: previous, hasBaseline: hasBaseline).newlyActive
    }

    /// Parses SMHI timestamps consistently. Timezone-less values are Swedish local time.
    static func parseDate(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        if let date = standard.date(from: value) { return date }
        let local = DateFormatter()
        local.locale = Locale(identifier: "sv_SE")
        local.timeZone = TimeZone(identifier: "Europe/Stockholm")
        local.calendar = Calendar(identifier: .gregorian)
        local.isLenient = false
        local.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return local.date(from: value)
    }

    /// Returns the exact local-notification fire date for a valid upcoming warning.
    /// The bounded horizon prevents stale or unexpectedly distant SMHI records from
    /// occupying the device's limited pending-notification capacity.
    static func upcomingWarningFireDate(
        level: String,
        severityRank: Int = 0,
        start: String,
        end: String,
        now: Date,
        maximumHorizon: TimeInterval = 4 * 24 * 60 * 60
    ) -> Date? {
        let normalizedLevel = level.lowercased()
        let recognizedLevel = severityRank > 0 || normalizedLevel.contains("gul") || normalizedLevel.contains("orange")
            || normalizedLevel.contains("röd") || normalizedLevel.contains("rod")
        guard recognizedLevel, maximumHorizon.isFinite, maximumHorizon > 0,
              let startDate = parseDate(start),
              startDate > now,
              startDate.timeIntervalSince(now) <= maximumHorizon else { return nil }
        if !end.isEmpty {
            guard let endDate = parseDate(end), endDate > startDate else { return nil }
        }
        return startDate
    }

    static func shouldPresentInForeground(
        level: String, severityRank: Int = 0, scheduledAt: TimeInterval, start: String, end: String,
        now: Date, maximumAge: TimeInterval = 10 * 60,
        isScheduledStart: Bool = false
    ) -> Bool {
        let normalizedLevel = level.lowercased()
        let recognizedLevel = severityRank > 0 || normalizedLevel.contains("gul") || normalizedLevel.contains("orange")
            || normalizedLevel.contains("röd") || normalizedLevel.contains("rod")
        guard recognizedLevel else { return false }
        let age = now.timeIntervalSince1970 - scheduledAt
        guard (isScheduledStart || (age >= 0 && age <= maximumAge)),
              let startDate = parseDate(start), startDate <= now else { return false }
        guard end.isEmpty || (parseDate(end).map { $0 >= now } ?? false) else { return false }
        return true
    }
}


/// Pure GeoJSON matching used by the SMHI warning service.
/// Coordinates follow GeoJSON order: [longitude, latitude].
enum SMHIWarningGeometry {
    static func matches(
        latitude: Double,
        longitude: Double,
        geometryType: String,
        coordinates: Any,
        maximumDistanceMeters: Double
    ) -> Bool {
        guard latitude.isFinite, longitude.isFinite,
              (-90.0...90.0).contains(latitude),
              (-180.0...180.0).contains(longitude),
              maximumDistanceMeters.isFinite, maximumDistanceMeters >= 0,
              let polygons = validatedPolygons(geometryType: geometryType, coordinates: coordinates) else {
            return false
        }

        let pointInside = polygons.contains { polygon in
            guard let exterior = polygon.first, pointInRing(longitude: longitude, latitude: latitude, ring: exterior) else {
                return false
            }
            // GeoJSON interior rings are holes and are not part of the warning area.
            return !polygon.dropFirst().contains {
                pointInRing(longitude: longitude, latitude: latitude, ring: $0)
            }
        }
        if pointInside { return true }

        // Local equirectangular projection is sufficiently accurate for the
        // short coastal/GPS tolerances used here; all vertices share the
        // query latitude's longitude scale.
        let latitudeScale = 110_540.0
        let longitudeScale = 111_320.0 * cos(latitude * .pi / 180)
        let px = longitude * longitudeScale
        let py = latitude * latitudeScale

        for ring in polygons.compactMap(\.first) where ring.count >= 2 {
            for index in ring.indices {
                let next = (index + 1) % ring.count
                let ax = ring[index][0] * longitudeScale
                let ay = ring[index][1] * latitudeScale
                let bx = ring[next][0] * longitudeScale
                let by = ring[next][1] * latitudeScale
                let dx = bx - ax
                let dy = by - ay
                let lengthSquared = dx * dx + dy * dy
                let projection = lengthSquared == 0 ? 0 : max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / lengthSquared))
                let distance = hypot(px - (ax + projection * dx), py - (ay + projection * dy))
                if distance <= maximumDistanceMeters { return true }
            }
        }
        return false
    }

    private static func validatedPolygons(geometryType: String, coordinates: Any) -> [[[[Double]]]]? {
        guard let raw = coordinates as? [Any] else { return nil }
        let polygonValues: [[Any]]
        switch geometryType {
        case "Polygon":
            polygonValues = [raw]
        case "MultiPolygon":
            polygonValues = raw.compactMap { $0 as? [Any] }
            guard polygonValues.count == raw.count else { return nil }
        default:
            return nil
        }

        var polygons: [[[[Double]]]] = []
        for polygon in polygonValues {
            guard !polygon.isEmpty else { return nil }
            let rings = polygon.compactMap { validatedRing($0) }
            guard rings.count == polygon.count, !rings.isEmpty else { return nil }
            polygons.append(rings)
        }
        return polygons.isEmpty ? nil : polygons
    }

    private static func validatedRing(_ raw: Any) -> [[Double]]? {
        guard let positions = raw as? [Any], positions.count >= 4 else { return nil }
        var ring: [[Double]] = []
        ring.reserveCapacity(positions.count)
        for position in positions {
            guard let values = position as? [Any], values.count >= 2,
                  let longitude = values[0] as? NSNumber,
                  let latitude = values[1] as? NSNumber else { return nil }
            let lon = longitude.doubleValue
            let lat = latitude.doubleValue
            guard lon.isFinite, lat.isFinite,
                  (-180.0...180.0).contains(lon),
                  (-90.0...90.0).contains(lat) else { return nil }
            ring.append([lon, lat])
        }
        // RFC 7946 LinearRings contain at least four positions and must be closed.
        guard let first = ring.first, let last = ring.last,
              first[0] == last[0], first[1] == last[1] else { return nil }
        return ring
    }

    private static func pointInRing(longitude: Double, latitude: Double, ring: [[Double]]) -> Bool {
        guard ring.count >= 3 else { return false }
        var inside = false
        var previous = ring.count - 1
        for current in ring.indices {
            let x1 = ring[current][0]
            let y1 = ring[current][1]
            let x2 = ring[previous][0]
            let y2 = ring[previous][1]
            if ((y1 > latitude) != (y2 > latitude)) &&
                (longitude < (x2 - x1) * (latitude - y1) / (y2 - y1) + x1) {
                inside.toggle()
            }
            previous = current
        }
        return inside
    }
}
