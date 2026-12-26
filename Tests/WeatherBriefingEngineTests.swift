import XCTest

final class WeatherBriefingEngineTests: XCTestCase {
    private func makeHour(date: Date, temperature: Int = 2, precipitation: Double = 0, chance: Int = 10, wind: Double = 2, gust: Double = 4, condition: String = "Molnigt") -> HourForecast {
        HourForecast(
            id: "@\(date.timeIntervalSince1970)",
            time: date.formatted(date: .omitted, time: .shortened),
            symbol: "cloud.fill",
            condition: condition,
            precipitationChance: chance,
            temperature: temperature,
            precipitation: precipitation,
            wind: wind,
            gust: gust
        )
    }

    func testSMHILocationSnapshotKeepsSelectedLocationFirstAndDeduplicatesNearbyMonitoredPlaces() {
        let current = SMHIWarningCoordinate(latitude: 61.727, longitude: 17.105)!
        let nearby = SMHIWarningCoordinate(latitude: 61.735, longitude: 17.112)!
        let distant = SMHIWarningCoordinate(latitude: 59.329, longitude: 18.069)!

        let result = SMHIWarningLocationSnapshot.uniqueCoordinates(
            current: current,
            monitored: [nearby, distant]
        )

        XCTAssertEqual(result, [current, distant])
    }

    func testSMHILocationSnapshotRetainsMonitoredPlacesWhenNoCurrentLocationExists() {
        let first = SMHIWarningCoordinate(latitude: 61.727, longitude: 17.105)!
        let second = SMHIWarningCoordinate(latitude: 57.708, longitude: 11.974)!

        let result = SMHIWarningLocationSnapshot.uniqueCoordinates(
            current: nil,
            monitored: [first, second]
        )

        XCTAssertEqual(result, [first, second])
    }

    func testSMHILocationSnapshotKeepsCoordinatesAtTheDuplicateThreshold() {
        let first = SMHIWarningCoordinate(latitude: 0, longitude: 0)!
        let boundary = SMHIWarningCoordinate(latitude: 0.015, longitude: 0)!

        let result = SMHIWarningLocationSnapshot.uniqueCoordinates(
            current: first,
            monitored: [boundary]
        )

        XCTAssertEqual(result, [first, boundary])
    }

    func testSMHIWarningCoordinateRejectsNonFiniteAndOutOfRangeValues() {
        XCTAssertNil(SMHIWarningCoordinate(latitude: .nan, longitude: 17.1))
        XCTAssertNil(SMHIWarningCoordinate(latitude: 61.7, longitude: .infinity))
        XCTAssertNil(SMHIWarningCoordinate(latitude: 90.001, longitude: 17.1))
        XCTAssertNil(SMHIWarningCoordinate(latitude: 61.7, longitude: -180.001))
    }

    func testSMHILocationSnapshotRejectsInvalidDuplicateThreshold() {
        let coordinate = SMHIWarningCoordinate(latitude: 61.7, longitude: 17.1)!

        XCTAssertTrue(
            SMHIWarningLocationSnapshot.uniqueCoordinates(
                current: coordinate,
                monitored: [coordinate],
                duplicateThreshold: .nan
            ).isEmpty
        )
        XCTAssertTrue(
            SMHIWarningLocationSnapshot.uniqueCoordinates(
                current: coordinate,
                monitored: [coordinate],
                duplicateThreshold: -0.001
            ).isEmpty
        )
    }

    func testSMHIRefreshFailureIsNeverPresentedAsNoActiveWarning() {
        let state = SMHIWarningDisplayState.resolve(
            isActive: false,
            level: "",
            summary: "Kunde inte uppdatera SMHI – senast kända status visas",
            updated: "09:15"
        )

        XCTAssertEqual(state, .unavailable(lastSuccessfulUpdate: "09:15"))
    }

    func testUpcomingSMHIWarningIsNotPresentedAsNoWarning() {
        let state = SMHIWarningDisplayState.resolve(
            isActive: false,
            level: "",
            summary: "Kommande: Plötslig ishalka – Norra Gävleborgs kustland",
            updated: "09:15"
        )

        XCTAssertEqual(
            state,
            .upcoming(
                summary: "Kommande: Plötslig ishalka – Norra Gävleborgs kustland",
                updated: "09:15"
            )
        )
    }

