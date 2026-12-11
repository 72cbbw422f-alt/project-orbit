import CoreLocation
import XCTest

final class RadarTilePositionTests: XCTestCase {
    func testHudiksvallCoordinateMapsInsideExpectedZoomSevenTile() {
        let position = RadarTilePosition.make(
            coordinate: CLLocationCoordinate2D(latitude: 61.727, longitude: 17.105),
            zoom: 7
        )
        XCTAssertNotNil(position)
        XCTAssertEqual(position?.x, 70)
        XCTAssertEqual(position?.y, 42)
        XCTAssertTrue((0..<512).contains(position!.pixelX))
        XCTAssertTrue((0..<512).contains(position!.pixelY))
    }

    func testAntimeridianWrapsPositive180ToFirstTile() {
        let east = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 180), zoom: 7)
        let west = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: -180), zoom: 7)
        XCTAssertEqual(east, west)
        XCTAssertEqual(east?.x, 0)
    }

    func testLongitudeBeyondAntimeridianWraps() {
        let wrapped = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 181), zoom: 7)
        let equivalent = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: -179), zoom: 7)
        XCTAssertEqual(wrapped, equivalent)
    }

    func testMercatorLatitudeIsClampedAndPixelIndicesStayInBounds() {
        let north = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 90, longitude: 17), zoom: 12)
        let south = RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: -90, longitude: 17), zoom: 12)
        XCTAssertEqual(north?.y, 0)
        XCTAssertEqual(south?.y, 4095)
        for position in [north, south].compactMap({ $0 }) {
            XCTAssertTrue((0..<4096).contains(position.x))
            XCTAssertTrue((0..<4096).contains(position.y))
            XCTAssertTrue((0..<512).contains(position.pixelX))
            XCTAssertTrue((0..<512).contains(position.pixelY))
        }
    }

    func testRejectsNonFiniteAndInvalidCoordinatesOrZoom() {
        XCTAssertNil(RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: .nan, longitude: 0), zoom: 7))
        XCTAssertNil(RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 91, longitude: 0), zoom: 7))
        XCTAssertNil(RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: .infinity), zoom: 7))
        XCTAssertNil(RadarTilePosition.make(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0), zoom: 23))
    }
}
