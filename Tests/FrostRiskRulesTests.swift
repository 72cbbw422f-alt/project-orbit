import XCTest

final class FrostRiskRulesTests: XCTestCase {
    func testOvernightThresholdIncludesOneDegree() {
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 18), 1)
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 23), 1)
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 0), 1)
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 8), 1)
    }

    func testDaytimeThresholdRequiresZeroOrBelow() {
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 9), 0)
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 12), 0)
        XCTAssertEqual(FrostRiskRules.temperatureThreshold(forLocalHour: 17), 0)
    }

    func testFrostRiskBoundaryAcrossDayAndNight() {
        XCTAssertTrue(FrostRiskRules.isFrostRisk(temperature: 1, localHour: 22))
        XCTAssertFalse(FrostRiskRules.isFrostRisk(temperature: 2, localHour: 22))
        XCTAssertTrue(FrostRiskRules.isFrostRisk(temperature: 0, localHour: 12))
        XCTAssertFalse(FrostRiskRules.isFrostRisk(temperature: 1, localHour: 12))
        XCTAssertTrue(FrostRiskRules.isFrostRisk(temperature: -5, localHour: 12))
    }

    func testDateBasedFrostRiskUsesStockholmDayAndNightHours() {
        let formatter = ISO8601DateFormatter()
        let daytime = formatter.date(from: "2026-12-04T12:00:00+01:00")!
        let overnight = formatter.date(from: "2026-12-04T22:00:00+01:00")!

        XCTAssertFalse(FrostRiskRules.isFrostRisk(temperature: 1, at: daytime))
        XCTAssertTrue(FrostRiskRules.isFrostRisk(temperature: 1, at: overnight))
        XCTAssertTrue(FrostRiskRules.isFrostRisk(temperature: 0, at: daytime))
        XCTAssertFalse(FrostRiskRules.isFrostRisk(temperature: 2, at: overnight))
    }

    func testIceRiskRequiresMoistureOrFreezingPrecipitation() {
        XCTAssertTrue(FrostRiskRules.isWetNearFreeze(temperature: 1, hasRecentWetWeather: true, freezingPrecipitation: false))
        XCTAssertTrue(FrostRiskRules.isWetNearFreeze(temperature: 0, hasRecentWetWeather: false, freezingPrecipitation: true))
        XCTAssertFalse(FrostRiskRules.isWetNearFreeze(temperature: 1, hasRecentWetWeather: false, freezingPrecipitation: false))
        XCTAssertFalse(FrostRiskRules.isWetNearFreeze(temperature: 2, hasRecentWetWeather: true, freezingPrecipitation: true))
    }
}

final class WeatherWatchRulesTests: XCTestCase {
    private func hour(_ condition: String, chance: Int = 0, precipitation: Double = 0,
                      wind: Double = 0, gust: Double = 0) -> HourForecast {
        HourForecast(id: "2026-12-05T12:00", time: "12", symbol: "cloud.fill",
                     condition: condition, precipitationChance: chance, temperature: 5,
                     precipitation: precipitation, wind: wind, gust: gust)
    }

    func testSharedRainAndSnowThresholdBoundaries() {
        XCTAssertFalse(WeatherWatchRules.isRainRisk(hour("Regn", chance: 39, precipitation: 0.29)))
        XCTAssertTrue(WeatherWatchRules.isRainRisk(hour("Regn", chance: 40)))
        XCTAssertTrue(WeatherWatchRules.isRainRisk(hour("Duggregn", precipitation: 0.3)))
        XCTAssertFalse(WeatherWatchRules.isSnowRisk(hour("Snö", chance: 39, precipitation: 0.19)))
        XCTAssertTrue(WeatherWatchRules.isSnowRisk(hour("Snö", chance: 40)))
        XCTAssertTrue(WeatherWatchRules.isSnowRisk(hour("Snö", precipitation: 0.2)))
    }

