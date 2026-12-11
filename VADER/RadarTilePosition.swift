import CoreLocation
import Foundation

struct RadarTilePosition: Equatable {
    let x: Int
    let y: Int
    let pixelX: Int
    let pixelY: Int

    static func make(coordinate: CLLocationCoordinate2D, zoom: Int, tileSize: Int = 512) -> RadarTilePosition? {
        guard zoom >= 0, zoom <= 22, tileSize > 0,
              coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              (-90.0...90.0).contains(coordinate.latitude) else { return nil }

        let tileCount = 1 << zoom
        // Web Mercator wraps longitude at the antimeridian. Map +180° to
        // the first tile rather than producing the out-of-range tile x == n.
        let longitude = (coordinate.longitude + 180.0).truncatingRemainder(dividingBy: 360.0)
        let normalizedLongitude = (longitude < 0 ? longitude + 360.0 : longitude) - 180.0
        let latitude = min(85.05112878, max(-85.05112878, coordinate.latitude))
        let xPosition = (normalizedLongitude + 180.0) / 360.0 * Double(tileCount)
        let radians = latitude * .pi / 180.0
        let yPosition = (1.0 - log(tan(radians) + 1.0 / cos(radians)) / .pi) / 2.0 * Double(tileCount)

        let x = min(tileCount - 1, max(0, Int(floor(xPosition))))
        let y = min(tileCount - 1, max(0, Int(floor(yPosition))))
        let pixelX = min(tileSize - 1, max(0, Int((xPosition - floor(xPosition)) * Double(tileSize))))
        let pixelY = min(tileSize - 1, max(0, Int((yPosition - floor(yPosition)) * Double(tileSize))))
        return RadarTilePosition(x: x, y: y, pixelX: pixelX, pixelY: pixelY)
    }
}
