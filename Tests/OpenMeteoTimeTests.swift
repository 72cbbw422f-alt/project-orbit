import XCTest

final class OpenMeteoTimeTests: XCTestCase {
    private func utc(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }

    func testDailyDateKeyAppliesPositiveOffsetExactlyOnce() {
        // 14:00 UTC plus ten hours is midnight on the following local day.
        let timestamp = utc("2026-12-09T14:00:00Z").timeIntervalSince1970
        XCTAssertEqual(
            OpenMeteoTime.dailyDateKeys(unixTimestamps: [timestamp], utcOffsetSeconds: 10 * 60 * 60),
            ["2026-12-10"]
        )
    }

    func testDailyDateKeyAppliesNegativeOffsetExactlyOnce() {
        // 08:00 UTC minus eight hours is midnight on the same local date.
        let timestamp = utc("2026-12-10T08:00:00Z").timeIntervalSince1970
        XCTAssertEqual(
            OpenMeteoTime.dailyDateKeys(unixTimestamps: [timestamp], utcOffsetSeconds: -8 * 60 * 60),
            ["2026-12-10"]
        )
    }

    func testDailyDateKeySupportsHalfHourOffsets() {
        // 18:30 UTC plus five and a half hours is midnight next day.
        let timestamp = utc("2026-12-10T18:30:00Z").timeIntervalSince1970
        XCTAssertEqual(
            OpenMeteoTime.dailyDateKeys(unixTimestamps: [timestamp], utcOffsetSeconds: 5.5 * 60 * 60),
            ["2026-12-11"]
        )
    }

    func testLocalDateKeyParsesAtMidnightInRequestedTimezone() {
        let timezone = TimeZone(identifier: "America/Los_Angeles")!
        let date = OpenMeteoTime.date(forLocalDateKey: "2026-12-10", timeZone: timezone)!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timezone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        XCTAssertEqual(formatter.string(from: date), "2026-12-10 00:00")
        XCTAssertEqual(OpenMeteoTime.date(forLocalDateKey: "invalid", timeZone: timezone), nil)
    }

    func testCurrentDateUsesTheSameOffsetRuleAsForecastDays() {
        let now = utc("2026-12-10T23:30:00Z")
        XCTAssertEqual(
            OpenMeteoTime.currentDailyDateKey(now: now, utcOffsetSeconds: 2 * 60 * 60),
            "2026-12-11"
        )
    }
}
