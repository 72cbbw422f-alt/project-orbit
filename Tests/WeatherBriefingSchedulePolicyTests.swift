import XCTest

final class WeatherBriefingSchedulePolicyTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        ))!
    }

    func testMorningBriefingUsesSameDayWhenScheduledTimeIsStillAhead() {
        let now = date(2026, 1, 12, 6, 59)
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.nextMorning(after: now, hour: 7, minute: 0),
            date(2026, 1, 12, 7, 0)
        )
    }

    func testMorningBriefingMovesToTomorrowAtOrAfterScheduledTime() {
        let now = date(2026, 1, 12, 7, 0)
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.nextMorning(after: now, hour: 7, minute: 0),
            date(2026, 1, 13, 7, 0)
        )
    }

    func testWeekendBriefingDefaultsToSaturdayMorning() {
        let now = date(2026, 1, 13, 9, 0) // Tuesday
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.nextWeekend(after: now, hour: 8, minute: 0),
            date(2026, 1, 17, 8, 0)
        )
    }

    func testWeekendBriefingAfterSaturdayTimeMovesToFollowingWeek() {
        let now = date(2026, 1, 17, 8, 1)
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.nextWeekend(after: now, hour: 8, minute: 0),
            date(2026, 1, 24, 8, 0)
        )
    }

    func testInvalidTimesAndWeekdaysAreRejected() {
        let now = date(2026, 1, 12, 6, 0)
        XCTAssertNil(WeatherBriefingSchedulePolicy.nextMorning(after: now, hour: 24, minute: 0))
        XCTAssertNil(WeatherBriefingSchedulePolicy.nextMorning(after: now, hour: 7, minute: 60))
        XCTAssertNil(WeatherBriefingSchedulePolicy.nextWeekend(after: now, hour: 8, minute: 0, weekday: 0))
    }

    func testMorningBriefingMovesToFirstValidMinuteDuringSpringForwardGap() {
        // 02:30 does not exist when Sweden moves from 01:59:59 to 03:00.
        let beforeTransition = date(2026, 3, 29, 1, 59)

        let next = WeatherBriefingSchedulePolicy.nextMorning(
            after: beforeTransition,
            hour: 2,
            minute: 30
        )

        XCTAssertEqual(next, date(2026, 3, 29, 3, 0))
    }

    func testMorningBriefingUsesFirstOccurrenceDuringAutumnRepeatedHour() {
        // 02:30 occurs twice when Sweden returns to standard time.
        let beforeTransition = date(2026, 10, 25, 1, 59)

        let next = WeatherBriefingSchedulePolicy.nextMorning(
            after: beforeTransition,
            hour: 2,
            minute: 30
        )

        XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(next)), 2)
        XCTAssertEqual(calendar.component(.minute, from: try XCTUnwrap(next)), 30)
        XCTAssertEqual(TimeZone(identifier: "Europe/Stockholm")?.secondsFromGMT(for: try XCTUnwrap(next)), 7_200)
    }

    func testNotificationComponentsCarrySwedishTimeZoneAndResolvedDate() {
        let target = date(2026, 3, 29, 8, 0)
        let components = WeatherBriefingSchedulePolicy.notificationComponents(for: target)
        XCTAssertEqual(components.year, 2026)
        XCTAssertEqual(components.month, 3)
        XCTAssertEqual(components.day, 29)
        XCTAssertEqual(components.hour, 8)
        XCTAssertEqual(components.minute, 0)
        XCTAssertEqual(components.timeZone?.identifier, "Europe/Stockholm")
    }
}
