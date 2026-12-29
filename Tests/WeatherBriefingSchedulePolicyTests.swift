import XCTest
import UserNotifications

private final class FakeWeatherBriefingQueue: WeatherBriefingNotificationQueue {
    var pending: [UNNotificationRequest]
    var failingIdentifiers = Set<String>()
    var removed: [String] = []

    init(pending: [UNNotificationRequest] = []) { self.pending = pending }

    func pendingRequests() async -> [UNNotificationRequest] { pending }

    func addRequest(_ request: UNNotificationRequest) async throws {
        if failingIdentifiers.contains(request.identifier) {
            throw NSError(domain: "FakeQueue", code: 1)
        }
        pending.removeAll { $0.identifier == request.identifier }
        pending.append(request)
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        removed.append(contentsOf: identifiers)
        pending.removeAll { identifiers.contains($0.identifier) }
    }
}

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

    func testBriefingRequestCountRespectsAvailableCapacity() {
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.schedulableBriefingCount(requestCount: 2, capacity: 1),
            1
        )
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.schedulableBriefingCount(requestCount: 1, capacity: 2),
            1
        )
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.schedulableBriefingCount(requestCount: 2, capacity: 0),
            0
        )
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.schedulableBriefingCount(requestCount: -1, capacity: 2),
            0
        )
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.schedulableBriefingCount(requestCount: 2, capacity: -1),
            0
        )
    }

    func testObsoleteBriefingIdentifiersExcludeNonBriefingRequests() {
        let result = WeatherBriefingSchedulePolicy.obsoleteBriefingIdentifiers(
            pendingIdentifiers: [
                "regnvakt.briefing.morning",
                "regnvakt.briefing.weekend",
                "regnvakt.weather.rain",
                "other.app.notification"
            ],
            attemptedIdentifiers: ["regnvakt.briefing.morning"]
        )

        XCTAssertEqual(result, ["regnvakt.briefing.weekend"])
    }

    func testObsoleteBriefingIdentifiersPreserveAttemptedRequestsAfterAddFailure() {
        let attempted = Set(["regnvakt.briefing.morning"])
        let result = WeatherBriefingSchedulePolicy.obsoleteBriefingIdentifiers(
            pendingIdentifiers: [
                "regnvakt.briefing.morning",
                "regnvakt.briefing.weekend"
            ],
            attemptedIdentifiers: attempted
        )

        XCTAssertEqual(result, ["regnvakt.briefing.weekend"])
    }

    func testObsoleteBriefingIdentifiersCanUseExplicitPrefix() {
        let result = WeatherBriefingSchedulePolicy.obsoleteBriefingIdentifiers(
            pendingIdentifiers: ["custom.briefing.old", "regnvakt.briefing.old"],
            attemptedIdentifiers: [],
            prefix: "custom.briefing."
        )

        XCTAssertEqual(result, ["custom.briefing.old"])
    }


    private func briefingRequest(_ identifier: String) -> UNNotificationRequest {
        UNNotificationRequest(identifier: identifier, content: UNMutableNotificationContent(), trigger: nil)
    }

    func testQueueReconcilerPreservesPreviousRequestWhenReplacementAddFails() async {
        let oldMorning = briefingRequest("regnvakt.briefing.morning")
        let oldWeekend = briefingRequest("regnvakt.briefing.weekend")
        let queue = FakeWeatherBriefingQueue(pending: [oldMorning, oldWeekend])
        queue.failingIdentifiers.insert("regnvakt.briefing.morning")

        let outcome = await WeatherBriefingNotificationQueueReconciler.apply(
            requests: [briefingRequest("regnvakt.briefing.morning")],
            pendingIdentifiers: [oldMorning.identifier, oldWeekend.identifier],
            queue: queue,
            isCurrent: { true }
        )

        XCTAssertEqual(outcome.failureCount, 1)
        XCTAssertEqual(outcome.addedCount, 0)
        XCTAssertEqual(outcome.removedIdentifiers, ["regnvakt.briefing.weekend"])
        XCTAssertTrue(queue.pending.contains { $0.identifier == oldMorning.identifier })
        XCTAssertFalse(queue.pending.contains { $0.identifier == oldWeekend.identifier })
    }

    func testQueueReconcilerDoesNotRemoveRequestsWhenGenerationBecomesStale() async {
        let oldMorning = briefingRequest("regnvakt.briefing.morning")
        let oldWeekend = briefingRequest("regnvakt.briefing.weekend")
        let queue = FakeWeatherBriefingQueue(pending: [oldMorning, oldWeekend])
        var checks = 0

        let outcome = await WeatherBriefingNotificationQueueReconciler.apply(
            requests: [briefingRequest("regnvakt.briefing.morning")],
            pendingIdentifiers: [oldMorning.identifier, oldWeekend.identifier],
            queue: queue,
            isCurrent: {
                checks += 1
                return checks < 3
            }
        )

        XCTAssertTrue(outcome.aborted)
        XCTAssertTrue(queue.removed.isEmpty)
        XCTAssertTrue(queue.pending.contains { $0.identifier == oldWeekend.identifier })
    }

    func testQueueReconcilerReplacesStableIdentifierAndRemovesObsoleteBriefing() async {
        let oldMorning = briefingRequest("regnvakt.briefing.morning")
        let oldWeekend = briefingRequest("regnvakt.briefing.weekend")
        let queue = FakeWeatherBriefingQueue(pending: [oldMorning, oldWeekend])

        let outcome = await WeatherBriefingNotificationQueueReconciler.apply(
            requests: [briefingRequest("regnvakt.briefing.morning")],
            pendingIdentifiers: [oldMorning.identifier, oldWeekend.identifier],
            queue: queue,
            isCurrent: { true }
        )

        XCTAssertEqual(outcome.addedCount, 1)
        XCTAssertEqual(outcome.failureCount, 0)
        XCTAssertEqual(outcome.removedIdentifiers, ["regnvakt.briefing.weekend"])
        XCTAssertEqual(queue.pending.map(\\.identifier), ["regnvakt.briefing.morning"])
    }

    func testWeekendForecastRequiresBothSaturdayAndSunday() {
        let saturday = DayForecast(
            date: date(2026, 1, 17, 0),
            day: "Lördag",
            symbol: "cloud.sun",
            condition: "Växlande molnighet",
            precipitationChance: 20,
            precipitation: 0.2,
            low: 1,
            high: 5,
            wind: 4,
            gust: 7,
            uv: 1
        )
        let sunday = DayForecast(
            date: date(2026, 1, 18, 0),
            day: "Söndag",
            symbol: "cloud",
            condition: "Molnigt",
            precipitationChance: 10,
            precipitation: 0,
            low: 0,
            high: 4,
            wind: 3,
            gust: 5,
            uv: 1
        )

        XCTAssertNil(WeatherBriefingSchedulePolicy.completeWeekendDays(saturday: saturday, sunday: nil))
        XCTAssertNil(WeatherBriefingSchedulePolicy.completeWeekendDays(saturday: nil, sunday: sunday))
        XCTAssertEqual(
            WeatherBriefingSchedulePolicy.completeWeekendDays(saturday: saturday, sunday: sunday)?.map(\.day),
            ["Lördag", "Söndag"]
        )
    }

    func testBriefingFreshnessUsesDailyForecastTimestampNotNewerHourlyRefresh() {
        let hourlySavedAt = date(2026, 1, 12, 10, 0)
        let dailySavedAt = date(2026, 1, 12, 7, 0)
        let day = DayForecast(
            date: date(2026, 1, 13, 0),
            day: "Tisdag",
            symbol: "cloud.sun",
            condition: "Växlande molnighet",
            precipitationChance: 20,
            precipitation: 0.2,
            low: 1,
            high: 5,
            wind: 4,
            gust: 7,
            uv: 1
        )
        let stored = WeatherNotificationStoredForecast(
            place: "Hudiksvall",
            locationID: "61.7275,17.1058",
            hours: [],
            days: [day],
            currentTemperature: 3,
            savedAt: hourlySavedAt,
            daysSavedAt: dailySavedAt
        )

        XCTAssertEqual(stored.briefingSavedAt, dailySavedAt)
        XCTAssertFalse(WeatherWatchRules.isForecastFresh(
            savedAt: try! XCTUnwrap(stored.briefingSavedAt),
            now: hourlySavedAt
        ))
    }

    func testLegacyBriefingRecordFallsBackToSavedAtWhenDaysTimestampIsMissing() {
        let savedAt = date(2026, 1, 12, 10, 0)
        let day = DayForecast(
            date: date(2026, 1, 13, 0),
            day: "Tisdag",
            symbol: "cloud.sun",
            condition: "Växlande molnighet",
            precipitationChance: 20,
            precipitation: 0.2,
            low: 1,
            high: 5,
            wind: 4,
            gust: 7,
            uv: 1
        )
        let stored = WeatherNotificationStoredForecast(
            place: "Hudiksvall",
            locationID: "61.7275,17.1058",
            hours: [],
            days: [day],
            currentTemperature: 3,
            savedAt: savedAt
        )

        XCTAssertEqual(stored.briefingSavedAt, savedAt)
    }

    func testBriefingRecordWithoutDailyForecastHasNoBriefingTimestamp() {
        let stored = WeatherNotificationStoredForecast(
            place: "Hudiksvall",
            locationID: "61.7275,17.1058",
            hours: [],
            days: nil,
            currentTemperature: nil,
            savedAt: date(2026, 1, 12, 10, 0)
        )

        XCTAssertNil(stored.briefingSavedAt)
    }
}