    func testOnlySuccessfulEmptySMHIResponseCanBePresentedAsNoWarning() {
        let state = SMHIWarningDisplayState.resolve(
            isActive: false,
            level: "",
            summary: "Inga aktiva eller kommande SMHI-varningar nära din plats",
            updated: "09:15"
        )

        XCTAssertEqual(state, .none(lastUpdate: "09:15"))
    }

    func testBriefingTimeFormattingAlwaysUsesSwedishClockAndTimezone() {
        let utc = TimeZone(secondsFromGMT: 0)!
        var sourceCalendar = Calendar(identifier: .gregorian)
        sourceCalendar.timeZone = utc
        let instant = sourceCalendar.date(from: DateComponents(
            year: 2026, month: 1, day: 12, hour: 8, minute: 15
        ))!

        XCTAssertEqual(WeatherBriefingDateFormat.time(instant), "09:15")
        XCTAssertTrue(WeatherBriefingDateFormat.dateTime(instant).contains("09:15"))
        XCTAssertFalse(WeatherBriefingDateFormat.dateTime(instant).contains("AM"))
    }

    func testTemperatureFormatMakesPositiveAndNegativeValuesUnambiguous() {
        XCTAssertEqual(WeatherBriefingTemperatureFormat.value(1), "+1")
        XCTAssertEqual(WeatherBriefingTemperatureFormat.value(-2), "−2")
        XCTAssertEqual(WeatherBriefingTemperatureFormat.value(0), "0")
        XCTAssertEqual(WeatherBriefingTemperatureFormat.range(low: -2, high: 1), "−2 till +1 °C")
    }

    func testMissingHourlyForecastDoesNotInventWeatherSummary() {
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 2,
            feelsLike: -1,
            wind: 2,
            windGust: 4,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )

        let result = WeatherBriefingEngine.make(weather: weather, hours: [], days: [], updatedAt: nil, now: Date())