    func testSharedWindThresholdBoundaries() {
        XCTAssertFalse(WeatherWatchRules.isWindRisk(hour("Mulet", wind: 10.9, gust: 14.9)))
        XCTAssertTrue(WeatherWatchRules.isWindRisk(hour("Mulet", gust: 15)))
        XCTAssertTrue(WeatherWatchRules.isWindRisk(hour("Mulet", wind: 11)))
        XCTAssertFalse(WeatherWatchRules.isWindRisk(wind: 10.9, gust: 14.9))
        XCTAssertTrue(WeatherWatchRules.isWindRisk(wind: 0, gust: 15))
        XCTAssertTrue(WeatherWatchRules.isWindRisk(wind: 11, gust: 0))
    }

    private func stockholmDate(_ iso8601: String) -> Date {
        ISO8601DateFormatter().date(from: iso8601)!
    }

    func testDashboardHorizonIsEightHoursAndNotificationHorizonIsTwentyFour() {
        let start = stockholmDate("2026-11-20T12:00:00+01:00")
        XCTAssertEqual(WeatherWatchRules.forecastHorizon(from: start).timeIntervalSince(start), 8 * 60 * 60)
        XCTAssertEqual(WeatherWatchRules.notificationForecastHorizon(from: start).timeIntervalSince(start), 24 * 60 * 60)
    }

