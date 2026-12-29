import XCTest

final class WeatherNotificationStoredForecastFreshnessTests: XCTestCase {
    private func decode(_ json: String) throws -> WeatherNotificationStoredForecast {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(WeatherNotificationStoredForecast.self, from: Data(json.utf8))
    }

    func testLegacyRegistryWithoutDailyTimestampFallsBackToSavedAt() throws {
        let forecast = try decode("""
        {
          "place": "Hudiksvall",
          "locationID": "61.73,17.10",
          "hours": [],
          "days": [],
          "currentTemperature": null,
          "savedAt": "2026-12-29T06:00:00Z"
        }
        """)

        XCTAssertEqual(forecast.briefingSavedAt, forecast.savedAt)
    }

    func testHourlyRefreshDoesNotMakeOlderDailyForecastLookNewer() throws {
        let forecast = try decode("""
        {
          "place": "Hudiksvall",
          "locationID": "61.73,17.10",
          "hours": [],
          "days": [],
          "currentTemperature": null,
          "savedAt": "2026-12-29T10:00:00Z",
          "daysSavedAt": "2026-12-28T06:00:00Z"
        }
        """)

        XCTAssertEqual(
            forecast.briefingSavedAt,
            ISO8601DateFormatter().date(from: "2026-12-28T06:00:00Z")
        )
        XCTAssertNotEqual(forecast.briefingSavedAt, forecast.savedAt)
    }

    func testMissingDailyForecastCannotBeUsedForBriefing() throws {
        let forecast = try decode("""
        {
          "place": "Hudiksvall",
          "locationID": "61.73,17.10",
          "hours": [],
          "days": null,
          "currentTemperature": null,
          "savedAt": "2026-12-29T10:00:00Z"
        }
        """)

        XCTAssertNil(forecast.briefingSavedAt)
    }
}
