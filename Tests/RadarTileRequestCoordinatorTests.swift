import XCTest
@testable import VADERTests

private actor RequestCounter {
    private var storage = 0

    func increment() { storage += 1 }
    func value() -> Int { storage }
}

final class RadarTileRequestCoordinatorTests: XCTestCase {
    func testConcurrentIdenticalRequestsShareOneOperation() async throws {
        let coordinator = TilePixelRequestCoordinator()
        let counter = RequestCounter()

        async let first = coordinator.value(for: "provider|frame|12|10|20") {
            await counter.increment()
            try await Task.sleep(nanoseconds: 80_000_000)
            return RadarTilePixels(x: 10, y: 20, pixels: [1, 2, 3], width: 1, height: 1)
        }
        async let second = coordinator.value(for: "provider|frame|12|10|20") {
            await counter.increment()
            try await Task.sleep(nanoseconds: 80_000_000)
            return RadarTilePixels(x: 10, y: 20, pixels: [4, 5, 6], width: 1, height: 1)
        }

        let (firstValue, secondValue) = try await (first, second)
        let operationCount = await counter.value()

        XCTAssertEqual(firstValue.pixels, secondValue.pixels)
        XCTAssertEqual(operationCount, 1, "Identical in-flight tile requests must share one download.")
    }

    func testDifferentKeysRunIndependentOperations() async throws {
        let coordinator = TilePixelRequestCoordinator()
        let counter = RequestCounter()

        async let first = coordinator.value(for: "provider|frame|12|10|20") {
            await counter.increment()
            return RadarTilePixels(x: 10, y: 20, pixels: [1], width: 1, height: 1)
        }
        async let second = coordinator.value(for: "provider|frame|12|11|20") {
            await counter.increment()
            return RadarTilePixels(x: 11, y: 20, pixels: [2], width: 1, height: 1)
        }

        _ = try await (first, second)
        let operationCount = await counter.value()
        XCTAssertEqual(operationCount, 2, "Different tile coordinates must not be coalesced.")
    }

    func testFailedRequestIsRemovedAndCanBeRetried() async throws {
        let coordinator = TilePixelRequestCoordinator()

        do {
            _ = try await coordinator.value(for: "provider|frame|12|10|20") {
                throw URLError(.badServerResponse)
            } as RadarTilePixels
            XCTFail("The first request should fail.")
        } catch {
            XCTAssertEqual(error as? URLError, URLError(.badServerResponse))
        }

        let retry = try await coordinator.value(for: "provider|frame|12|10|20") {
            RadarTilePixels(x: 10, y: 20, pixels: [9], width: 1, height: 1)
        }
        XCTAssertEqual(retry.pixels, [9])
    }
}
