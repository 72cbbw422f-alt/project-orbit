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

    func testCurrentDateUsesTheSameOffsetRuleAsForecastDays() {
        let now = utc("2026-12-10T23:30:00Z")
        XCTAssertEqual(
            OpenMeteoTime.currentDailyDateKey(now: now, utcOffsetSeconds: 2 * 60 * 60),
            "2026-12-11"
        )
    }
}