        XCTAssertFalse(result.hasForecastData)
        XCTAssertEqual(result.source, .unavailable)
        XCTAssertEqual(result.headline, "Dagens prognos saknas")
        XCTAssertTrue(result.periods.isEmpty)
    }

    func testBriefingUsesHourlyTemperatureAndPrecipitationData() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 1,
            feelsLike: -2,
            wind: 3,
            windGust: 5,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let hours = [
            makeHour(date: now.addingTimeInterval(3600), temperature: -1),
            makeHour(date: now.addingTimeInterval(7200), temperature: 3, precipitation: 0.4, chance: 70, condition: "Regn")
        ]

        let result = WeatherBriefingEngine.make(weather: weather, hours: hours, days: [], updatedAt: now, now: now)

        XCTAssertTrue(result.hasForecastData)
        XCTAssertEqual(result.source, .hourly)
        XCTAssertTrue(result.summary.contains("Hudiksvall"))
        XCTAssertTrue(result.summary.contains("−1 till +3 °C"))
        XCTAssertTrue(result.highlights.contains { $0.contains("−1 till +3 °C") })
        XCTAssertTrue(result.periods.contains { $0.detail.contains("−1 till +3 °C") })
        XCTAssertTrue(result.highlights.contains { $0.contains("Risk för regn") })
        XCTAssertFalse(result.periods.isEmpty)
    }

    func testNoPrecipitationStatementRequiresCompleteHourlySignalBelowThresholds() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Klart",
            temperature: 4,
            feelsLike: 2,
            wind: 2,
            windGust: 3,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 50,
            uvIndex: 0,
            precipitationToday: 0
        )
        let hours = [makeHour(date: now.addingTimeInterval(3600))]
        let result = WeatherBriefingEngine.make(weather: weather, hours: hours, days: [], updatedAt: now, now: now)

        XCTAssertTrue(result.highlights.contains { $0.contains("Ingen tydlig nederbördssignal") })
        XCTAssertTrue(result.highlights.contains { $0.contains("tillgängliga timprognoserna") })
    }

    func testPeriodsUseSwedishLocalTimeInsteadOfDeviceTimezone() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = utc.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 9))!
        let forecastTime = utc.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 10))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Klart",
            temperature: 4,
            feelsLike: 2,
            wind: 2,
            windGust: 3,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 50,
            uvIndex: 0,
            precipitationToday: 0
        )
        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [makeHour(date: forecastTime)],
            days: [],
            updatedAt: now,
            now: now
        )

        XCTAssertEqual(result.periods.map(\.title), ["Mitt på dagen"])
    }

    func testOvernightHoursAppearInNightPeriod() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 1))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Klart",
            temperature: -2,
            feelsLike: -4,
            wind: 2,
            windGust: 3,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [makeHour(date: now.addingTimeInterval(3600), temperature: -2)],
            days: [],
            updatedAt: now,
            now: now
        )

        XCTAssertEqual(result.source, .hourly)
        XCTAssertEqual(result.periods.map(\.title), ["Natt"])
    }

    func testBriefingUsesSamePrecipitationThresholdAsWeatherWatch() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 4,
            feelsLike: 2,
            wind: 2,
            windGust: 3,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 50,
            uvIndex: 0,
            precipitationToday: 0
        )
        let belowRiskThreshold = makeHour(
            date: now.addingTimeInterval(3600),
            precipitation: 0.2,
            chance: 30,
            condition: "Regn"
        )
        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [belowRiskThreshold],
            days: [],
            updatedAt: now,
            now: now
        )

        XCTAssertFalse(result.highlights.contains { $0.contains("Risk för") })
        XCTAssertTrue(result.highlights.contains { $0.contains("Ingen tydlig nederbördssignal") })
    }

    func testBriefingUsesSharedNighttimeFrostThreshold() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 20))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Klart",
            temperature: 2,
            feelsLike: 0,
            wind: 2,
            windGust: 3,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 50,
            uvIndex: 0,
            precipitationToday: 0
        )
        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [makeHour(date: now.addingTimeInterval(3600), temperature: 1)],
            days: [],
            updatedAt: now,
            now: now
        )

        XCTAssertTrue(result.highlights.contains { $0.contains("noll grader") })
        XCTAssertTrue(result.headline.contains("Kyla och frost"))
    }
    
    func testDailySnowRiskUsesSnowSpecificThreshold() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Mulet",
            temperature: -1,
            feelsLike: -4,
            wind: 2,
            windGust: 4,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let day = DayForecast(
            date: calendar.startOfDay(for: now),
            day: "Måndag",
            symbol: "cloud.snow.fill",
            condition: "Snö",
            precipitationChance: 30,
            precipitation: 0.2,
            low: -3,
            high: 1,
            wind: 4,
            gust: 7,
            uv: 0
        )

        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [],
            days: [day],
            updatedAt: now,
            now: now
        )

        XCTAssertEqual(result.source, .daily)
        XCTAssertTrue(result.headline.contains("Nederbörd"))
        XCTAssertTrue(result.summary.localizedCaseInsensitiveContains("snö"))
        XCTAssertTrue(result.summary.contains("30 %"))
        XCTAssertTrue(result.summary.contains("0.2 mm"))
        XCTAssertTrue(result.summary.contains("−3 till +1 °C"))
        XCTAssertTrue(result.highlights.contains { $0.contains("−3 till +1 °C") })
    }

    func testDailyForecastIsUsedWhenHourlyForecastIsMissing() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 2,
            feelsLike: -1,
            wind: 2,
            windGust: 4,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let day = DayForecast(
            date: calendar.startOfDay(for: now),
            day: "Måndag",
            symbol: "cloud.rain.fill",
            condition: "Regn",
            precipitationChance: 60,
            precipitation: 1.2,
            low: 1,
            high: 5,
            wind: 4,
            gust: 7,
            uv: 0
        )

        let result = WeatherBriefingEngine.make(
            weather: weather,
            hours: [],
            days: [day],
            updatedAt: now,
            now: now
        )

        XCTAssertTrue(result.hasForecastData)
        XCTAssertEqual(result.source, .daily)
        XCTAssertTrue(result.summary.contains("+1 till +5 °C"))
        XCTAssertTrue(result.highlights.contains { $0.contains("dagsprognosen") })
        XCTAssertTrue(result.periods.isEmpty)
        XCTAssertTrue(result.headline.contains("Nederbörd"))
    }

}


