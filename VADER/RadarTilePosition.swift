import CoreLocation
import Foundation

struct RadarTilePosition: Equatable {
    let x: Int
    let y: Int
    let pixelX: Int
    let pixelY: Int

    func offsetByPixels(dx: Int, dy: Int, zoom: Int, tileSize: Int = 512) -> RadarTilePosition? {
        guard zoom >= 0, zoom <= 22, tileSize > 0 else { return nil }
        let tileCount = 1 << zoom
        let globalX = x * tileSize + pixelX + dx
        let worldPixelHeight = tileCount * tileSize
        let globalY = min(worldPixelHeight - 1, max(0, y * tileSize + pixelY + dy))
        let rawTileX = Int(floor(Double(globalX) / Double(tileSize)))
        let rawTileY = globalY / tileSize
        let wrappedX = ((rawTileX % tileCount) + tileCount) % tileCount
        let boundedY = min(tileCount - 1, max(0, rawTileY))
        let localX = globalX - rawTileX * tileSize
        let localY = globalY % tileSize
        return RadarTilePosition(x: wrappedX, y: boundedY,
                                 pixelX: min(tileSize - 1, max(0, localX)),
                                 pixelY: min(tileSize - 1, max(0, localY)))
    }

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

        // Convert to bounded world-pixel coordinates before splitting into
        // tile and pixel components. Clamping only the tile index is not
        // enough: at the Mercator poles the floating-point remainder can be
        // slightly negative and incorrectly produce pixel 511 in tile 0.
        let worldPixelLimit = tileCount * tileSize
        let globalX = Int(floor(xPosition * Double(tileSize)))
        let globalY = min(worldPixelLimit - 1, max(0, Int(floor(yPosition * Double(tileSize)))))
        let wrappedGlobalX = ((globalX % worldPixelLimit) + worldPixelLimit) % worldPixelLimit
        let x = wrappedGlobalX / tileSize
        let y = globalY / tileSize
        let pixelX = wrappedGlobalX % tileSize
        let pixelY = globalY % tileSize
        return RadarTilePosition(x: x, y: y, pixelX: pixelX, pixelY: pixelY)
    }
}
