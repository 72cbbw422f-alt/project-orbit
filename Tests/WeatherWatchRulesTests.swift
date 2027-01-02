import XCTest

final class WeatherWatchResponseValidationTests: XCTestCase {
    func testMultipleActiveWatchRisksAreRetainedAndOrderedBySeverity() {
        let risks = [
            WatchRisk(kind: .wind, isActive: true, detail: "Vind"),
            WatchRisk(kind: .frost, isActive: true, detail: "Frost"),
            WatchRisk(kind: .thunder, isActive: true, detail: "Åska"),
            WatchRisk(kind: .smhi, isActive: true, detail: "SMHI orange"),
            WatchRisk(kind: .snow, isActive: false, detail: "Snö")
        ]
        let payload = WatchWeatherPayload(
            place: "Hudiksvall", condition: "Molnigt", temperature: 2,
            feelsLike: -1, wind: 4, windDirection: "NÖ", humidity: 80,
            updatedAt: Date(), risks: risks, hours: []
        )

        XCTAssertEqual(
            payload.activeRisks.map(\.kind),
            [.smhi, .thunder, .wind, .frost]
        )
        XCTAssertEqual(payload.activeRisks.count, 4)
    }

    func testMonitoredResponseRequiresSamePlaceIdentity() {
        let placeID = UUID()
        XCTAssertTrue(WeatherWatchRules.isCurrentMonitoredPlaceResponse(
            expectedPlaceID: placeID, currentPlaceID: placeID, isMonitored: true,
            expectedLatitude: 61.7, expectedLongitude: 17.1,
            currentLatitude: 61.7, currentLongitude: 17.1,
            expectedGeneration: "generation-a", currentGeneration: "generation-a"
        ))
        XCTAssertFalse(WeatherWatchRules.isCurrentMonitoredPlaceResponse(
            expectedPlaceID: placeID, currentPlaceID: UUID(), isMonitored: true,
            expectedLatitude: 61.7, expectedLongitude: 17.1,
            currentLatitude: 61.7, currentLongitude: 17.1,
            expectedGeneration: "generation-a", currentGeneration: "generation-a"
        ))
    }

    func testMonitoredResponseRejectsDisabledRemovedOrEditedPlace() {
        let placeID = UUID()
        let common: (Bool, Double, Double, String?) -> Bool = { monitored, latitude, longitude, generation in
            WeatherWatchRules.isCurrentMonitoredPlaceResponse(
                expectedPlaceID: placeID, currentPlaceID: placeID, isMonitored: monitored,
                expectedLatitude: 61.7, expectedLongitude: 17.1,
                currentLatitude: latitude, currentLongitude: longitude,
                expectedGeneration: "generation-a", currentGeneration: generation
            )
        }

        XCTAssertFalse(common(false, 61.7, 17.1, "generation-a"))
        XCTAssertFalse(common(true, 61.8, 17.1, "generation-a"))
        XCTAssertFalse(common(true, 61.7, 17.2, "generation-a"))
        XCTAssertFalse(common(true, 61.7, 17.1, "generation-b"))
    }

    func testMonitoredResponseAcceptsCoordinateDriftOnlyWithinTolerance() {
        let placeID = UUID()
        func accepts(_ latitude: Double) -> Bool {
            WeatherWatchRules.isCurrentMonitoredPlaceResponse(
                expectedPlaceID: placeID, currentPlaceID: placeID, isMonitored: true,
                expectedLatitude: 61.7, expectedLongitude: 17.1,
                currentLatitude: latitude, currentLongitude: 17.1,
                expectedGeneration: nil, currentGeneration: nil
            )
        }

        XCTAssertTrue(accepts(61.7000005))
        XCTAssertFalse(accepts(61.700002))
    }

    func testLateNotificationAddRecoveryDependsOnRegistryGeneration() {
        XCTAssertEqual(
            WeatherWatchRules.lateNotificationAddRecovery(sameGeneration: true),
            .removeLateRequest
        )
        XCTAssertEqual(
            WeatherWatchRules.lateNotificationAddRecovery(sameGeneration: false),
            .reconcileCurrentRegistry
        )
    }

    func testCorruptForecastRegistryFailsClosedInsteadOfBecomingEmpty() {
        XCTAssertNil(WeatherWatchRules.decodeForecastRegistry(Data("not-json".utf8)) as [String: String]?)
        XCTAssertEqual(WeatherWatchRules.decodeForecastRegistry(nil) as [String: String]?, [:])
    }

    func testNotificationCoordinatesAcceptValidGeographicBoundaries() {
        let stockholm = WeatherWatchRules.coordinates(fromLocationID: "61.7270,17.1050")
        XCTAssertEqual(stockholm?.latitude, 61.7270)
        XCTAssertEqual(stockholm?.longitude, 17.1050)

        let boundaries = WeatherWatchRules.coordinates(fromLocationID: "90,-180")
        XCTAssertEqual(boundaries?.latitude, 90)
        XCTAssertEqual(boundaries?.longitude, -180)
    }

    func testNotificationCoordinatesRejectMalformedAndOutOfRangeValues() {
        for identifier in ["", "61.7", "61.7,17.1,5", "north,17.1", "90.0001,0", "-90.0001,0", "0,180.0001", "0,-180.0001", "61.7,", ",17.1"] {
            XCTAssertNil(
                WeatherWatchRules.coordinates(fromLocationID: identifier),
                "Expected invalid coordinate identifier to be rejected: \\(identifier)"
            )
        }
    }

    func testNotificationRouteRequiresValidCoordinatesAndNonemptyPlace() {
        let valid: [AnyHashable: Any] = ["locationID": "61.7270,17.1050", "place": "Hudiksvall"]
        XCTAssertEqual(WeatherWatchRules.notificationRoute(fromUserInfo: valid)?.locationID, "61.7270,17.1050")
        XCTAssertEqual(WeatherWatchRules.notificationRoute(fromUserInfo: valid)?.place, "Hudiksvall")
        let paddedPlace: [AnyHashable: Any] = ["locationID": "61.7270,17.1050", "place": "  Hudiksvall \n"]
        XCTAssertEqual(WeatherWatchRules.notificationRoute(fromUserInfo: paddedPlace)?.place, "Hudiksvall")

        let invalidCoordinates: [AnyHashable: Any] = ["locationID": "91,17.1", "place": "Hudiksvall"]
        let blankPlace: [AnyHashable: Any] = ["locationID": "61.7270,17.1050", "place": "  \n "]
        let missingPlace: [AnyHashable: Any] = ["locationID": "61.7270,17.1050"]

        XCTAssertNil(WeatherWatchRules.notificationRoute(fromUserInfo: invalidCoordinates))
        XCTAssertNil(WeatherWatchRules.notificationRoute(fromUserInfo: blankPlace))
        XCTAssertNil(WeatherWatchRules.notificationRoute(fromUserInfo: missingPlace))
    }

    func testRemovingForecastLocationPreservesOtherMonitoredLocations() {
        let registry = ["north": "forecast-north", "south": "forecast-south"]
        let updated = WeatherWatchRules.removingForecastLocation("north", from: registry)

        XCTAssertNil(updated["north"])
        XCTAssertEqual(updated["south"], "forecast-south")
        XCTAssertEqual(registry.count, 2, "Removing a location must not mutate the source snapshot.")
    }

}