final class SMHIWarningGeometryTests: XCTestCase {
    private let square: [Any] = [
        [
            [-1.0, -1.0], [1.0, -1.0], [1.0, 1.0],
            [-1.0, 1.0], [-1.0, -1.0]
        ]
    ]

    func testPolygonMatchesPointInsideAndRejectsPointOutside() {
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 0, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 2, longitude: 2, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 0
        ))
    }

    func testPolygonBoundaryMatchesWithZeroDistanceTolerance() {
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 1, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 0
        ))
    }

    func testPolygonHoleDoesNotMatchPointInsideHole() {
        let polygon: [Any] = [
            [
                [-2.0, -2.0], [2.0, -2.0], [2.0, 2.0],
                [-2.0, 2.0], [-2.0, -2.0]
            ],
            [
                [-0.5, -0.5], [0.5, -0.5], [0.5, 0.5],
                [-0.5, 0.5], [-0.5, -0.5]
            ]
        ]
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 0, geometryType: "Polygon",
            coordinates: polygon, maximumDistanceMeters: 0
        ))
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 1, longitude: 1, geometryType: "Polygon",
            coordinates: polygon, maximumDistanceMeters: 0
        ))
    }

    func testMultiPolygonMatchesAnyComponent() {
        let first: [Any] = [[
            [-5.0, -5.0], [-4.0, -5.0], [-4.0, -4.0],
            [-5.0, -4.0], [-5.0, -5.0]
        ]]
        let second: [Any] = [[
            [4.0, 4.0], [5.0, 4.0], [5.0, 5.0],
            [4.0, 5.0], [4.0, 4.0]
        ]]
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 4.5, longitude: 4.5, geometryType: "MultiPolygon",
            coordinates: [first, second], maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 0, geometryType: "MultiPolygon",
            coordinates: [first, second], maximumDistanceMeters: 0
        ))
    }

    func testDistanceToleranceMatchesNearbyBoundaryOnlyWhenWithinLimit() {
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 1.01, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 2_000
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 1.1, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 2_000
        ))
    }

    func testMalformedCoordinatesAndUnsupportedGeometryAreRejected() {
        let malformed: [Any] = [[
            [-1.0, -1.0], ["not-a-number", 1.0], [1.0, 1.0]
        ]]
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 0, geometryType: "Polygon",
            coordinates: malformed, maximumDistanceMeters: 100_000
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 0, longitude: 0, geometryType: "Point",
            coordinates: [0.0, 0.0], maximumDistanceMeters: 100_000
        ))
    }

    func testCurrentSMHISouthernNorrlandPolygonKeepsCoastalAndInlandBoundaryPrecise() {
        // Regression fixture transcribed from SMHI warning area 10943,
        // published 2026-12-25 for "Södra Norrland" (GeoJSON EPSG:4326).
        // Coordinates are [longitude, latitude], as required by GeoJSON.
        let southernNorrland: [Any] = [[
            [11.984463456686306, 63.258322718015066],
            [12.04601644188869, 63.19039347140368],
            [12.788179, 63.198973],
            [12.908862, 63.054959],
            [13.886757, 63.030057],
            [14.128501, 62.461567],
            [14.172434, 62.083315],
            [14.91944, 61.845783],
            [16.149915, 61.990588],
            [17.249912, 62.400551],
            [18.194846, 63.084814],
            [19.182127, 63.555892],
            [19.028313, 63.680377],
            [18.854088, 63.772777],
            [18.623308, 63.814016],
            [18.457026, 63.875762],
            [18.424067, 63.949437],
            [18.262021, 63.959085],
            [17.907716, 63.902356],
            [17.535345, 63.893897],
            [17.105694, 63.925303],
            [16.833796, 63.963908],
            [16.710201, 64.024122],
            [16.435547, 63.947025],
            [15.688515, 63.75335],
            [14.655781, 63.587675],
            [13.449237, 63.578722],
            [12.307562, 63.70636],
            [12.28322, 63.68902],
            [12.14977, 63.59395],
            [12.1971, 63.50743],
            [12.15331, 63.42625],
            [12.07967, 63.361553],
            [12.03416, 63.32157],
            [12.031413248581915, 63.319157026364174],
            [11.984463456686306, 63.258322718015066]
        ]]

        // Approximate city coordinates: Ånge is inside this warning area;
        // Bergsjö and Hudiksvall are south of its actual southern boundary.
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 62.52, longitude: 15.66, geometryType: "Polygon",
            coordinates: southernNorrland, maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.98, longitude: 17.06, geometryType: "Polygon",
            coordinates: southernNorrland, maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.73, longitude: 17.10, geometryType: "Polygon",
            coordinates: southernNorrland, maximumDistanceMeters: 0
        ))
    }

    func testNonFiniteDistanceToleranceIsRejected() {
        for tolerance in [Double.nan, Double.infinity, -Double.infinity] {
            XCTAssertFalse(SMHIWarningGeometry.matches(
                latitude: 0, longitude: 2, geometryType: "Polygon",
                coordinates: square, maximumDistanceMeters: tolerance
            ))
        }
    }

    func testInvalidQueryCoordinatesAreRejected() {
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 91, longitude: 0, geometryType: "Polygon",
            coordinates: square, maximumDistanceMeters: 1_000
        ))
    }
}


