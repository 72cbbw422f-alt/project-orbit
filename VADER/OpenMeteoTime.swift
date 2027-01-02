import Foundation

/// Converts Open-Meteo Unix timestamps into the API's local calendar dates.
/// The API's utc_offset_seconds is fixed at request time and must be applied
/// exactly once; formatting the shifted instant in GMT avoids applying the
/// location's timezone offset a second time.
enum OpenMeteoTime {
    static func dailyDateKeys(unixTimestamps: [Double], utcOffsetSeconds: Double) -> [String] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return unixTimestamps.map {
            formatter.string(from: Date(timeIntervalSince1970: $0 + utcOffsetSeconds))
        }
    }

    static func date(forLocalDateKey key: String, timeZone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: key)
    }

    static func currentDailyDateKey(now: Date, utcOffsetSeconds: Double) -> String {
        dailyDateKeys(
            unixTimestamps: [now.timeIntervalSince1970],
            utcOffsetSeconds: utcOffsetSeconds
        )[0]
    }
}