    func testDefaultQuietHoursCrossMidnightInStockholmTime() {
        XCTAssertFalse(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-20T21:59:00+01:00"), setting: "22–07"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-20T22:00:00+01:00"), setting: "22–07"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-21T06:59:00+01:00"), setting: "22–07"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-21T07:00:00+01:00"), setting: "22–07"))
    }

    func testQuietHoursCanBeDisabledAndMalformedSettingsFailOpen() {
        let date = stockholmDate("2026-11-20T23:00:00+01:00")
        XCTAssertFalse(WeatherWatchRules.isQuietTime(date, setting: "none"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(date, setting: "22-07"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(date, setting: "22–22"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(date, setting: "24–07"))
    }

    func testAlternateQuietHoursUseTheirOwnBoundaries() {
        XCTAssertFalse(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-20T22:59:00+01:00"), setting: "23–06"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-20T23:00:00+01:00"), setting: "23–06"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-21T05:59:00+01:00"), setting: "23–06"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(stockholmDate("2026-11-21T06:00:00+01:00"), setting: "23–06"))
    }

    func testQuietHoursRemainCorrectAcrossSwedishDaylightSavingTime() {
        // Sweden moves from CET to CEST on 2026-03-29; local quiet hours
        // must remain 22:00–07:00 despite the skipped 02:00 hour.
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-03-29T01:59:00+01:00"), setting: "22–07"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-03-29T03:00:00+02:00"), setting: "22–07"))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(stockholmDate("2026-03-29T06:59:00+02:00"), setting: "22–07"))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(stockholmDate("2026-03-29T07:00:00+02:00"), setting: "22–07"))
    }

    func testRoutineForecastMustRetainConfiguredLeadTime() {
        let now = stockholmDate("2026-11-20T12:00:00+01:00")
        let leadEvent = now.addingTimeInterval(60 * 60)

        XCTAssertTrue(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: leadEvent, safetyCritical: false, leadMinutes: 30,
            now: now, quietHours: "none"
        ))
        XCTAssertFalse(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: now.addingTimeInterval(20 * 60), safetyCritical: false,
            leadMinutes: 30, now: now, quietHours: "none"
        ))
    }

    func testSafetyCriticalEventCanBecomeImmediateWhenLeadTimeHasPassed() {
        let now = stockholmDate("2026-11-20T12:00:00+01:00")
        let overdueEvent = now.addingTimeInterval(10 * 60)

        XCTAssertTrue(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: overdueEvent, safetyCritical: true, leadMinutes: 30,
            now: now, quietHours: "22–07"
        ))
        XCTAssertFalse(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: overdueEvent, safetyCritical: false, leadMinutes: 30,
            now: now, quietHours: "22–07"
        ))
    }

    func testSafetyCriticalImmediateAlertBypassesQuietHoursButRoutineDoesNot() {
        let now = stockholmDate("2026-11-20T21:30:00+01:00")
        let event = now.addingTimeInterval(60 * 60)

        XCTAssertFalse(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: event, safetyCritical: false, leadMinutes: 30,
            now: now, quietHours: "22–07"
        ))
        XCTAssertTrue(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: event, safetyCritical: true, leadMinutes: 30,
            now: now, quietHours: "22–07"
        ))
    }

    func testLeadTimeBoundaryUsesThirtySecondSafetyMargin() {
        let now = stockholmDate("2026-11-20T12:00:00+01:00")

        XCTAssertFalse(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: now.addingTimeInterval(30 * 60 + 30),
            safetyCritical: false, leadMinutes: 30, now: now, quietHours: "none"
        ))
        XCTAssertTrue(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: now.addingTimeInterval(30 * 60 + 31),
            safetyCritical: false, leadMinutes: 30, now: now, quietHours: "none"
        ))
    }


    func testQuietHoursRemainCorrectAcrossSwedishAutumnClockChange() {
        // On 2026-10-25, 02:30 occurs twice: once in CEST and once in CET.
        XCTAssertTrue(WeatherWatchRules.isQuietTime(
            stockholmDate("2026-10-25T02:30:00+02:00"), setting: "22–07"
        ))
        XCTAssertTrue(WeatherWatchRules.isQuietTime(
            stockholmDate("2026-10-25T02:30:00+01:00"), setting: "22–07"
        ))
        XCTAssertFalse(WeatherWatchRules.isQuietTime(
            stockholmDate("2026-10-25T07:00:00+01:00"), setting: "22–07"
        ))
    }

    func testHourForecastAbsoluteTimestampDistinguishesRepeatedAutumnHour() {
        func forecast(_ id: String) -> HourForecast {
            HourForecast(id: id, time: "02", symbol: "cloud.fill", condition: "Mulet",
                         precipitationChance: 0, temperature: 1, precipitation: 0, wind: 0, gust: 0)
        }
        let summerDate = stockholmDate("2026-10-25T02:30:00+02:00")
        let summer = forecast("@\(Int64(summerDate.timeIntervalSince1970))")
        let winterDate = stockholmDate("2026-10-25T02:30:00+01:00")
        let winter = forecast("@\(Int64(winterDate.timeIntervalSince1970))")

        XCTAssertNotEqual(summer.date, winter.date)
        XCTAssertEqual(summer.date, stockholmDate("2026-10-25T02:30:00+02:00"))
        XCTAssertEqual(winter.date, stockholmDate("2026-10-25T02:30:00+01:00"))
    }

    func testHourForecastLegacyCacheTimestampRemainsReadable() {
        let forecast = HourForecast(id: "2026-11-20T12:00", time: "12", symbol: "cloud.fill",
                                    condition: "Mulet", precipitationChance: 0, temperature: 1,
                                    precipitation: 0, wind: 0, gust: 0)
        XCTAssertEqual(forecast.date, stockholmDate("2026-11-20T12:00:00+01:00"))
    }

    func testForecastHourIdentifierDistinguishesRepeatedAutumnHour() {
        let summerOffsetOccurrence = stockholmDate("2026-10-25T02:30:00+02:00")
        let winterOffsetOccurrence = stockholmDate("2026-10-25T02:30:00+01:00")

        XCTAssertNotEqual(
            WeatherWatchRules.forecastHourIdentifier(for: summerOffsetOccurrence),
            WeatherWatchRules.forecastHourIdentifier(for: winterOffsetOccurrence)
        )
        XCTAssertEqual(
            WeatherWatchRules.forecastHourIdentifier(for: stockholmDate("2026-11-20T12:00:00+01:00")),
            WeatherWatchRules.forecastHourIdentifier(for: stockholmDate("2026-11-20T12:00:00+01:00"))
        )
    }

    func testNegativeLeadTimeIsClampedToZero() {
        let now = stockholmDate("2026-11-20T12:00:00+01:00")
        XCTAssertFalse(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: now.addingTimeInterval(20),
            safetyCritical: false, leadMinutes: -15,
            now: now, quietHours: "none"
        ))
        XCTAssertTrue(WeatherWatchRules.canScheduleForecastEvent(
            eventDate: now.addingTimeInterval(60),
            safetyCritical: false, leadMinutes: -15,
            now: now, quietHours: "none"
        ))
    }

}