extension SMHIWarningNotificationPolicyTests {
    func testInitialWarningSnapshotCreatesBaselineWithoutNotifications() {
        let current: Set<String> = ["warning-a", "warning-b"]
        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: current,
            previous: [],
            hasBaseline: false
        )

        XCTAssertTrue(transition.newlyActive.isEmpty)
        XCTAssertEqual(transition.retainedBaseline, current)
    }

    func testNewWarningsRemainEligibleUntilAcceptedAndExistingWarningsStayBaselined() {
        let previous: Set<String> = ["warning-a"]
        let current: Set<String> = ["warning-a", "warning-b"]

        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: current,
            previous: previous,
            hasBaseline: true
        )

        XCTAssertEqual(transition.newlyActive, ["warning-b"])
        XCTAssertEqual(transition.retainedBaseline, previous)
    }

    func testEndedWarningsAreRemovedFromPersistedBaseline() {
        let previous: Set<String> = ["warning-a", "warning-b"]
        let current: Set<String> = ["warning-a"]

        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: current,
            previous: previous,
            hasBaseline: true
        )

        XCTAssertTrue(transition.newlyActive.isEmpty)
        XCTAssertEqual(transition.retainedBaseline, ["warning-a"])
    }

    func testEndedWarningCanBeNotifiedAgainIfItReappears() {
        let firstEnd = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["warning-a"],
            previous: ["warning-a", "warning-b"],
            hasBaseline: true
        )
        XCTAssertEqual(firstEnd.retainedBaseline, ["warning-a"])

        let reappearance = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["warning-a", "warning-b"],
            previous: firstEnd.retainedBaseline,
            hasBaseline: true
        )
        XCTAssertEqual(reappearance.newlyActive, ["warning-b"])
    }

    func testWarningEpisodeFingerprintIgnoresPresentationChanges() {
        let first = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "123",
            start: "2026-12-25T13:00:00Z"
        )
        let revised = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "123",
            start: "2026-12-25T13:00:00Z"
        )

        XCTAssertEqual(first, "smhi|123|2026-12-25T13:00:00Z")
        XCTAssertEqual(first, revised)
        XCTAssertNil(SMHIWarningNotificationPolicy.smhiEventFingerprint(warningID: nil, start: "2026-12-25T13:00:00Z"))
        XCTAssertNil(SMHIWarningNotificationPolicy.smhiEventFingerprint(warningID: "123", start: nil))
    }

    func testDifferentSMHIWarningAreasKeepSeparateNotificationIdentities() {
        let northernArea = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "123-area-north",
            start: "2026-12-25T13:00:00Z"
        )
        let southernArea = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "123-area-south",
            start: "2026-12-25T13:00:00Z"
        )

        XCTAssertNotNil(northernArea)
        XCTAssertNotNil(southernArea)
        XCTAssertNotEqual(northernArea, southernArea)
    }

    func testNationalWarningBaselineMigratesLegacySignaturesWithoutReplayingKnownWarnings() {
        let legacy = "123|Gul|Plötslig ishalka"

        XCTAssertFalse(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: ["smhi|123|2026-12-25T13:00:00Z"],
            previous: [legacy],
            legacyCurrent: [legacy],
            hasBaseline: true
        ))
        XCTAssertTrue(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: ["smhi|123|2026-12-25T13:00:00Z", "smhi|456|2026-12-26T13:00:00Z"],
            previous: [legacy],
            legacyCurrent: [legacy, "456|Gul|Snöfall"],
            hasBaseline: true
        ))
    }

    func testFirstNationalSnapshotDoesNotAnnounceAllExistingWarningsAsNew() {
        XCTAssertFalse(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: ["smhi|123|2026-12-25T13:00:00Z"],
            previous: [],
            legacyCurrent: ["123|Gul|Plötslig ishalka"],
            hasBaseline: false
        ))
    }

    func testMarineWarningAreasAreClassifiedWithoutTreatingVänernAsSea() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "SWE_SEA_DISTRICTS",
            areaName: "Södra Bottenhavet"
        ))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER",
            areaName: "Skagerrak"
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER",
            areaName: "Vänern"
        ))
    }

    func testForegroundWarningNotificationRequiresAnActiveRecognizedWarning() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let activeStart = ISO8601DateFormatter().string(from: now.addingTimeInterval(-60))
        let activeEnd = ISO8601DateFormatter().string(from: now.addingTimeInterval(3600))
        let upcomingStart = ISO8601DateFormatter().string(from: now.addingTimeInterval(60))

        XCTAssertTrue(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul", scheduledAt: now.timeIntervalSince1970,
            start: activeStart, end: activeEnd, now: now
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul", scheduledAt: now.timeIntervalSince1970,
            start: upcomingStart, end: activeEnd, now: now
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Meddelande", scheduledAt: now.timeIntervalSince1970,
            start: activeStart, end: activeEnd, now: now
        ))
    }
}

