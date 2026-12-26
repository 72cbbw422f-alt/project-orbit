import XCTest
@testable import VADER

final class WeatherWatchRulesTests: XCTestCase {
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
        XCTAssertFalse(accepts(61.700001))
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
}