final class WeatherRiskAssessmentTests: XCTestCase {
    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }

    private func weather(temperature: Int = 12, wind: Double = 0, gust: Double = 0) -> WeatherSnapshot {
        WeatherSnapshot(
            place: "Testplats", condition: "Mulet", temperature: temperature,
            feelsLike: temperature, wind: wind, windGust: gust,
            windDirectionDegrees: 0, windDirectionText: "N",
            humidity: 70, uvIndex: 0, precipitationToday: 0
        )
    }

    private func hour(
        at date: Date,
        condition: String,
        chance: Int = 0,
        precipitation: Double = 0,
        wind: Double = 0,
        gust: Double = 0,
        temperature: Int = 8
    ) -> HourForecast {
        HourForecast(
            id: "@\(Int64(date.timeIntervalSince1970))",
            time: "12", symbol: "cloud.fill", condition: condition,
            precipitationChance: chance, temperature: temperature,
            precipitation: precipitation, wind: wind, gust: gust
        )
    }

    func testAssessmentUsesEightHourHorizonAndSharedRiskThresholds() {
        let now = date("2026-12-06T10:00:00+01:00")
        let withinHorizon = hour(at: now.addingTimeInterval(7 * 3600), condition: "Regn", chance: 40)
        let outsideHorizon = hour(at: now.addingTimeInterval(9 * 3600), condition: "Snö", chance: 80)

        let result = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [withinHorizon, outsideHorizon],
            smhiActive: false, smhiLevel: "", now: now
        )

        XCTAssertTrue(result.rain)
        XCTAssertFalse(result.snow)
        XCTAssertTrue(result.hasForecastData)
    }

    func testAssessmentUsesSharedWindThresholdsForCurrentAndForecastConditions() {
        let now = date("2026-12-06T10:00:00+01:00")
        let belowThreshold = WeatherRiskAssessment.evaluate(
            weather: weather(wind: 10, gust: 14.9), hours: [],
            smhiActive: false, smhiLevel: "", now: now
        )
        let currentWind = WeatherRiskAssessment.evaluate(
            weather: weather(wind: 11), hours: [],
            smhiActive: false, smhiLevel: "", now: now
        )
        let forecastBelowThreshold = hour(
            at: now.addingTimeInterval(2 * 3600), condition: "Mulet", wind: 10.9, gust: 14.9
        )
        let forecastAtThreshold = hour(
            at: now.addingTimeInterval(3 * 3600), condition: "Mulet", gust: 15
        )
        let forecastBelow = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [forecastBelowThreshold],
            smhiActive: false, smhiLevel: "", now: now
        )
        let forecastAt = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [forecastAtThreshold],
            smhiActive: false, smhiLevel: "", now: now
        )

        XCTAssertFalse(belowThreshold.wind)
        XCTAssertTrue(currentWind.wind)
        XCTAssertFalse(forecastBelow.wind)
        XCTAssertTrue(forecastAt.wind)
    }

    func testOfficialWarningIsRiskOnlyWhenActiveAndRedLevelIsExplicit() {
        let now = date("2026-12-06T10:00:00+01:00")
        let inactive = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [],
            smhiActive: false, smhiLevel: "Röd", now: now
        )
        let activeRed = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [],
            smhiActive: true, smhiLevel: "Röd", now: now
        )
        let activeYellow = WeatherRiskAssessment.evaluate(
            weather: weather(), hours: [],
            smhiActive: true, smhiLevel: "Gul", now: now
        )

        XCTAssertFalse(inactive.hasOfficialWarning)
        XCTAssertFalse(inactive.isRed)
        XCTAssertTrue(activeRed.hasOfficialWarning)
        XCTAssertTrue(activeRed.isRed)
        XCTAssertTrue(activeYellow.hasOfficialWarning)
        XCTAssertFalse(activeYellow.isRed)
    }
}