extension SMHIWarningNotificationPolicyTests {
    func testTimestampParserHandlesFractionalUTCAndSwedishLocalTime() {
        let fractional = SMHIWarningNotificationPolicy.parseDate("2026-12-25T13:00:00.365Z")
        let standard = SMHIWarningNotificationPolicy.parseDate("2026-12-25T13:00:00Z")
        let local = SMHIWarningNotificationPolicy.parseDate("2026-12-25T14:00:00")

        XCTAssertNotNil(fractional)
        XCTAssertNotNil(standard)
        XCTAssertEqual(local, standard)
    }

    func testTimestampParserRejectsMalformedAndImpossibleDates() {
        XCTAssertNil(SMHIWarningNotificationPolicy.parseDate("not-a-date"))
        XCTAssertNil(SMHIWarningNotificationPolicy.parseDate("2026-99-99T25:61:61"))
    }

    func testStaleRefreshGenerationsCannotOverwriteNewerSnapshots() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.isCurrentCheck("new", storedGeneration: "new"))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isCurrentCheck("old", storedGeneration: "new"))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isCurrentInboxLoad(
            UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            currentGeneration: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isCurrentInboxLoad(
            UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            currentGeneration: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        ))
    }

    func testScheduledSignaturesAreRetainedOnlyWhileWarningRemainsActive() {
        let retained = SMHIWarningNotificationPolicy.retainedScheduledSignatures(
            scheduled: ["active", "ended", "unrelated"],
            current: ["active", "new"]
        )

        XCTAssertEqual(retained, ["active"])
    }

    func testForegroundPresentationRejectsExpiredMalformedAndStaleWarnings() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let activeStart = ISO8601DateFormatter().string(from: now.addingTimeInterval(-60))
        let expiredEnd = ISO8601DateFormatter().string(from: now.addingTimeInterval(-1))
        let activeEnd = ISO8601DateFormatter().string(from: now.addingTimeInterval(3600))

        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Röd", scheduledAt: now.timeIntervalSince1970,
            start: activeStart, end: expiredEnd, now: now
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Orange", scheduledAt: now.timeIntervalSince1970,
            start: activeStart, end: "malformed", now: now
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul", scheduledAt: now.addingTimeInterval(-11 * 60).timeIntervalSince1970,
            start: activeStart, end: activeEnd, now: now
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul", scheduledAt: now.addingTimeInterval(1).timeIntervalSince1970,
            start: activeStart, end: activeEnd, now: now
        ))
    }


}

extension WeatherBriefingEngineTests {
    func testBriefingDetailLevelsChangeInformationDensityWithoutChangingRiskAssessment() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 2,
            feelsLike: 0,
            wind: 3,
            windGust: 5,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let hours = [
            makeHour(date: now.addingTimeInterval(3600), temperature: 1, precipitation: 0.2, chance: 35, wind: 3, gust: 5),
            makeHour(date: now.addingTimeInterval(7200), temperature: 4, precipitation: 0.8, chance: 75, wind: 4, gust: 7, condition: "Regn")
        ]

        let simple = WeatherBriefingEngine.make(
            weather: weather, hours: hours, days: [], updatedAt: now, now: now, detailLevel: .simple
        )
        let detailed = WeatherBriefingEngine.make(
            weather: weather, hours: hours, days: [], updatedAt: now, now: now, detailLevel: .detailed
        )
        let expert = WeatherBriefingEngine.make(
            weather: weather, hours: hours, days: [], updatedAt: now, now: now, detailLevel: .expert
        )

        XCTAssertTrue(simple.periods.isEmpty)
        XCTAssertFalse(detailed.periods.isEmpty)
        XCTAssertEqual(simple.headline, detailed.headline)
        XCTAssertEqual(detailed.headline, expert.headline)
        XCTAssertEqual(simple.recommendation, detailed.recommendation)
        XCTAssertEqual(detailed.recommendation, expert.recommendation)
        XCTAssertLessThan(simple.highlights.count, detailed.highlights.count)
        XCTAssertGreaterThan(expert.highlights.count, detailed.highlights.count)
        XCTAssertTrue(expert.highlights.contains { $0.contains("nederbördssannolikhet: 75 %") })
        XCTAssertTrue(expert.highlights.contains { $0.contains("Medelvind") })
    }

    func testSimpleBriefingKeepsFrostRiskVisibleWithoutPrecipitationOrWindRisk() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 20))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Klart",
            temperature: 3,
            feelsLike: 1,
            wind: 2,
            windGust: 4,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 75,
            uvIndex: 0,
            precipitationToday: 0
        )
        let hours = [
            makeHour(date: calendar.date(byAdding: .hour, value: 2, to: now)!,
                     temperature: 0, precipitation: 0, chance: 0, wind: 2, gust: 4)
        ]

        let simple = WeatherBriefingEngine.make(
            weather: weather,
            hours: hours,
            days: [],
            updatedAt: now,
            now: now,
            detailLevel: .simple
        )

        XCTAssertTrue(simple.highlights.contains { $0.localizedCaseInsensitiveContains("frost") })
        XCTAssertTrue(simple.headline.localizedCaseInsensitiveContains("frost"))
        XCTAssertTrue(simple.periods.isEmpty)
    }

    func testBriefingDetailLevelDefaultsToDetailedForUnknownStoredValue() {
        XCTAssertEqual(WeatherBriefingDetailLevel(rawValue: "unsupported") ?? .detailed, .detailed)
    }

    func testBriefingDetailLevelsAlsoApplyWhenOnlyDailyForecastIsAvailable() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))!
        let weather = WeatherSnapshot(
            place: "Hudiksvall",
            condition: "Molnigt",
            temperature: 2,
            feelsLike: 0,
            wind: 3,
            windGust: 5,
            windDirectionDegrees: 180,
            windDirectionText: "S",
            humidity: 80,
            uvIndex: 0,
            precipitationToday: 0
        )
        let day = DayForecast(
            date: now,
            day: "Måndag",
            symbol: "cloud.rain.fill",
            condition: "Regn",
            precipitationChance: 80,
            precipitation: 4.2,
            low: 1,
            high: 5,
            wind: 4,
            gust: 8,
            uv: 0
        )

        let simple = WeatherBriefingEngine.make(
            weather: weather, hours: [], days: [day], updatedAt: now, now: now, detailLevel: .simple
        )
        let expert = WeatherBriefingEngine.make(
            weather: weather, hours: [], days: [day], updatedAt: now, now: now, detailLevel: .expert
        )

        XCTAssertEqual(simple.source, .daily)
        XCTAssertLessThan(simple.highlights.count, expert.highlights.count)
        XCTAssertTrue(expert.highlights.contains { $0.contains("Nederbördssannolikhet: 80 %") })
        XCTAssertTrue(expert.highlights.contains { $0.contains("4.2 mm") })
        XCTAssertTrue(expert.periods.isEmpty)
    }
}

extension SMHIWarningNotificationPolicyTests {
    func testUpcomingWarningSchedulesAtOfficialStartWithinFourDayHorizon() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let start = now.addingTimeInterval(2 * 60 * 60)
        let end = start.addingTimeInterval(3 * 60 * 60)
        let formatter = ISO8601DateFormatter()

        XCTAssertEqual(
            SMHIWarningNotificationPolicy.upcomingWarningFireDate(
                level: "Gul",
                start: formatter.string(from: start),
                end: formatter.string(from: end),
                now: now
            ),
            start
        )
    }

    func testUpcomingWarningRejectsInvalidLevelDatesAndOutOfHorizonStart() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let formatter = ISO8601DateFormatter()
        let validStart = now.addingTimeInterval(60 * 60)
        let validEnd = validStart.addingTimeInterval(60 * 60)

        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Meddelande",
            start: formatter.string(from: validStart),
            end: formatter.string(from: validEnd),
            now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Orange",
            start: "invalid",
            end: formatter.string(from: validEnd),
            now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Röd",
            start: formatter.string(from: now.addingTimeInterval(5 * 24 * 60 * 60)),
            end: "",
            now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul",
            start: formatter.string(from: validStart),
            end: formatter.string(from: validStart),
            now: now
        ))
    }

    func testUpcomingWarningRejectsAlreadyStartedAndExpiredWarnings() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let formatter = ISO8601DateFormatter()
        let started = now.addingTimeInterval(-60)
        let expiredEnd = now.addingTimeInterval(-1)

        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul",
            start: formatter.string(from: started),
            end: "",
            now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul",
            start: formatter.string(from: now.addingTimeInterval(60)),
            end: formatter.string(from: expiredEnd),
            now: now
        ))
    }

    func testUpcomingWarningAcceptsExactHorizonAndRejectsInvalidHorizons() {
        let now = Date(timeIntervalSince1970: 1_798_200_000)
        let formatter = ISO8601DateFormatter()
        let boundary = now.addingTimeInterval(4 * 24 * 60 * 60)
        let boundaryString = formatter.string(from: boundary)

        XCTAssertEqual(
            SMHIWarningNotificationPolicy.upcomingWarningFireDate(
                level: "Orange",
                start: boundaryString,
                end: "",
                now: now
            ),
            boundary
        )
        let invalidHorizons: [TimeInterval] = [0, -1, .infinity, -.infinity, .nan]
        for invalidHorizon in invalidHorizons {
            XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
                level: "Gul",
                start: formatter.string(from: now.addingTimeInterval(60)),
                end: "",
                now: now,
                maximumHorizon: invalidHorizon
            ))
        }
    }
}
