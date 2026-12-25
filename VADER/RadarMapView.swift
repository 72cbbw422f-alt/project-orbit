import SwiftUI
import MapLibre
import UIKit

private enum RadarProvider: String {
    case smhi = "SMHI komposit"
    case rainViewer = "RainViewer"
    case libreWXR = "LibreWXR"
}

private enum RadarImageError: LocalizedError {
    case httpStatus(Int, String?)
    case invalidImage

    var errorDescription: String? {
        switch self {
        case .httpStatus(_, let hint):
            // User-facing status stays human-readable; HTTP codes belong in logs.
            return hint ?? "Radarkällan svarade med ett fel."
        case .invalidImage:
            return "Svaret kunde inte avkodas som PNG-radarbild"
        }
    }
}

private enum RadarFeedError: LocalizedError {
    case staleFrame(provider: String, ageMinutes: Int)

    var errorDescription: String? {
        switch self {
        case .staleFrame(let provider, let ageMinutes):
            return "\(provider) har ingen tillräckligt aktuell radarbild (senaste observationen är \(ageMinutes) minuter gammal)."
        }
    }
}

private struct RadarFrame: Identifiable, Equatable {
    let time: Date
    let path: String
    let provider: RadarProvider
    var id: TimeInterval { time.timeIntervalSince1970 }
}

private enum RadarService {
    private typealias TilePixels = RadarTilePixels

    private struct TileCoordinate: Hashable {
        let x: Int
        let y: Int
    }

    // Multiple place probes share one in-flight request per exact tile key.
    private static let tilePixelRequestCoordinator = TilePixelRequestCoordinator()

    private final class TilePixelCacheEntry: NSObject {
        let pixels: [UInt8]
        let width: Int
        let height: Int

        init(pixels: [UInt8], width: Int, height: Int) {
            self.pixels = pixels
            self.width = width
            self.height = height
        }
    }

    // Tile probes often revisit the same frame while the selected place or
    // scrubber changes. Keep a bounded in-memory cache to avoid downloading
    // and decoding identical neighboring tiles repeatedly.
    private static let tilePixelCache: NSCache<NSString, TilePixelCacheEntry> = {
        let cache = NSCache<NSString, TilePixelCacheEntry>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    // LibreWXR/RainViewer normally publish a new observed frame every ten minutes.
    // Permit a short upstream delay, but never silently call an old image live.
    private static let maximumObservedFrameAge: TimeInterval = 20 * 60
    private static let allowedFutureClockSkew: TimeInterval = 5 * 60

    private static func validateFreshness(of frames: [RadarFrame], provider: String) throws {
        guard let latest = frames.last(where: { $0.time <= Date() }) else {
            throw URLError(.dataNotAllowed)
        }
        let age = Date().timeIntervalSince(latest.time)
        guard age >= -allowedFutureClockSkew,
              age <= maximumObservedFrameAge else {
            throw RadarFeedError.staleFrame(provider: provider, ageMinutes: max(0, Int(age / 60)))
        }
    }

    private struct RainViewerManifest: Decodable {
        struct Radar: Decodable {
            struct Frame: Decodable {
                let time: TimeInterval
                let path: String
            }
            let past: [Frame]
            let nowcast: [Frame]?
        }
        let host: String
        let radar: Radar
    }

    static func loadFrames(coordinate: CLLocationCoordinate2D) async throws -> (String, RadarProvider, [RadarFrame], String?) {
        // LibreWXR's tiled radar is the preferred display source. It was
        // verified in the app and avoids the blank-looking full-composite
        // image path seen on some devices. Validate a real tile before use.
        do {
            let (host, frames) = try await loadLibreWXRFrames()
            guard let latestObserved = frames.last(where: { $0.time <= Date() }) else {
                throw URLError(.dataNotAllowed)
            }
            try await validateTile(host: host, frame: latestObserved, coordinate: coordinate)
            return (host, .libreWXR, frames, nil)
        } catch {
            // Cancellation is a caller decision (for example, leaving the radar
            // screen), not a provider failure. Never start fallback network work
            // after the requesting task has been cancelled.
            guard !Task.isCancelled else { throw CancellationError() }
            let libreError = "LibreWXR:s radarbild kunde inte hämtas"
            // SMHI remains an independent fallback using its official composite.
            do {
                let frames = try await loadSMHIFrames()
                guard frames.contains(where: { $0.time <= Date() }) else {
                    throw URLError(.dataNotAllowed)
                }
                return ("", .smhi, frames, libreError)
            } catch {
                guard !Task.isCancelled else { throw CancellationError() }
                let smhiError = smhiFailureDescription(error)
                // RainViewer is the final independent fallback.
                let (host, frames) = try await loadRainViewerFrames()
                guard let latest = frames.last(where: { $0.time <= Date() }) else {
                    throw URLError(.dataNotAllowed)
                }
                try await validateTile(host: host, frame: latest, coordinate: coordinate)
                return (host, .rainViewer, frames, "\(libreError) • SMHI: \(smhiError)")
            }
        }
    }

    private static func tileURL(host: String, frame: RadarFrame, coordinate: CLLocationCoordinate2D, zoom: Double) throws -> URL {
        guard let position = RadarTilePosition.make(coordinate: coordinate, zoom: Int(zoom)) else {
            throw URLError(.badURL)
        }
        let x = position.x
        let y = position.y
        let normalizedHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedFramePath = frame.path.hasPrefix("/") ? frame.path : "/\(frame.path)"
        let path = "\(normalizedHost)\(normalizedFramePath)/512/\(Int(zoom))/\(x)/\(y)/10/1_1.png"
        guard let url = URL(string: path) else { throw URLError(.badURL) }
        return url
    }

    static func validateTile(host: String, frame: RadarFrame, coordinate: CLLocationCoordinate2D) async throws {
        let url = try tileURL(host: host, frame: frame, coordinate: coordinate, zoom: 7)
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("image/png,image/*;q=0.8", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let image = UIImage(data: data), image.cgImage != nil else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            // The response body may be an HTML error page (or contain proxy
            // diagnostics). Do not surface raw server content or request URLs.
            throw RadarImageError.httpStatus(status, "LibreWXR:s radartile är inte tillgänglig")
        }
    }

    private static func smhiFailureDescription(_ error: Error) -> String {
        if let radarError = error as? RadarImageError {
            return radarError.localizedDescription
        }
        if let feedError = error as? RadarFeedError {
            return feedError.localizedDescription
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotLoadFromNetwork: return "SMHI:s senaste bild är för gammal"
            case .cannotParseResponse: return "SMHI:s bildlista kunde inte tolkas"
            case .timedOut: return "SMHI svarade inte i tid"
            case .notConnectedToInternet, .networkConnectionLost: return "Nätverksfel mot SMHI"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: return "SMHI:s server kunde inte nås"
            case .badServerResponse: return "SMHI skickade ett ogiltigt serversvar"
            default: return "SMHI:s radarflöde kunde inte läsas"
            }
        }
        return "SMHI:s bildlista kunde inte tolkas"
    }

    private struct SMHIDayResponse: Decodable {
        struct FileEntry: Decodable {
            struct Format: Decodable {
                let key: String
                let link: String
            }
            let valid: String
            let formats: [Format]
        }
        let files: [FileEntry]
    }

    private static func loadSMHIFrames() async throws -> [RadarFrame] {
        // Open Data API migration verified against the live SMHI product listing.
        // Use SMHI's current Open Data API. The legacy data-download PNG
        // directory can return HTTP 401 even while the open API is healthy.
        let base = "https://opendata-download-radar.smhi.se/api/version/latest/area/sweden/product/comp"
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today

        var days = [today]
        if now.timeIntervalSince(today) < 60 * 60 {
            days.append(yesterday)
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        var frames: [RadarFrame] = []
        for day in days {
            let components = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = components.year, let month = components.month, let date = components.day,
                  let url = URL(string: String(format: "%@/%04d/%02d/%02d.json?format=png", base, year, month, date)) else {
                continue
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Regnvakt iOS", forHTTPHeaderField: "User-Agent")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            if http.statusCode == 404 { continue }
            guard http.statusCode == 200 else {
                // Never expose upstream HTML/error bodies in the app UI.
                // Keep the fallback status concise and provider-specific.
                throw RadarImageError.httpStatus(http.statusCode, "SMHI:s radarlista är inte tillgänglig")
            }

            let listing = try JSONDecoder().decode(SMHIDayResponse.self, from: data)
            for entry in listing.files {
                guard let timestamp = formatter.date(from: entry.valid),
                      let png = entry.formats.first(where: { $0.key.lowercased() == "png" }),
                      let imageURL = URL(string: png.link),
                      imageURL.scheme == "https" else { continue }
                frames.append(RadarFrame(time: timestamp, path: imageURL.absoluteString, provider: .smhi))
            }
        }

        let sorted = Dictionary(grouping: frames, by: { $0.time })
            .compactMap { $0.value.first }
            .sorted { $0.time < $1.time }
        let recent = Array(sorted.filter { $0.time <= now }.suffix(25))
        guard let newestFrame = recent.last else { throw URLError(.cannotParseResponse) }

        let age = now.timeIntervalSince(newestFrame.time)
        guard age >= -5 * 60, age <= maximumObservedFrameAge else {
            throw RadarFeedError.staleFrame(provider: "SMHI", ageMinutes: max(0, Int(age / 60)))
        }

        // Verify the exact API-provided display PNG before selecting SMHI.
        _ = try await loadImage(for: newestFrame)
        return recent
    }

    static func loadLibreWXRFrames() async throws -> (String, [RadarFrame]) {
        let url = URL(string: "https://api.librewxr.net/public/weather-maps.json")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Regnvakt iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let manifest = try JSONDecoder().decode(RainViewerManifest.self, from: data)
        let past = manifest.radar.past.map {
            RadarFrame(time: Date(timeIntervalSince1970: $0.time), path: $0.path, provider: .libreWXR)
        }.sorted { $0.time < $1.time }
        let nowcast = (manifest.radar.nowcast ?? []).map {
            RadarFrame(time: Date(timeIntervalSince1970: $0.time), path: $0.path, provider: .libreWXR)
        }
        let frames = (past + nowcast).sorted { $0.time < $1.time }
        guard !past.isEmpty else { throw URLError(.dataNotAllowed) }
        // Reject stale observed data before tile validation. A valid PNG tile
        // can still be an old cached observation and must not be called live.
        let observed = past.sorted { $0.time < $1.time }
        try validateFreshness(of: observed, provider: "LibreWXR")
        // Nowcast tiles are included for playback but never used to determine
        // the freshness of the observed radar feed.
        return (manifest.host, Array(frames.suffix(31)))
    }

    static func loadRainViewerFrames() async throws -> (String, [RadarFrame]) {
        let url = URL(string: "https://api.rainviewer.com/public/weather-maps.json")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Regnvakt iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let manifest = try JSONDecoder().decode(RainViewerManifest.self, from: data)
        let frames = manifest.radar.past.map {
            RadarFrame(time: Date(timeIntervalSince1970: $0.time), path: $0.path, provider: .rainViewer)
        }.sorted { $0.time < $1.time }
        guard !frames.isEmpty else { throw URLError(.dataNotAllowed) }
        try validateFreshness(of: frames, provider: "RainViewer")
        return (manifest.host, Array(frames.suffix(25)))
    }

    private static func fetchTilePixels(host: String, framePath: String, zoom: Int, x: Int, y: Int) async throws -> (Int, Int, [UInt8], Int, Int) {
        let key = "\(host)|\(framePath)|\(zoom)|\(x)|\(y)"
        try Task.checkCancellation()
        if let cached = tilePixelCache.object(forKey: key as NSString) {
            return (x, y, cached.pixels, cached.width, cached.height)
        }

        let tile = try await tilePixelRequestCoordinator.value(for: key) {
            try await downloadTilePixels(host: host, framePath: framePath, zoom: zoom, x: x, y: y, cacheKey: key)
        }
        try Task.checkCancellation()
        return (tile.x, tile.y, tile.pixels, tile.width, tile.height)
    }

    private static func downloadTilePixels(
        host: String,
        framePath: String,
        zoom: Int,
        x: Int,
        y: Int,
        cacheKey: String
    ) async throws -> TilePixels {
        try Task.checkCancellation()
        if let cached = tilePixelCache.object(forKey: cacheKey as NSString) {
            return TilePixels(x: x, y: y, pixels: cached.pixels, width: cached.width, height: cached.height)
        }

        let urlString = "\(host)\(framePath)/512/\(zoom)/\(x)/\(y)/10/1_1.png"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data),
              let cgImage = image.cgImage else { throw URLError(.cannotDecodeContentData) }

        let width = cgImage.width
        let height = cgImage.height
        guard width == 512, height == 512 else { throw URLError(.cannotDecodeContentData) }
        let bytesPerPixel = 4
        var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * bytesPerPixel,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { throw URLError(.cannotDecodeContentData) }
        try Task.checkCancellation()
        tilePixelCache.setObject(
            TilePixelCacheEntry(pixels: pixels, width: width, height: height),
            forKey: cacheKey as NSString,
            cost: pixels.count
        )
        return TilePixels(x: x, y: y, pixels: pixels, width: width, height: height)
    }

    static func hasPrecipitation(host: String, frame: RadarFrame, coordinate: CLLocationCoordinate2D) async throws -> Bool {
        try Task.checkCancellation()
        let zoom = frame.provider == .libreWXR ? 12 : 7
        guard let center = RadarTilePosition.make(coordinate: coordinate, zoom: zoom) else {
            throw URLError(.badURL)
        }
        let normalizedHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedFramePath = frame.path.hasPrefix("/") ? frame.path : "/\(frame.path)"

        // Resolve every pixel in the 5x5 probe to its real tile. At most four
        // tiles are needed, and duplicate requests are removed before fetching.
        var samples: [(tile: TileCoordinate, pixelX: Int, pixelY: Int)] = []
        var tileCoordinates = Set<TileCoordinate>()
        for dy in -2...2 {
            for dx in -2...2 {
                guard let point = center.offsetByPixels(dx: dx, dy: dy, zoom: zoom) else { continue }
                let tile = TileCoordinate(x: point.x, y: point.y)
                samples.append((tile, point.pixelX, point.pixelY))
                tileCoordinates.insert(tile)
            }
        }

        let tiles = try await withThrowingTaskGroup(of: (TileCoordinate, [UInt8], Int, Int).self) { group in
            for tile in tileCoordinates {
                group.addTask {
                    let result = try await fetchTilePixels(host: normalizedHost, framePath: normalizedFramePath,
                                                           zoom: zoom, x: tile.x, y: tile.y)
                    return (tile, result.2, result.3, result.4)
                }
            }
            var result: [TileCoordinate: (pixels: [UInt8], width: Int, height: Int)] = [:]
            for try await (tile, pixels, width, height) in group {
                try Task.checkCancellation()
                result[tile] = (pixels, width, height)
            }
            return result
        }

        try Task.checkCancellation()
        var opaqueSamples = 0
        for sample in samples {
            guard let tile = tiles[sample.tile],
                  sample.pixelX < tile.width, sample.pixelY < tile.height else { continue }
            let alphaIndex = (sample.pixelY * tile.width + sample.pixelX) * 4 + 3
            if tile.pixels[alphaIndex] > 24 { opaqueSamples += 1 }
        }
        return opaqueSamples >= 2
    }

    static func loadImage(for frame: RadarFrame) async throws -> UIImage {
        guard frame.provider == .smhi, let url = URL(string: frame.path) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("image/png,image/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("Regnvakt iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard http.statusCode == 200 else {
            // Do not leak upstream HTML, authentication challenges or proxy text.
            throw RadarImageError.httpStatus(http.statusCode, "SMHI:s radarbild är inte tillgänglig")
        }
        guard let image = UIImage(data: data),
              image.cgImage != nil,
              image.size.width >= 256,
              image.size.height >= 256 else {
            throw RadarImageError.invalidImage
        }
        return image
    }
}


private struct WindSample: Identifiable {
    let id: Int
    let latitude: Double
    let longitude: Double
    let speed: Double
    let direction: Double
    let gust: Double
    let temperature: Double
    let cloudCover: Double
    let precipitationType: Int
    let precipitation: Double
    let hasValidWind: Bool
}



private struct WindScreenPoint: Identifiable {
    let id: Int
    let x: Double
    let y: Double
}

private enum WindLayer: String, CaseIterable {
    case speed = "Vind"
    case gust = "Byvind"
}

private struct RadarLayerButton: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    private let accent = Color(red: 0.98, green: 0.62, blue: 0.43)



    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .foregroundStyle(isSelected ? accent : .white.opacity(0.62))
            .frame(maxWidth: .infinity)
            .frame(height: 66)
            .background {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.12) : Color.white.opacity(0.025))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(isSelected ? accent.opacity(0.46) : .white.opacity(0.045), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
private struct WindFieldOverlay: View {
    private typealias WindVector = (u: Double, v: Double, speed: Double)

    let samples: [WindSample]
    let projectedPoints: [WindScreenPoint]
    let show: Bool
    let gustMode: Bool

    private let nx = 64
    private let ny = 48

    // This derived field depends only on model samples, projection and gust mode.
    // Keep it outside TimelineView so 8 Hz particle animation does not rebuild
    // the 64×48 interpolation grid on every animation tick. The overlay is always
    // present in the view hierarchy, so skip all sample filtering and interpolation
    // while the wind layer is hidden.
    private var fieldGrid: [WindVector] {
        var grid = [WindVector](repeating: (0, 0, 0), count: nx * ny)
        guard show else { return grid }
        let validWindSamples = samples.filter(\.hasValidWind)
        guard validWindSamples.count >= 9, projectedPoints.count == samples.count else { return grid }
        let screenPositions = Dictionary(uniqueKeysWithValues: projectedPoints.map { ($0.id, $0) })
        // Ignore samples far beyond the visible viewport. The model grid already
        // includes a deliberate geographic margin, so a loose screen-space bound
        // preserves edge support while preventing distant samples from biasing
        // the interpolation after a pan or zoom.
        let visibleSamples = validWindSamples.filter { sample in
            guard let point = screenPositions[sample.id] else { return false }
            return point.x >= -0.35 && point.x <= 1.35 &&
                   point.y >= -0.35 && point.y <= 1.35
        }
        let interpolationSamples = visibleSamples.count >= 9 ? visibleSamples : validWindSamples

        for gy in 0..<ny {
            for gx in 0..<nx {
                let px = (Double(gx) + 0.5) / Double(nx)
                let py = (Double(gy) + 0.5) / Double(ny)
                var total = 0.0
                var u = 0.0
                var v = 0.0
                var speed = 0.0
                for sample in interpolationSamples {
                    guard let projected = screenPositions[sample.id] else { continue }
                    let dx = px - projected.x
                    let dy = py - projected.y
                    let weight = 1.0 / max(dx * dx + dy * dy, 0.0025)
                    let magnitude = gustMode ? sample.gust : sample.speed
                    let radians = sample.direction * .pi / 180
                    u += -sin(radians) * magnitude * weight
                    v += -cos(radians) * magnitude * weight
                    speed += magnitude * weight
                    total += weight
                }
                if total > 0 {
                    grid[gy * nx + gx] = (u / total, v / total, speed / total)
                }
            }
        }
        return grid
    }

    private func tint(_ speed: Double) -> Color {
        switch speed {
        case ..<4: return Color(red: 0.34, green: 0.76, blue: 0.88)
        case ..<8: return Color(red: 0.34, green: 0.78, blue: 0.58)
        case ..<12: return Color(red: 0.88, green: 0.73, blue: 0.30)
        case ..<17: return Color(red: 0.88, green: 0.52, blue: 0.32)
        default: return Color(red: 0.86, green: 0.36, blue: 0.40)
        }
    }

    var body: some View {
        let fieldGrid = self.fieldGrid
        let hasEnoughWindSamples = samples.lazy.filter(\.hasValidWind).prefix(9).count == 9
        TimelineView(.animation(minimumInterval: 1.0 / 8.0, paused: !show || !hasEnoughWindSamples)) { timeline in
            Canvas { context, size in
                // Temperature samples can remain valid when wind variables are
                // missing. Do not animate zero-vector particles in that case.
                guard show, hasEnoughWindSamples else { return }

                func vector(at point: CGPoint) -> WindVector {
                    let gx = min(Double(nx - 1), max(0, Double(point.x / max(size.width, 1)) * Double(nx) - 0.5))
                    let gy = min(Double(ny - 1), max(0, Double(point.y / max(size.height, 1)) * Double(ny) - 0.5))
                    let x0 = min(nx - 1, max(0, Int(gx)))
                    let y0 = min(ny - 1, max(0, Int(gy)))
                    let x1 = min(nx - 1, x0 + 1)
                    let y1 = min(ny - 1, y0 + 1)
                    let tx = gx - Double(x0)
                    let ty = gy - Double(y0)
                    let a = fieldGrid[y0 * nx + x0]
                    let b = fieldGrid[y0 * nx + x1]
                    let c = fieldGrid[y1 * nx + x0]
                    let d = fieldGrid[y1 * nx + x1]
                    func blend(_ key: (WindVector) -> Double) -> Double {
                        let top = key(a) * (1 - tx) + key(b) * tx
                        let bottom = key(c) * (1 - tx) + key(d) * tx
                        return top * (1 - ty) + bottom * ty
                    }
                    return (blend { $0.u }, blend { $0.v }, blend { $0.speed })
                }

                let now = timeline.date.timeIntervalSinceReferenceDate
                // Fewer, longer-lived trails create a calmer visual field and
                // leave more rendering headroom on older iPhones.
                let particleCount = 180
                for index in 0..<particleCount {
                    // Deterministic pseudo-random seed points; particles drift continuously
                    // through the interpolated Open-Meteo wind field and then respawn.
                    let seedX = CGFloat((index * 377 + 113) % 997) / 997.0
                    let seedY = CGFloat((index * 613 + 271) % 991) / 991.0
                    let seed = CGPoint(x: seedX * size.width, y: seedY * size.height)
                    let duration = 4.8 + Double((index * 7) % 13) * 0.43
                    let phase = (now / duration + Double(index) * 0.137).truncatingRemainder(dividingBy: 1.0)
                    let progress = phase * 64.0
                    let steps = Int(progress)
                    let remainder = progress - Double(steps)
                    var point = seed
                    var trail: [CGPoint] = [seed]
                    var localSpeed = 0.0

                    for _ in 0..<steps {
                        let field = vector(at: point)
                        let firstMagnitude = max(0.1, hypot(field.u, field.v))
                        let step = min(5.5, max(2.4, firstMagnitude * 0.42))
                        let midpoint = CGPoint(
                            x: point.x + CGFloat(field.u / firstMagnitude) * step * 0.5,
                            y: point.y - CGFloat(field.v / firstMagnitude) * step * 0.5
                        )
                        let midField = vector(at: midpoint)
                        localSpeed = midField.speed
                        let magnitude = max(0.1, hypot(midField.u, midField.v))
                        point = CGPoint(
                            x: point.x + CGFloat(midField.u / magnitude) * step,
                            y: point.y - CGFloat(midField.v / magnitude) * step
                        )
                        if point.x < -8 || point.x > size.width + 8 || point.y < -8 || point.y > size.height + 8 {
                            break
                        }
                        trail.append(point)
                    }

                    // A fractional final integration step removes the visible
                    // one-pixel jumps caused by rounding particle progress to frames.
                    if remainder > 0.015,
                       point.x >= -8, point.x <= size.width + 8,
                       point.y >= -8, point.y <= size.height + 8 {
                        let field = vector(at: point)
                        localSpeed = field.speed
                        let magnitude = max(0.1, hypot(field.u, field.v))
                        let step = min(6.5, max(2.8, magnitude * 0.48)) * remainder
                        point = CGPoint(
                            x: point.x + CGFloat(field.u / magnitude) * step,
                            y: point.y - CGFloat(field.v / magnitude) * step
                        )
                        trail.append(point)
                    }

                    guard let head = trail.last else { continue }
                    let color = tint(localSpeed)
                    if trail.count > 2 {
                        let visibleTrail = Array(trail.suffix(36))
                        var smoothPath = Path()
                        smoothPath.move(to: visibleTrail[0])
                        if visibleTrail.count > 2 {
                            for index in 1..<(visibleTrail.count - 1) {
                                let midpoint = CGPoint(
                                    x: (visibleTrail[index].x + visibleTrail[index + 1].x) * 0.5,
                                    y: (visibleTrail[index].y + visibleTrail[index + 1].y) * 0.5
                                )
                                smoothPath.addQuadCurve(to: midpoint, control: visibleTrail[index])
                            }
                        }
                        if let last = visibleTrail.last {
                            smoothPath.addLine(to: last)
                        }
                        // Soft halo plus a fine luminous core gives the trails
                        // the continuous, fluid appearance expected from a wind map.
                        context.stroke(smoothPath, with: .color(color.opacity(0.085)),
                                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        context.stroke(
                            smoothPath,
                            with: .linearGradient(
                                Gradient(colors: [color.opacity(0.015), color.opacity(0.62)]),
                                startPoint: visibleTrail[0],
                                endPoint: head
                            ),
                            style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)
                        )
                    }
                    let radius: CGFloat = 0.9 + CGFloat(min(localSpeed, 20)) * 0.035
                    let halo = Path(ellipseIn: CGRect(x: head.x - radius * 2.2, y: head.y - radius * 2.2,
                                                      width: radius * 4.4, height: radius * 4.4))
                    context.fill(halo, with: .color(color.opacity(0.16)))
                    let particle = Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius,
                                                          width: radius * 2, height: radius * 2))
                    context.fill(particle, with: .color(color.opacity(0.96)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}


private struct TemperatureFieldOverlay: View {
    let samples: [WindSample]
    let projectedPoints: [WindScreenPoint]
    let show: Bool

    // Keep the compact raster from build 1177.1. Interpolation is prepared
    // before Canvas drawing so map redraws only paint cached cell values.
    private let columns = 72
    private let rows = 54

    private func tint(_ value: Double, minimum: Double, maximum: Double) -> Color {
        // Local contrast keeps real temperature differences visible over a
        // compact region. The legend reports the actual model min/max.
        let span = max(3.0, maximum - minimum)
        let lower = (minimum + maximum - span) / 2
        let position = min(1, max(0, (value - lower) / span))
        let stops: [(Double, SIMD3<Double>)] = [
            (0.00, SIMD3(0.10, 0.28, 0.86)),
            (0.20, SIMD3(0.08, 0.68, 0.98)),
            (0.40, SIMD3(0.12, 0.82, 0.72)),
            (0.60, SIMD3(0.38, 0.82, 0.30)),
            (0.78, SIMD3(0.96, 0.82, 0.20)),
            (0.90, SIMD3(0.98, 0.48, 0.18)),
            (1.00, SIMD3(0.86, 0.18, 0.20))
        ]
        for index in 0..<(stops.count - 1) {
            let lowerStop = stops[index]
            let upperStop = stops[index + 1]
            if position <= upperStop.0 {
                let t = (position - lowerStop.0) / (upperStop.0 - lowerStop.0)
                let rgb = lowerStop.1 + (upperStop.1 - lowerStop.1) * t
                return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
            }
        }
        let rgb = stops.last!.1
        return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
    }

    // Keep interpolation and color scaling tied to exactly the same projected
    // samples. Using off-screen model points for the legend compresses the
    // visible contrast and can make a varied field look almost monochrome.
    private var visibleTemperatureSamples: [(point: CGPoint, value: Double)] {
        guard show else { return [] }
        let positions = Dictionary(uniqueKeysWithValues: projectedPoints.map { ($0.id, $0) })
        return samples.compactMap { sample in
            guard let point = positions[sample.id],
                  sample.temperature.isFinite,
                  point.x.isFinite, point.y.isFinite,
                  point.x >= -0.20, point.x <= 1.20,
                  point.y >= -0.20, point.y <= 1.20 else { return nil }
            return (CGPoint(x: point.x, y: point.y), sample.temperature)
        }
    }

    // Build the interpolation grid from the already-filtered visible samples.
    // The same sample snapshot also drives the legend, avoiding a second
    // projection dictionary and compactMap during each SwiftUI body evaluation.
    private func makeTemperatureGrid(
        from valid: [(point: CGPoint, value: Double)]
    ) -> [Double] {
        guard show, valid.count >= 9 else { return [] }

        var values = [Double](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x = (Double(column) + 0.5) / Double(columns)
                let y = (Double(row) + 0.5) / Double(rows)
                var weighted = 0.0
                var total = 0.0
                for sample in valid {
                    let dx = x - sample.point.x
                    let dy = y - sample.point.y
                    let distanceSquared = dx * dx + dy * dy
                    // A steeper inverse-distance curve preserves local gradients
                    // instead of averaging the whole viewport into one color.
                    let weight = 1.0 / pow(max(distanceSquared, 0.0016), 1.35)
                    weighted += sample.value * weight
                    total += weight
                }
                if total > 0 {
                    values[row * columns + column] = weighted / total
                }
            }
        }
        return values
    }

    var body: some View {
        let visibleSamples = visibleTemperatureSamples
        let grid = makeTemperatureGrid(from: visibleSamples)
        let values = visibleSamples.map(\.value)
        let minimum = values.min() ?? -1.5
        let maximum = values.max() ?? 1.5
        Canvas { context, size in
            guard show, grid.count == columns * rows,
                  size.width > 0, size.height > 0 else { return }
            let cellWidth = size.width / CGFloat(columns)
            let cellHeight = size.height / CGFloat(rows)
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 2))
                for row in 0..<rows {
                    for column in 0..<columns {
                        let value = grid[row * columns + column]
                        let rect = CGRect(
                            x: CGFloat(column) * cellWidth - 0.75,
                            y: CGFloat(row) * cellHeight - 0.75,
                            width: cellWidth + 1.5,
                            height: cellHeight + 1.5
                        )
                        layer.fill(Path(rect), with: .color(tint(value, minimum: minimum, maximum: maximum).opacity(0.28)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum SWEREF99 {
    static func toWGS84(easting: Double, northing: Double) -> CLLocationCoordinate2D {
        let a = 6378137.0
        let f = 1.0 / 298.257222101
        let k0 = 0.9996
        let e2 = f * (2 - f)
        let n = f / (2 - f)
        let A = a / (1 + n) * (1 + pow(n, 2) / 4 + pow(n, 4) / 64)
        let b1 = n / 2 - 2 * pow(n, 2) / 3 + 5 * pow(n, 3) / 16 + 41 * pow(n, 4) / 180
        let b2 = 13 * pow(n, 2) / 48 - 3 * pow(n, 3) / 5 + 557 * pow(n, 4) / 1440
        let b3 = 61 * pow(n, 3) / 240 - 103 * pow(n, 4) / 140
        let b4 = 49561 * pow(n, 4) / 161280
        let xi = northing / (k0 * A)
        let eta = (easting - 500000) / (k0 * A)
        let xiP = xi - b1 * sin(2 * xi) * cosh(2 * eta) - b2 * sin(4 * xi) * cosh(4 * eta)
            - b3 * sin(6 * xi) * cosh(6 * eta) - b4 * sin(8 * xi) * cosh(8 * eta)
        let etaP = eta - b1 * cos(2 * xi) * sinh(2 * eta) - b2 * cos(4 * xi) * sinh(4 * eta)
            - b3 * cos(6 * xi) * sinh(6 * eta) - b4 * cos(8 * xi) * sinh(8 * eta)
        let sinhEta = sinh(etaP)
        let tauP = sin(xiP) / sqrt(sinhEta * sinhEta + cos(xiP) * cos(xiP))
        var tau = tauP
        for _ in 0..<5 {
            let tauE = tau * sqrt(e2)
            let sigma = sinh(0.5 * (log(1 + tauE) - log(1 - tauE)))
            let next = tau * sqrt(1 + sigma * sigma) - sigma * sqrt(1 + tau * tau)
            if abs(next - tau) < 1e-13 { tau = next; break }
            tau = next
        }
        let latitude = atan(tau)
        let longitude = atan2(sinhEta, cos(xiP)) + 15.0 * .pi / 180.0
        return CLLocationCoordinate2D(latitude: latitude * 180 / .pi, longitude: longitude * 180 / .pi)
    }

    static var imageQuad: MLNCoordinateQuad {
        // SMHI documents these EPSG:3006 image corners in its radar README.
        let sw = toWGS84(easting: 126648, northing: 5983984)
        let ne = toWGS84(easting: 1075693, northing: 7771252)
        let nw = toWGS84(easting: 126648, northing: 7771252)
        let se = toWGS84(easting: 1075693, northing: 5983984)
        return MLNCoordinateQuad(topLeft: nw, bottomLeft: sw, bottomRight: se, topRight: ne)
    }
}

struct RadarMapView: View {
    let coordinate: CLLocationCoordinate2D?
    let place: String

    @State private var radarHost = "https://api.librewxr.net"
    @State private var provider: RadarProvider = .libreWXR
    @State private var frames: [RadarFrame] = []
    @State private var selectedIndex = 0
    @State private var scrubberIndex = 0.0
    @State private var selectedImage: UIImage?
    @State private var radarImageCache: [TimeInterval: UIImage] = [:]
    @State private var imageLoadID = UUID()
    @State private var imageLoadingID: UUID?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var radarSourceStatus: String?
    @State private var lastUpdated: Date?
    @State private var isPlaying = false
    @State private var radarFrameReady = true
    @State private var showRadar = true
    @State private var radarAtPlace = "Kontrollerar radar över vald plats…"
    @State private var radarPlaceRequestID = UUID()
    @State private var radarPlaceTask: Task<Void, Never>?
    @State private var nowcastRequestID = UUID()
    @State private var showTypeInfo = false
    @State private var nowcastPoints: [NowcastPoint] = []
    @State private var nowcastStatus = "Hämtar närprognos…"
    @State private var nowcastUpdated: Date?
    @State private var windSamples: [WindSample] = []
    @State private var windLayer: WindLayer = .speed
    @State private var showWind = false
    @State private var showTemperature = false
    @State private var showClouds = false
    @State private var showPrecipitationTypes = false
    @State private var recenterUserLocation = false
    @State private var windStatus = "Hämtar vindfält…"
    @State private var precipitationDiagnostics = "Väntar på modellvärden…"
    @State private var windUpdated: Date?
    // Center belonging to the last successfully fetched sample set.
    // Keep it separate from the camera's pending center while the user pans.
    @State private var windSamplesCenter: CLLocationCoordinate2D?
    @State private var windSamplesZoom: Double?
    @State private var windSamplesSize: CGSize?
    @State private var windScreenPoints: [WindScreenPoint] = []
    @State private var windMapCenter: CLLocationCoordinate2D?
    @State private var windMapZoom: Double = 7.0
    @State private var windMapSize: CGSize = CGSize(width: 390, height: 300)
    @State private var windRequestID = UUID()
    @State private var windRefreshTask: Task<Void, Never>?


    private var mapCoordinate: CLLocationCoordinate2D {
        let value = coordinate ?? CLLocationCoordinate2D(latitude: 61.7274, longitude: 17.1058)
        return CLLocationCoordinate2D(
            latitude: value.latitude.isFinite ? min(85, max(-85, value.latitude)) : 61.7274,
            longitude: value.longitude.isFinite ? min(180, max(-180, value.longitude)) : 17.1058
        )
    }

    private var coordinateKey: String {
        String(format: "%.5f,%.5f", mapCoordinate.latitude, mapCoordinate.longitude)
    }

    // Weather samples are intentionally retained while the Rain layer is active.
    // Before showing Wind or Temperature again, verify that the retained field
    // still represents the current camera footprint rather than just checking
    // whether the sample array is nonempty.
    private var windFieldNeedsRefresh: Bool {
        guard let samplesCenter = windSamplesCenter,
              let samplesZoom = windSamplesZoom,
              let samplesSize = windSamplesSize else { return true }
        let currentCenter = windMapCenter ?? mapCoordinate
        let sampleLocation = CLLocation(latitude: samplesCenter.latitude, longitude: samplesCenter.longitude)
        let currentLocation = CLLocation(latitude: currentCenter.latitude, longitude: currentCenter.longitude)
        let centerChanged = sampleLocation.distance(from: currentLocation) > 1_500
        let zoomChanged = abs(samplesZoom - windMapZoom) > 0.25
        let widthChanged = abs(samplesSize.width - windMapSize.width) > max(24, samplesSize.width * 0.10)
        let heightChanged = abs(samplesSize.height - windMapSize.height) > max(24, samplesSize.height * 0.10)
        return centerChanged || zoomChanged || widthChanged || heightChanged
    }

    @MainActor
    private func scheduleWindFieldRefresh(
        center: CLLocationCoordinate2D? = nil,
        zoom: Double? = nil,
        size: CGSize? = nil,
        debounceNanoseconds: UInt64 = 0
    ) {
        // Every wind/temperature refresh uses the same cancellable task slot.
        // Invalidate the previous response before cancelling its network task.
        windRequestID = UUID()
        windRefreshTask?.cancel()
        windRefreshTask = Task { @MainActor in
            if debounceNanoseconds > 0 {
                do {
                    try await Task.sleep(nanoseconds: debounceNanoseconds)
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }
            await refreshWindField(center: center, zoom: zoom, size: size)
        }
    }

    private var selectedFrame: RadarFrame? {
        frames.indices.contains(selectedIndex) ? frames[selectedIndex] : nil
    }

    private func radarFrameAgeText(for frame: RadarFrame) -> String {
        let delta = Int(Date().timeIntervalSince(frame.time) / 60)
        if delta < 0 { return "Prognos +\(abs(delta)) min" }
        if delta == 0 { return "Nyss observerad" }
        return "Observation • \(delta) min gammal"
    }

    private func radarFrameFreshnessColor(for frame: RadarFrame) -> Color {
        let age = Date().timeIntervalSince(frame.time)
        if age < 0 { return Color.cyan }
        if age <= 12 * 60 { return Color.green }
        if age <= 20 * 60 { return Color.orange }
        return Color.red
    }

    // Start at the newest observation, not the final array element: LibreWXR
    // appends future nowcast frames after the observed radar sequence.
    private var latestObservedFrameIndex: Int {
        frames.lastIndex(where: { $0.time <= Date() }) ?? max(0, frames.count - 1)
    }

    private var radarTileURL: String? {
        guard showRadar, let frame = selectedFrame, frame.provider == .rainViewer || frame.provider == .libreWXR else { return nil }
        let normalizedHost = radarHost.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedFramePath = frame.path.hasPrefix("/") ? frame.path : "/\(frame.path)"
        return "\(normalizedHost)\(normalizedFramePath)/512/{z}/{x}/{y}/10/1_1.png"
    }

    private var radarMapSection: some View {
        ZStack(alignment: .topLeading) {
            RegnvaktMapView(
                coordinate: mapCoordinate,
                radarImage: showRadar ? selectedImage : nil,
                radarTileURL: showRadar ? radarTileURL : nil,
                recenterUserLocation: recenterUserLocation,
                locationTitle: place,
                cloudSamples: windSamples,
                showClouds: showClouds,
                showPrecipitationTypes: showPrecipitationTypes,
                onWindProjectionChange: { points in windScreenPoints = points },
                onRadarFrameReady: { radarFrameReady = true },
                onRegionChange: { center, zoom, size in
                    windMapCenter = center
                    windMapZoom = zoom
                    if size.width > 0 && size.height > 0 { windMapSize = size }
                    // Invalidate any response for the previous camera position immediately.
                    windRequestID = UUID()
                    if showWind || showTemperature || showClouds || showPrecipitationTypes {
                        // Keep the last successful field visible at its own coordinates
                        // while the replacement request is debounced and fetched.
                        // WindFieldOverlay uses windSamplesCenter, never the pending camera center.
                        windStatus = windSamples.isEmpty
                            ? "Kartområdet ändras – hämtar nya modellvärden…"
                            : "Kartområdet ändras – visar senast hämtade data tills nya värden är klara…"
                        // On the first presentation there is no previous field
                        // to preserve. Start the model request immediately instead
                        // of adding the pan debounce to the initial loading delay.
                        // Once a field exists, keep debouncing camera movement.
                        scheduleWindFieldRefresh(
                            center: center,
                            zoom: zoom,
                            size: size,
                            debounceNanoseconds: windSamples.isEmpty ? 0 : 700_000_000
                        )
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            WindFieldOverlay(
                samples: windSamples,
                projectedPoints: windScreenPoints,
                show: showWind,
                gustMode: windLayer == .gust
            )
            .opacity(showWind ? 1 : 0)
            .animation(.easeInOut(duration: 0.38), value: showWind)
            .allowsHitTesting(false)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            TemperatureFieldOverlay(samples: windSamples, projectedPoints: windScreenPoints, show: showTemperature)
                .opacity(showTemperature ? 1 : 0)
                .animation(.easeInOut(duration: 0.38), value: showTemperature)
                .allowsHitTesting(false)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            HStack(spacing: 7) {
                Circle().fill(Color(red: 0.35, green: 0.88, blue: 0.83)).frame(width: 7, height: 7)
Text(showWind ? "VIND • OPEN-METEO" : (showTemperature ? "TEMPERATUR • OPEN-METEO" : (showPrecipitationTypes ? "NEDERBÖRDSTYP • OPEN-METEO" : (showClouds ? "MOLNTÄCKE • OPEN-METEO" : "RADAR • \(provider.rawValue.uppercased())"))))
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(0.8)
                    .foregroundStyle(.white)
                if showRadar && !showWind && !showClouds && !showPrecipitationTypes && provider == .libreWXR {
                    Link("LibreWXR • CC BY 4.0", destination: URL(string: "https://librewxr.net")!)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                } else if showRadar && !showWind && !showClouds && !showPrecipitationTypes && provider == .rainViewer {
                    Link("Weather data by RainViewer", destination: URL(string: "https://www.rainviewer.com")!)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                } else if showRadar && !showWind && !showClouds && !showPrecipitationTypes && provider == .smhi {
                    Link("Radar data by SMHI", destination: URL(string: "https://www.smhi.se/data/nederbord-och-fuktighet/nederbord")!)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text("© OpenStreetMap")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.black.opacity(0.48), in: Capsule())
            .padding(12)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 340)
    }
    private var radarWorkspace: some View {
        // One cohesive radar workspace: layer selection, layer-specific
        // controls and live context share a single visual surface.
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("KARTLAGER")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.48))
                    Text(showWind ? "Vindförhållanden" : (showTemperature ? "Temperatur" : "Nederbörd"))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                if let updated = (showWind || showTemperature || showClouds || showPrecipitationTypes) ? windUpdated : lastUpdated {
                    Label(updated.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.52))
                }
            }

            HStack(spacing: 7) {
                RadarLayerButton(title: "Regn", symbol: "cloud.rain.fill", isSelected: showRadar) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        showWind = false; showTemperature = false; showClouds = false
                        showPrecipitationTypes = false; showRadar = true; isPlaying = false
                    }
                    // Stop a pending weather-field refresh while Rain is selected.
                    // The last successful field remains cached and is freshness-checked
                    // before Wind or Temperature is shown again.
                    windRequestID = UUID()
                    windRefreshTask?.cancel()
                    windRefreshTask = nil
                    if frames.isEmpty { Task { await refreshRadar() } }
                    else { selectedIndex = latestObservedFrameIndex }
                }
                RadarLayerButton(title: "Vind", symbol: "wind", isSelected: showWind) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        showWind = true; showTemperature = false; showClouds = false
                        showPrecipitationTypes = false; showRadar = false; isPlaying = false
                    }
                    if windFieldNeedsRefresh {
                        // Refresh missing or outdated samples through the shared task slot.
                        // Rapid layer changes must not leave an untracked request running.
                        scheduleWindFieldRefresh(
                            center: windMapCenter ?? mapCoordinate,
                            zoom: windMapZoom,
                            size: windMapSize
                        )
                    }
                }
                RadarLayerButton(title: "Temperatur", symbol: "thermometer.medium", isSelected: showTemperature) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        showWind = false; showTemperature = true; showClouds = false
                        showPrecipitationTypes = false; showRadar = false; isPlaying = false
                    }
                    if windFieldNeedsRefresh {
                        // Refresh missing or outdated samples through the shared task slot
                        // so only the newest layer request can publish.
                        scheduleWindFieldRefresh(
                            center: windMapCenter ?? mapCoordinate,
                            zoom: windMapZoom,
                            size: windMapSize
                        )
                    }
                }
            }

            if showRadar, let selectedFrame {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button { selectedIndex = max(0, selectedIndex - 1) } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 12, weight: .bold))
                                .frame(width: 34, height: 34)
                                .background(.white.opacity(0.07), in: Circle())
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Circle().fill(radarFrameFreshnessColor(for: selectedFrame)).frame(width: 6, height: 6)
                                Text(provider.rawValue.uppercased())
                                    .font(.system(size: 9, weight: .heavy)).tracking(1.1)
                                    .foregroundStyle(.white.opacity(0.56))
                            }
                            Text(radarFrameAgeText(for: selectedFrame))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                        Spacer()
                        Text(selectedFrame.time.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                        Button { isPlaying.toggle() } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(red: 0.06, green: 0.09, blue: 0.13))
                                .frame(width: 36, height: 36)
                                .background(Color(red: 0.98, green: 0.62, blue: 0.43), in: Circle())
                        }
                        Button { selectedIndex = min(frames.count - 1, selectedIndex + 1) } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 12, weight: .bold))
                                .frame(width: 30, height: 34)
                        }
                    }
                    Slider(value: $scrubberIndex, in: 0...Double(max(0, frames.count - 1)), onEditingChanged: { editing in
                        if editing { isPlaying = false }
                        else { selectedIndex = min(max(0, Int(scrubberIndex.rounded())), frames.count - 1) }
                    })
                    .tint(Color(red: 0.98, green: 0.62, blue: 0.43))
                    .disabled(frames.count < 2)
                }
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }

            if showWind {
                VStack(spacing: 11) {
                    HStack(spacing: 8) {
                        ForEach(WindLayer.allCases, id: \.self) { layer in
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { windLayer = layer }
                                if windSamples.isEmpty { scheduleWindFieldRefresh() }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: layer == .gust ? "wind" : "wind")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(layer.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .foregroundStyle(windLayer == layer ? Color.white : .white.opacity(0.62))
                                .background(windLayer == layer ? Color(red: 0.98, green: 0.62, blue: 0.43).opacity(0.16) : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(windLayer == layer ? Color(red: 0.98, green: 0.62, blue: 0.43).opacity(0.5) : .white.opacity(0.06), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 7) {
                        Image(systemName: "wind").foregroundStyle(Color(red: 0.98, green: 0.62, blue: 0.43))
                        Text(windStatus)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(2)
                        Spacer(minLength: 4)
                    }
                    if let sample = windSamples.first(where: { $0.id == 40 }) {
                        if sample.hasValidWind {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(String(format: "%.1f", windLayer == .gust ? sample.gust : sample.speed))
                                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text("m/s")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.55))
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("VID KARTANS MITTPUNKT")
                                        .font(.system(size: 8, weight: .bold)).tracking(1)
                                        .foregroundStyle(.white.opacity(0.42))
                                    Text("\(Int(sample.direction.rounded()))° • \(windLayer == .gust ? "Byvind" : "Vind")")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                            }
                        } else {
                            Text("Vinddata saknas vid kartans mittpunkt.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.58))
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach([("0–4", Color.cyan), ("4–8", Color.green), ("8–12", Color.yellow), ("12–17", Color.orange), ("17+", Color.red)], id: \.0) { item in
                            HStack(spacing: 4) {
                                Circle().fill(item.1).frame(width: 6, height: 6)
                                Text(item.0).font(.system(size: 10, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(13)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else if showTemperature {
                VStack(alignment: .leading, spacing: 9) {
                    Text("LUFTTEMPERATUR • OPEN-METEO")
                        .font(.system(size: 9, weight: .bold)).tracking(1.1)
                        .foregroundStyle(.white.opacity(0.48))
                    if let center = windSamples.first(where: { $0.id == 40 }) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(String(format: "%.1f°", center.temperature))
                                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                            Text("vid kartans mittpunkt")
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.56))
                        }
                    }
                    Text(windStatus).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.68))
                }
                .padding(13)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else if showClouds || showPrecipitationTypes {
                VStack(alignment: .leading, spacing: 8) {
                    Text(showClouds ? "MOLNTÄCKE ÖVER KARTOMRÅDET" : "NEDERBÖRDSTYP ÖVER KARTAN")
                        .font(.system(size: 10, weight: .bold)).tracking(1)
                        .foregroundStyle(.white.opacity(0.56))
                    Text(showClouds ? windStatus : precipitationDiagnostics)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.72))
                }
                .padding(13)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .foregroundStyle(Color(red: 0.98, green: 0.62, blue: 0.43))
                        Text("RADARÖVERSIKT")
                            .font(.system(size: 9, weight: .bold)).tracking(1.1)
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    Text("Observerad nederbörd från \(provider.rawValue).")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.86))
                    if let radarSourceStatus {
                        Text(radarSourceStatus)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
        }
        .padding(14)
        .background(
            LinearGradient(colors: [
                Color(red: 0.105, green: 0.14, blue: 0.19),
                Color(red: 0.075, green: 0.105, blue: 0.15)
            ], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 23, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(.white.opacity(0.075), lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .animation(.easeInOut(duration: 0.22), value: showWind)
        .animation(.easeInOut(duration: 0.22), value: showTemperature)
        .animation(.easeInOut(duration: 0.22), value: showRadar)
    }

    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.055, blue: 0.085).ignoresSafeArea()
            ScrollView(showsIndicators: false) {
              VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("REGNVAKT")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(Color(red: 0.98, green: 0.58, blue: 0.40))
Text(showWind ? "Vindfält" : (showTemperature ? "Temperaturkarta" : "Nederbördsradar"))
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(place)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    Button {
                        recenterUserLocation.toggle()
                    } label: {
                        Image(systemName: "location.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.09), in: Circle())
                    }
                    .accessibilityLabel("Visa min aktuella position på kartan")
                    Button {
                        if showWind || showTemperature {
                            scheduleWindFieldRefresh(center: mapCoordinate)
                        } else {
                            Task { await refreshRadar() }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.09), in: Circle())
                    }
                    .accessibilityLabel("Uppdatera valt kartlager")
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 12)

                radarMapSection
                VStack(spacing: 12) {
                radarWorkspace

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("NÄRPROGNOS")
                                    .font(.system(size: 12, weight: .heavy)).tracking(1).foregroundStyle(Color.cyan)
                                Text("MET Norway • upp till 2 timmar")
                                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                            Text(nowcastUpdated?.formatted(date: .omitted, time: .shortened) ?? "—")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                        }
                        Text(nowcastStatus)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.90))
                            .lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                        if !nowcastPoints.isEmpty {
                            HStack(alignment: .bottom, spacing: 5) {
                                ForEach(RadarNowcastParser.representativePoints(from: nowcastPoints)) { point in
                                    VStack(spacing: 2) {
                                        Text(point.precipitationRate.map { String(format: "%.1f", $0) } ?? "—")
                                            .font(.system(size: 13, weight: .bold).monospacedDigit())
                                            .foregroundStyle(.white)
                                        Capsule()
                                            .fill(Color.cyan.opacity(point.precipitationRate == nil ? 0.25 : 0.9))
                                            .frame(maxWidth: 38)
                                            .frame(height: max(3, min(30, CGFloat(point.precipitationRate ?? 0) * 18)))
                                        Text(point.time.formatted(date: .omitted, time: .shortened))
                                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(.white.opacity(0.88))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(maxWidth: .infinity, alignment: .top)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel(point.precipitationRate.map { "\(point.time.formatted(date: .omitted, time: .shortened)), \(String(format: "%.1f", $0)) millimeter per hour" } ?? "\(point.time.formatted(date: .omitted, time: .shortened)), precipitation measurement unavailable")
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))

                    HStack {
                        Text(provider == .smhi ? "Radar: SMHI • 5 min" : provider == .libreWXR ? "Radar: LibreWXR • OPERA" : "Radar: RainViewer • historik")
                        Spacer()
                        Text("Karta © OpenStreetMap")
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                }
                .padding(16)
                .background(
                    LinearGradient(colors: [
                        Color(red: 0.09, green: 0.13, blue: 0.18),
                        Color(red: 0.06, green: 0.09, blue: 0.14)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .padding(12)
              }
              .padding(.bottom, 190)
            }
            .safeAreaPadding(.top, 10)
        }
        .task {
            // These three requests are independent. Start them together so the
            // radar, point classification and nowcast do not wait in a serial
            // network queue during first presentation.
            async let radarLoad: Void = refreshRadar()
            async let nowcastLoad: Void = refreshNowcast()
            _ = await (radarLoad, nowcastLoad)
            // Wind/cloud/type grid data is fetched on demand when its layer is
            // selected. Do not make a 25-point model request on radar startup.
        }
        .onChange(of: selectedIndex) { _, newIndex in
            scrubberIndex = Double(newIndex)
            // Invalidate a tile inspection for the previously selected frame
            // before the asynchronous image load or place check can complete.
            radarPlaceRequestID = UUID()
            Task {
                // RainViewer frames are map tiles; only the legacy SMHI image
                // provider needs a separately downloaded UIImage per frame.
                if selectedFrame?.provider == .smhi {
                    await loadSelectedImage()
                }
                await refreshRadarAtPlace()
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                // Invalidate any inspection already in flight. Playback may
                // advance and even wrap around before that network request ends.
                radarPlaceRequestID = UUID()
            } else {
                // Refresh once playback is paused, not on every animation frame.
                Task { await refreshRadarAtPlace() }
            }
        }
        .onChange(of: coordinateKey) { _, _ in
            // Invalidate every location-bound response as soon as the selected place changes.
            radarPlaceRequestID = UUID()
            nowcastRequestID = UUID()
            // Never leave the previous location's nowcast visible while the
            // new location is loading or if MET Norway has no coverage there.
            nowcastPoints = []
            nowcastUpdated = nil
            nowcastStatus = "Hämtar närprognos för vald plats…"
            if showWind || showTemperature || showClouds || showPrecipitationTypes {
                // A place change and MapLibre's ensuing camera animation can both
                // request a field. Route the place change through the same
                // cancellable task slot used by pan/zoom so the camera callback
                // replaces this pending refresh instead of creating a duplicate.
                scheduleWindFieldRefresh(
                    center: mapCoordinate,
                    zoom: windMapZoom,
                    size: windMapSize,
                    debounceNanoseconds: 700_000_000
                )
            }
            Task {
                await refreshNowcast()
                await refreshRadarAtPlace()
            }
        }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            // A cancellable clock exists only during playback. This avoids a
            // permanently firing Combine timer while the radar is idle.
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 1_200_000_000)
                } catch {
                    break
                }
                guard !Task.isCancelled, radarFrameReady, !frames.isEmpty, imageLoadingID == nil else { continue }
                // Use a shorter playback beat. Frame changes remain gated by MapLibre's
                // tile-idle callback, so slow network loads cannot queue stale frames.
                // No intermediate or synthetic weather data is generated.
                // When the sequence ends, loop to the newest observed frame rather than
                // jumping back to the oldest history frame and replaying the full past.
                radarFrameReady = false
                selectedIndex = selectedIndex >= frames.count - 1
                    ? latestObservedFrameIndex
                    : selectedIndex + 1
            }
        }
        .alert("Om nederbördstyp", isPresented: $showTypeInfo) {
            Button("Stäng", role: .cancel) {}
        } message: {
            Text("Radarn visar observerad nederbörd från den aktiva radarkällan (LibreWXR eller RainViewer). Prognoslagret hämtas separat från Open-Meteo och är en modellbedömning, inte en direkt klassificering av radarbildens pixlar.")
        }
    }

    private func legendItem(_ title: String, color: Color, count: Int) -> some View {
        HStack(spacing: 5) {
            Image(systemName: title == "Regn" ? "drop.fill" : title == "Snö" ? "snowflake" : "cloud.sleet.fill")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(color).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                Text("\(count) punkter").font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.58))
            }
        }
    }

    @MainActor
    private func refreshRadar() async {
        guard !isLoading else { return }
        isLoading = true
        isPlaying = false
        errorMessage = nil
        radarSourceStatus = nil
        do {
            let result = try await RadarService.loadFrames(coordinate: mapCoordinate)
            radarHost = result.0
            provider = result.1
            frames = result.2
            // Compute the selected index from the freshly returned array. Reading
            // the @State-backed frames immediately after assigning it can still
            // observe the previous render's value, producing a stale scrubber time.
            let now = Date()
            let newestObservedIndex = result.2.lastIndex(where: { $0.time <= now })
                ?? max(0, result.2.count - 1)
            let newestObserved = result.2.indices.contains(newestObservedIndex)
                ? result.2[newestObservedIndex] : nil
            let observationTime = newestObserved?.time.formatted(date: .omitted, time: .shortened)
            let freshness = observationTime.map { "Senaste observation: kl. \($0)." } ?? "Observationstid saknas."
            radarSourceStatus = result.3.map { "Reservkälla: \($0). Visar \(provider.rawValue). \(freshness)" }
                ?? "Källa: \(provider.rawValue). \(freshness)"
            selectedIndex = newestObservedIndex
            scrubberIndex = Double(newestObservedIndex)
            await loadSelectedImage()
            await refreshRadarAtPlace()
            lastUpdated = Date()
        } catch {
            frames = []
            selectedImage = nil
            radarSourceStatus = nil
            errorMessage = error is RadarFeedError
                ? error.localizedDescription
                : "Ingen radarkälla kunde leverera användbar radardata. Kontrollera internetanslutningen och försök igen."
        }
        isLoading = false
    }

    @MainActor
    private func loadSelectedImage() async {
        let requestID = UUID()
        imageLoadID = requestID
        imageLoadingID = nil
        guard let frame = selectedFrame else { selectedImage = nil; return }
        guard frame.provider == .smhi else { selectedImage = nil; return }
        imageLoadingID = requestID
        defer {
            if imageLoadingID == requestID { imageLoadingID = nil }
        }
        if let cached = radarImageCache[frame.id] {
            selectedImage = cached
            errorMessage = nil
            return
        }
        do {
            let image = try await RadarService.loadImage(for: frame)
            // Only the currently selected frame may be displayed. Keep a small
            // in-memory cache so playback does not redownload frames it revisits.
            guard imageLoadID == requestID, selectedFrame?.id == frame.id else { return }
            radarImageCache[frame.id] = image
            if radarImageCache.count > 30,
               let oldest = radarImageCache.keys.min() {
                radarImageCache.removeValue(forKey: oldest)
            }
            selectedImage = image
            errorMessage = nil
        } catch {
            guard imageLoadID == requestID, selectedFrame?.id == frame.id else { return }
            selectedImage = nil
            errorMessage = nil
            let smhiImageError = "SMHI:s radarbild kunde inte hämtas"
            radarSourceStatus = "\(smhiImageError). Provar reservkälla."
            do {
                let (host, fallback) = try await RadarService.loadLibreWXRFrames()
                guard let latestObserved = fallback.lastIndex(where: { $0.time <= Date() }) else {
                    throw URLError(.dataNotAllowed)
                }
                try await RadarService.validateTile(host: host, frame: fallback[latestObserved], coordinate: mapCoordinate)
                guard imageLoadID == requestID, selectedFrame?.id == frame.id else { return }
                radarHost = host
                provider = .libreWXR
                frames = fallback
                selectedIndex = latestObserved
                radarSourceStatus = "SMHI misslyckades (\(smhiImageError)). Visar LibreWXR som första reserv."
                await refreshRadarAtPlace()
            } catch {
                let libreError = error.localizedDescription
                do {
                    let (host, fallback) = try await RadarService.loadRainViewerFrames()
                    guard let latestObserved = fallback.lastIndex(where: { $0.time <= Date() }) else {
                        throw URLError(.dataNotAllowed)
                    }
                    try await RadarService.validateTile(host: host, frame: fallback[latestObserved], coordinate: mapCoordinate)
                    guard imageLoadID == requestID, selectedFrame?.id == frame.id else { return }
                    radarHost = host
                    provider = .rainViewer
                    frames = fallback
                    selectedIndex = latestObserved
                    radarSourceStatus = "SMHI misslyckades (\(smhiImageError)) och LibreWXR misslyckades (\(libreError)). Visar RainViewer."
                    await refreshRadarAtPlace()
                } catch {
                    guard imageLoadID == requestID else { return }
                    errorMessage = "Ingen radarkälla kunde leverera en användbar bild just nu. Försök igen senare."
                }
            }
        }
    }

    @MainActor
    private func refreshRadarAtPlace() async {
        // A newer probe replaces the old one instead of leaving obsolete tile
        // downloads and image decoding running in the background.
        radarPlaceRequestID = UUID()
        let requestID = radarPlaceRequestID
        radarPlaceTask?.cancel()

        guard !isPlaying else {
            radarPlaceTask = nil
            return
        }
        guard showRadar, let frame = selectedFrame,
              frame.provider == .rainViewer || frame.provider == .libreWXR else {
            radarPlaceTask = nil
            radarAtPlace = "Platsavläsning inte tillgänglig för denna radarkälla"
            return
        }

        let requestedCoordinateKey = coordinateKey
        let host = radarHost
        let requestedCoordinate = mapCoordinate
        let task = Task { @MainActor in
            do {
                let hit = try await RadarService.hasPrecipitation(
                    host: host,
                    frame: frame,
                    coordinate: requestedCoordinate
                )
                try Task.checkCancellation()
                guard radarPlaceRequestID == requestID,
                      !isPlaying,
                      showRadar,
                      selectedFrame?.id == frame.id,
                      coordinateKey == requestedCoordinateKey else { return }
                radarAtPlace = hit ? "Radarträff vid vald plats" : "Ingen tydlig radarträff vid vald plats"
            } catch is CancellationError {
                // Superseded probes are expected; they must not replace the UI status.
            } catch {
                guard radarPlaceRequestID == requestID,
                      !isPlaying,
                      showRadar,
                      selectedFrame?.id == frame.id,
                      coordinateKey == requestedCoordinateKey else { return }
                radarAtPlace = "Kunde inte läsa av radar över vald plats"
            }
        }
        radarPlaceTask = task
        await task.value
        if radarPlaceRequestID == requestID {
            radarPlaceTask = nil
        }
    }

    @MainActor
    private func refreshNowcast() async {
        let requestID = UUID()
        nowcastRequestID = requestID
        let requestedCoordinate = mapCoordinate

        guard
            let latitude = RadarNowcastParser.coordinateParameter(
                requestedCoordinate.latitude, validRange: -90...90
            ),
            let longitude = RadarNowcastParser.coordinateParameter(
                requestedCoordinate.longitude, validRange: -180...180
            )
        else {
            guard nowcastRequestID == requestID else { return }
            nowcastPoints = []
            nowcastStatus = "Vald position har ogiltiga koordinater."
            return
        }

        var components = URLComponents(string: "https://api.met.no/weatherapi/nowcast/2.0/complete")!
        components.queryItems = [
            URLQueryItem(name: "lat", value: latitude),
            URLQueryItem(name: "lon", value: longitude)
        ]
        guard let url = components.url else {
            guard nowcastRequestID == requestID else { return }
            nowcastPoints = []
            nowcastStatus = "Kunde inte skapa närprognosbegäran."
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        // Respect MET Norway's Expires/Last-Modified cache headers. Re-fetching
        // identical coordinates while bypassing URLCache wastes bandwidth and
        // can trigger unnecessary API traffic.
        request.cachePolicy = .useProtocolCachePolicy
        request.setValue("Regnvakt/1.0 (https://github.com/72cbbw422f-alt/project-orbit)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled, nowcastRequestID == requestID,
                  coordinateKey == String(format: "%.5f,%.5f", requestedCoordinate.latitude, requestedCoordinate.longitude) else { return }
            guard let httpResponse = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            // A 422 means the requested coordinates are outside the product's
            // supported geographic area. Radar-only gaps inside the Nordic area
            // are reported in the successful payload's radar_coverage metadata.
            if httpResponse.statusCode == 422 {
                nowcastPoints = []
                nowcastUpdated = nil
                nowcastStatus = "Vald plats ligger utanför MET Norways geografiska täckning."
                return
            }
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw URLError(.badServerResponse)
            }

            let result = try RadarNowcastParser.parse(data)
            let parsed = result.points
            guard !Task.isCancelled, nowcastRequestID == requestID else { return }
            nowcastPoints = parsed
            nowcastUpdated = Date()

            switch result.coverage {
            case .ok:
                switch result.precipitationStatus {
                case .precipitation:
                    nowcastStatus = "Radarbaserad korttidsprognos. Staplarna visar nederbördsintensitet (mm/h)."
                case .noPrecipitation:
                    nowcastStatus = "Ingen nederbörd väntas de närmaste prognostimmarna. Värdena visas i mm/h."
                case .unknown:
                    nowcastStatus = "Radarbaserad närprognos saknar giltiga nederbördsvärden just nu."
                }
            case .temporarilyUnavailable:
                nowcastStatus = "MET Norway levererar ingen radarbaserad närprognos just nu. Övriga radarlager fungerar fortfarande."
                nowcastPoints = []
            case .noCoverage:
                nowcastStatus = "Ingen radarbaserad närprognos för den här platsen."
                nowcastPoints = []
            case .unknown:
                nowcastStatus = parsed.isEmpty
                    ? "Närprognos saknas för vald plats."
                    : "Modellprognos tillgänglig; radarbaserad nederbördsintensitet saknas."
            }
        } catch {
            guard !Task.isCancelled, nowcastRequestID == requestID else { return }
            nowcastStatus = nowcastPoints.isEmpty
                ? "Kunde inte hämta MET Norways närprognos."
                : "Kunde inte uppdatera närprognosen. Visar senast hämtade värden."
        }
    }

    @MainActor
    private func refreshWindField(
        center requestedCenter: CLLocationCoordinate2D? = nil,
        zoom requestedZoom: Double? = nil,
        size requestedSize: CGSize? = nil
    ) async {
        let requestID = UUID()
        windRequestID = requestID
        windStatus = windSamples.isEmpty
            ? "Hämtar aktuella modellvärden…"
            : "Uppdaterar • visar senast hämtade värden tills nya är klara…"
        let center = requestedCenter ?? windMapCenter ?? mapCoordinate
        let zoom = min(18, max(3, requestedZoom ?? windMapZoom))
        let mapSize = requestedSize ?? windMapSize
        windMapCenter = center
        windMapZoom = zoom
        if mapSize.width > 0 && mapSize.height > 0 { windMapSize = mapSize }

        // Scale the 9×9 model grid to the visible map footprint. Web-Mercator
        // longitude span is constant per pixel; latitude span contracts by cos(latitude).
        // A 30% margin keeps interpolation stable near the viewport edges.
        let worldPixels = 256.0 * pow(2.0, zoom)
        let longitudeSpan = Double(max(mapSize.width, 1)) * 360.0 / worldPixels
        let latitudeSpan = Double(max(mapSize.height, 1)) * 360.0 / worldPixels
            * max(0.08, cos(center.latitude * .pi / 180.0))
        let halfLongitude = min(45.0, max(0.04, longitudeSpan * 0.65))
        let halfLatitude = min(35.0, max(0.04, latitudeSpan * 0.65))
        // Open-Meteo accepts at most 100 locations in one multi-coordinate
        // request. A 9×9 grid stays below that limit while retaining enough
        // real model points for smooth interpolation.
        let latitudeGrid = (-4...4).map { Double($0) * halfLatitude / 4.0 }
        let longitudeGrid = (-4...4).map { Double($0) * halfLongitude / 4.0 }
        let offsets: [(Double, Double)] = latitudeGrid.flatMap { lat in
            longitudeGrid.map { lon in (lat, lon) }
        }
        let coordinates = offsets.map { offset in
            (min(85.0, max(-85.0, center.latitude + offset.0)),
             ((center.longitude + offset.1 + 540.0).truncatingRemainder(dividingBy: 360.0)) - 180.0)
        }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: coordinates.map { String($0.0) }.joined(separator: ",")),
            URLQueryItem(name: "longitude", value: coordinates.map { String($0.1) }.joined(separator: ",")),
            // Only request fields used by the visible Wind and Temperature layers.
            // Cloud/precipitation classification was removed from the radar UI;
            // requesting its hourly grid for all 81 locations wasted bandwidth.
            URLQueryItem(name: "current", value: "temperature_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m"),
            URLQueryItem(name: "wind_speed_unit", value: "ms"),
            URLQueryItem(name: "timezone", value: "auto")
        ]

        guard let url = components.url else {
            windStatus = "Kunde inte skapa begäran för vinddata."
            return
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled, windRequestID == requestID else { return }
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let locations = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw URLError(.cannotParseResponse)
            }

            var results: [WindSample] = []
            for (index, root) in locations.enumerated() {
                guard index < coordinates.count,
                      let current = root["current"] as? [String: Any],
                      let temperature = (current["temperature_2m"] as? NSNumber)?.doubleValue,
                      temperature.isFinite else { continue }
                // Temperature is the primary field for the temperature layer.
                // Missing wind variables must not discard a valid temperature
                // sample from the same Open-Meteo response.
                let speedValue = (current["wind_speed_10m"] as? NSNumber)?.doubleValue
                let directionValue = (current["wind_direction_10m"] as? NSNumber)?.doubleValue
                let gustValue = (current["wind_gusts_10m"] as? NSNumber)?.doubleValue
                let hasValidWind = speedValue.map { $0.isFinite && $0 >= 0 } == true
                    && directionValue.map { $0.isFinite && $0 >= 0 && $0 <= 360 } == true
                // Speed and direction are the minimum required for a real wind vector.
                // Gusts are optional in upstream model responses; when absent or
                // malformed, gust mode safely falls back to the valid sustained speed.
                // Keep valid temperature points even if core wind data is absent.
                // Invalid core wind values must never become artificial calm vectors.
                let speed = speedValue.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? 0
                let direction = directionValue.flatMap { $0.isFinite && $0 >= 0 && $0 <= 360 ? $0 : nil } ?? 0
                let gust = gustValue.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? speed

                // The visible layers only need current wind and temperature.
                // Retain neutral values for legacy, currently hidden overlay fields.
                let cloud = 0.0
                let classifiedAmount = 0.0
                let type = 0

                let coordinate = coordinates[index]
                results.append(WindSample(
                    id: index,
                    latitude: coordinate.0,
                    longitude: coordinate.1,
                    speed: speed,
                    direction: direction,
                    gust: gust,
                    temperature: temperature,
                    cloudCover: cloud,
                    precipitationType: type,
                    precipitation: classifiedAmount,
                    hasValidWind: hasValidWind
                ))
            }

            guard !Task.isCancelled, windRequestID == requestID else { return }
            guard !results.isEmpty else {
                throw URLError(.cannotParseResponse)
            }
            // Keep the last valid projection while replacing values for the same
            // grid. Projection identity is coordinate-based; clearing screen points
            // here would leave the overlay blank when the next grid has identical
            // coordinates and MapLibre correctly skips a redundant projection.
            windSamples = results.sorted { $0.id < $1.id }
            windSamplesCenter = center
            windSamplesZoom = zoom
            windSamplesSize = mapSize
            windUpdated = Date()
            precipitationDiagnostics = "Modellvärden: \(results.count) giltiga punkter"
            if showTemperature {
                let temperatures = results.map(\.temperature).filter(\.isFinite)
                let minimum = temperatures.min()
                let maximum = temperatures.max()
                if let minimum, let maximum {
                    windStatus = "Temperatur • \(results.count)/\(offsets.count) punkter • \(Int(minimum.rounded())) till \(Int(maximum.rounded())) °C"
                } else {
                    windStatus = "Temperaturdata saknas i svaret från Open-Meteo."
                }
            } else {
                let validWindCount = results.filter(\.hasValidWind).count
                windStatus = validWindCount == offsets.count
                    ? "Vindfält • \(validWindCount) giltiga modellpunkter"
                    : "Vindfält delvis tillgängligt • \(validWindCount) av \(offsets.count) giltiga punkter"
            }
        } catch {
            guard !Task.isCancelled, windRequestID == requestID else { return }
            let detail = error.localizedDescription
            windStatus = windSamples.isEmpty
                ? (showTemperature
                    ? "Kunde inte hämta temperaturdata: \(detail)"
                    : "Kunde inte hämta vinddata för kartområdet: \(detail)")
                : (showTemperature
                    ? "Temperaturuppdatering misslyckades: \(detail). Visar senast hämtade värden."
                    : "Kunde inte uppdatera kartområdet: \(detail). Visar senast hämtade modellvärden.")
        }
    }



private struct RegnvaktMapView: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D
    let radarImage: UIImage?
    let radarTileURL: String?
    let recenterUserLocation: Bool
    let locationTitle: String
    let cloudSamples: [WindSample]
    let showClouds: Bool
    let showPrecipitationTypes: Bool
    let onWindProjectionChange: ([WindScreenPoint]) -> Void
    let onRadarFrameReady: () -> Void
    let onRegionChange: (CLLocationCoordinate2D, Double, CGSize) -> Void
    private let styleURL = URL(string: "https://tiles.openfreemap.org/styles/fiord")!

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: .zero, styleURL: styleURL)
        map.delegate = context.coordinator
        map.logoView.isHidden = false
        map.attributionButton.isHidden = false
        map.compassView.isHidden = false
        // Show the device's actual location independently from the selected-place marker.
        map.showsUserLocation = true
        map.allowsRotating = false
        map.allowsTilting = false
        map.minimumZoomLevel = 3
        // LibreWXR supports zoom 12; RainViewer free tiles stop at zoom 7.
        map.maximumZoomLevel = radarTileURL?.contains("api.librewxr.net") == true ? 12 : 7
        map.setCenter(coordinate, zoomLevel: 7.0, animated: false)
        context.coordinator.lastCoordinate = coordinate
        context.coordinator.lastRecenterRequest = recenterUserLocation
        context.coordinator.mapView = map
        context.coordinator.latestImage = radarImage
        context.coordinator.latestTileURL = radarTileURL
        context.coordinator.latestCloudSamples = cloudSamples
        context.coordinator.cloudsVisible = showClouds
        context.coordinator.precipitationTypesVisible = showPrecipitationTypes
        context.coordinator.onRadarFrameReady = onRadarFrameReady
        context.coordinator.onRegionChange = onRegionChange
        context.coordinator.onWindProjectionChange = onWindProjectionChange
        context.coordinator.updateLocationMarker(on: map, coordinate: coordinate, title: locationTitle)
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        // Use the zoom limit belonging to the active radar tile provider.
        map.maximumZoomLevel = radarTileURL?.contains("api.librewxr.net") == true ? 12 : (radarTileURL == nil ? 10 : 7)
        context.coordinator.latestImage = radarImage
        context.coordinator.latestTileURL = radarTileURL
        context.coordinator.latestCloudSamples = cloudSamples
        context.coordinator.cloudsVisible = showClouds
        context.coordinator.precipitationTypesVisible = showPrecipitationTypes
        context.coordinator.onRadarFrameReady = onRadarFrameReady
        context.coordinator.onRegionChange = onRegionChange
        context.coordinator.onWindProjectionChange = onWindProjectionChange
        context.coordinator.updateLocationMarker(on: map, coordinate: coordinate, title: locationTitle)
        if context.coordinator.lastRecenterRequest != recenterUserLocation {
            context.coordinator.lastRecenterRequest = recenterUserLocation
            if let userCoordinate = map.userLocation?.coordinate,
               CLLocationCoordinate2DIsValid(userCoordinate) {
                map.setCenter(userCoordinate, zoomLevel: max(map.zoomLevel, 8.0), animated: true)
            } else {
                map.setCenter(coordinate, zoomLevel: max(map.zoomLevel, 7.0), animated: true)
            }
        }
        let projectionIdentity = "\(Int(map.bounds.width))x\(Int(map.bounds.height))|" + cloudSamples.map { "\($0.id):\($0.latitude):\($0.longitude)" }.joined(separator: "|")
        if context.coordinator.projectionSamplesIdentity != projectionIdentity {
            context.coordinator.publishWindProjectionIfNeeded(from: map, identity: projectionIdentity)
        }
        if let previous = context.coordinator.lastCoordinate,
           abs(previous.latitude - coordinate.latitude) > 0.001 ||
           abs(previous.longitude - coordinate.longitude) > 0.001 {
            context.coordinator.lastCoordinate = coordinate
            map.setCenter(coordinate, zoomLevel: max(map.zoomLevel, 7.0), animated: true)
        }
        context.coordinator.applyRadarIfReady()
        context.coordinator.applyCloudsIfReady()
        context.coordinator.applyPrecipitationTypesIfReady()
        // Deliberately do not recenter when GPS/model state changes.
        // The initial camera is set once in makeUIView; the location marker can move independently.
    }

    func makeCoordinator() -> Coordinator { Coordinator(onRegionChange: onRegionChange) }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var onRegionChange: (CLLocationCoordinate2D, Double, CGSize) -> Void
        var onRadarFrameReady: () -> Void = {}
        var onWindProjectionChange: ([WindScreenPoint]) -> Void = { _ in }
        init(onRegionChange: @escaping (CLLocationCoordinate2D, Double, CGSize) -> Void) {
            self.onRegionChange = onRegionChange
        }
        weak var mapView: MLNMapView?
        var lastRecenterRequest = false
        var latestImage: UIImage?
        var latestTileURL: String?
        var latestCloudSamples: [WindSample] = []
        var cloudsVisible = false
        var precipitationTypesVisible = false
        var lastCoordinate: CLLocationCoordinate2D?
        private var styleReady = false
        var projectionSamplesIdentity: String?
        private var appliedIdentity: String?
        private var appliedCloudIdentity: String?
        private var appliedPrecipitationIdentity: String?
        private var radarLayerSequence = 0
        private var activeRadarLayerID: String?
        private var activeRadarSourceID: String?
        private var retiredRadarLayers: [(layerID: String, sourceID: String)] = []
        // MapLibre's tile delegate callback is documented as not thread-safe.
        // Record only source identifiers here; all style mutations stay on the
        // map's idle callback, where the previous frame can be restored safely.
        private let radarTileErrorLock = NSLock()
        // Track only sources that are still owned by this coordinator. MapLibre
        // may deliver a late tile callback after a source has been removed.
        private var trackedRadarSourceIDs: Set<String> = []
        private var failedRadarSourceIDs: Set<String> = []
        private var locationMarker: MLNPointAnnotation?

        func updateLocationMarker(on map: MLNMapView, coordinate: CLLocationCoordinate2D, title: String) {
            if let marker = locationMarker {
                marker.coordinate = coordinate
                marker.title = title
            } else {
                let marker = MLNPointAnnotation()
                marker.coordinate = coordinate
                marker.title = title
                marker.subtitle = "Vald plats"
                locationMarker = marker
                map.addAnnotation(marker)
            }
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard annotation is MLNPointAnnotation else { return nil }
            let reuseIdentifier = "regnvakt-location-dot"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseIdentifier)
                ?? MLNAnnotationView(reuseIdentifier: reuseIdentifier)
            view.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
            view.backgroundColor = UIColor(red: 0.18, green: 0.86, blue: 0.91, alpha: 1)
            view.layer.cornerRadius = 10
            view.layer.borderWidth = 3
            view.layer.borderColor = UIColor.white.cgColor
            view.layer.shadowColor = UIColor(red: 0.18, green: 0.86, blue: 0.91, alpha: 1).cgColor
            view.layer.shadowOpacity = 0.55
            view.layer.shadowRadius = 8
            view.layer.shadowOffset = .zero
            view.isEnabled = false
            view.centerOffset = .zero
            return view
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            publishWindProjection(from: mapView)
            onRegionChange(mapView.centerCoordinate, mapView.zoomLevel, mapView.bounds.size)
        }

        // MapLibre may report a valid viewport before the first fully rendered
        // frame has settled. Re-project once after that first render for each
        // model dataset so the initial temperature field matches the visible map,
        // without waiting for the user to pan.
        private var lastFullyRenderedProjectionDataIdentity: String?

        func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {
            guard fullyRendered,
                  mapView.bounds.width > 0,
                  mapView.bounds.height > 0,
                  !latestCloudSamples.isEmpty else { return }
            let dataIdentity = latestCloudSamples
                .map { "\($0.id):\($0.latitude):\($0.longitude)" }
                .joined(separator: "|")
            guard lastFullyRenderedProjectionDataIdentity != dataIdentity else { return }
            lastFullyRenderedProjectionDataIdentity = dataIdentity
            publishWindProjection(from: mapView)
        }

        func publishWindProjectionIfNeeded(from mapView: MLNMapView, identity: String) {
            guard projectionSamplesIdentity != identity else { return }
            // Do not cache an identity until the map has a real viewport and
            // samples to project. MapLibre can call updateUIView while its
            // bounds are still zero during the first presentation; caching the
            // identity then would permanently suppress the first valid projection.
            guard mapView.bounds.width > 0,
                  mapView.bounds.height > 0,
                  !latestCloudSamples.isEmpty else { return }
            projectionSamplesIdentity = identity
            publishWindProjection(from: mapView)
        }

        private func publishWindProjection(from mapView: MLNMapView) {
            guard mapView.bounds.width > 0, mapView.bounds.height > 0, !latestCloudSamples.isEmpty else {
                // Leave projectionSamplesIdentity untouched so a later layout or
                // style callback can retry when the viewport/data becomes ready.
                return
            }
            let width = Double(mapView.bounds.width)
            let height = Double(mapView.bounds.height)
            let points = latestCloudSamples.map { sample -> WindScreenPoint in
                let point = mapView.convert(
                    CLLocationCoordinate2D(latitude: sample.latitude, longitude: sample.longitude),
                    toPointTo: mapView
                )
                return WindScreenPoint(
                    id: sample.id,
                    x: Double(point.x) / width,
                    y: Double(point.y) / height
                )
            }
            // Defer SwiftUI state delivery: this method can be reached from
            // UIViewRepresentable.updateUIView, where synchronous state writes
            // would mutate the view hierarchy during an update pass.
            DispatchQueue.main.async { [weak self] in
                self?.onWindProjectionChange(points)
            }
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            self.mapView = mapView
            styleReady = true
            appliedIdentity = nil
            appliedCloudIdentity = nil
            appliedPrecipitationIdentity = nil
            activeRadarLayerID = nil
            activeRadarSourceID = nil
            retiredRadarLayers.removeAll()
            resetRadarTileErrors()
            applyRadarIfReady()
            applyCloudsIfReady()
            applyPrecipitationTypesIfReady()
            publishWindProjection(from: mapView)
            onRegionChange(mapView.centerCoordinate, mapView.zoomLevel, mapView.bounds.size)
        }

        func applyCloudsIfReady() {
            guard styleReady, let style = mapView?.style else { return }
            let sourceID = "regnvakt-cloud-source"
            let layerID = "regnvakt-cloud-layer"
            guard cloudsVisible else {
                if let layer = style.layer(withIdentifier: layerID) { style.removeLayer(layer) }
                if let source = style.source(withIdentifier: sourceID) { style.removeSource(source) }
                appliedCloudIdentity = "hidden"
                return
            }
            let identity = latestCloudSamples.map {
                "\($0.id):\(String(format: "%.4f", $0.latitude)),\(String(format: "%.4f", $0.longitude)):\(Int($0.cloudCover.rounded()))"
            }.joined(separator: "|")
            guard identity != appliedCloudIdentity else { return }
            appliedCloudIdentity = identity

            let features: [MLNPointFeature] = latestCloudSamples.map { sample in
                let feature = MLNPointFeature()
                feature.coordinate = CLLocationCoordinate2D(latitude: sample.latitude, longitude: sample.longitude)
                feature.attributes = ["cloudCover": NSNumber(value: sample.cloudCover)]
                return feature
            }
            let shape = MLNShapeCollectionFeature(shapes: features)
            let source: MLNShapeSource
            if let existing = style.source(withIdentifier: sourceID) as? MLNShapeSource {
                existing.shape = shape
                source = existing
            } else {
                source = MLNShapeSource(identifier: sourceID, shape: shape, options: nil)
                style.addSource(source)
            }
            if style.layer(withIdentifier: layerID) == nil {
                let layer = MLNCircleStyleLayer(identifier: layerID, source: source)
                // These are discrete model samples, not cloud polygons. Keep each
                // marker compact so adjacent grid cells remain visually distinct.
                layer.circleColor = NSExpression(forConstantValue: UIColor(red: 0.38, green: 0.68, blue: 0.94, alpha: 1))
                layer.circleOpacity = NSExpression(format: "cloudCover / 100.0 * 0.20")
                layer.circleRadius = NSExpression(forConstantValue: 5)
                layer.circleBlur = NSExpression(forConstantValue: 0.35)
                style.addLayer(layer)
            }
            if let layer = style.layer(withIdentifier: layerID) {
                layer.isVisible = true
            }
        }

        func applyPrecipitationTypesIfReady() {
            guard styleReady, let style = mapView?.style else { return }
            let definitions: [(name: String, type: Int, color: UIColor)] = [
                ("rain", 1, UIColor(red: 0.12, green: 0.56, blue: 0.98, alpha: 1)),
                ("snow", 2, UIColor(red: 0.82, green: 0.93, blue: 1.0, alpha: 1)),
                ("mixed", 3, UIColor(red: 0.72, green: 0.42, blue: 0.92, alpha: 1))
            ]
            guard precipitationTypesVisible else {
                for definition in definitions {
                    let sourceID = "regnvakt-precip-type-\(definition.name)-source"
                    let layerID = "regnvakt-precip-type-\(definition.name)-layer"
                    if let layer = style.layer(withIdentifier: layerID) { style.removeLayer(layer) }
                    if let source = style.source(withIdentifier: sourceID) { style.removeSource(source) }
                }
                appliedPrecipitationIdentity = "hidden"
                return
            }
            let identity = latestCloudSamples.map {
                "\($0.id):\(String(format: "%.4f", $0.latitude)),\(String(format: "%.4f", $0.longitude)):\($0.precipitationType):\(String(format: "%.2f", $0.precipitation))"
            }.joined(separator: "|")
            guard identity != appliedPrecipitationIdentity else { return }
            appliedPrecipitationIdentity = identity

            for definition in definitions {
                let features: [MLNPointFeature] = latestCloudSamples.compactMap { sample in
                    guard sample.precipitationType == definition.type,
                          sample.precipitation >= 0.05 else { return nil }
                    let feature = MLNPointFeature()
                    feature.coordinate = CLLocationCoordinate2D(latitude: sample.latitude, longitude: sample.longitude)
                    // Normalize mm/h into a useful heatmap weight range while
                    // preserving stronger precipitation as a denser contribution.
                    let weight = min(2.0, max(0.12, sample.precipitation / 2.0))
                    feature.attributes = [
                        "precipitation": NSNumber(value: sample.precipitation),
                        "heatmapWeight": NSNumber(value: weight)
                    ]
                    return feature
                }
                let sourceID = "regnvakt-precip-type-\(definition.name)-source"
                let layerID = "regnvakt-precip-type-\(definition.name)-layer"
                let shape = MLNShapeCollectionFeature(shapes: features)
                let source: MLNShapeSource
                if let existing = style.source(withIdentifier: sourceID) as? MLNShapeSource {
                    existing.shape = shape
                    source = existing
                } else {
                    source = MLNShapeSource(identifier: sourceID, shape: shape, options: nil)
                    style.addSource(source)
                }
                if style.layer(withIdentifier: layerID) == nil {
                    // Keep classified model samples geographically anchored and
                    // individually legible. A restrained footprint avoids merging
                    // distant precipitation cells into one continuous blob.
                    let layer = MLNCircleStyleLayer(identifier: layerID, source: source)
                    layer.circleColor = NSExpression(forConstantValue: definition.color)
                    layer.circleOpacity = NSExpression(forConstantValue: 0.68)
                    layer.circleRadius = NSExpression(forConstantValue: 10)
                    layer.circleBlur = NSExpression(forConstantValue: 0.35)
                    style.addLayer(layer)
                }
                if let layer = style.layer(withIdentifier: layerID) {
                    layer.isVisible = true
                }
            }
        }

        func mapView(
            _ mapView: MLNMapView,
            tileDidTriggerAction operation: MLNTileOperation,
            x: Int,
            y: Int,
            z: Int,
            wrap: Int,
            overscaledZ: Int,
            sourceID: String
        ) {
            // Do not touch MapLibre style objects or coordinator UI state from
            // this callback. It may arrive off the main thread.
            guard operation == .error, sourceID.hasPrefix("regnvakt-radar-source-") else { return }
            radarTileErrorLock.lock()
            if trackedRadarSourceIDs.contains(sourceID) {
                failedRadarSourceIDs.insert(sourceID)
            }
            radarTileErrorLock.unlock()
        }

        private func consumeRadarTileError(for sourceID: String?) -> Bool {
            guard let sourceID else { return false }
            radarTileErrorLock.lock()
            let failed = failedRadarSourceIDs.remove(sourceID) != nil
            radarTileErrorLock.unlock()
            return failed
        }

        private func discardRadarTileErrors(for sourceIDs: [String]) {
            guard !sourceIDs.isEmpty else { return }
            radarTileErrorLock.lock()
            for sourceID in sourceIDs {
                failedRadarSourceIDs.remove(sourceID)
                trackedRadarSourceIDs.remove(sourceID)
            }
            radarTileErrorLock.unlock()
        }

        private func resetRadarTileErrors() {
            radarTileErrorLock.lock()
            failedRadarSourceIDs.removeAll()
            trackedRadarSourceIDs.removeAll()
            radarTileErrorLock.unlock()
        }

        func mapViewDidBecomeIdle(_ mapView: MLNMapView) {
            // Idle means requested tiles have settled, not that every tile
            // succeeded. Retain the previous frame if this radar source failed.
            let activeSourceFailed = consumeRadarTileError(for: activeRadarSourceID)
            guard let style = mapView.style else {
                onRadarFrameReady()
                return
            }

            if activeSourceFailed, let failedLayerID = activeRadarLayerID,
               let failedSourceID = activeRadarSourceID {
                if let layer = style.layer(withIdentifier: failedLayerID) {
                    style.removeLayer(layer)
                }
                if let source = style.source(withIdentifier: failedSourceID) {
                    style.removeSource(source)
                }

                // Restore the last known frame instead of retiring it after a
                // partially failed tile load. Keep this rollback source active.
                // Its source tracking must survive cleanup so later tile errors
                // from the restored frame can still be detected.
                let staleRetiredSourceIDs = retiredRadarLayers.dropLast().map(\.sourceID)
                if let previous = retiredRadarLayers.last {
                    activeRadarLayerID = previous.layerID
                    activeRadarSourceID = previous.sourceID
                    // Playback hides the previous frame while loading the next.
                    // Make it visible again if the incoming frame failed.
                    if let previousLayer = style.layer(withIdentifier: previous.layerID) {
                        previousLayer.isVisible = true
                    }
                    for stale in retiredRadarLayers.dropLast() {
                        if let layer = style.layer(withIdentifier: stale.layerID) {
                            style.removeLayer(layer)
                        }
                        if let source = style.source(withIdentifier: stale.sourceID) {
                            style.removeSource(source)
                        }
                    }
                } else {
                    activeRadarLayerID = nil
                    activeRadarSourceID = nil
                }
                discardRadarTileErrors(for: [failedSourceID] + staleRetiredSourceIDs)
                retiredRadarLayers.removeAll()
                appliedIdentity = nil
                mapView.setNeedsDisplay()
            } else {
                // The incoming source has settled without a tile error. Reveal it
                // and hide the previous frame in the same main-thread style update,
                // so the map never exposes an empty interval between radar frames.
                if let activeLayer = activeRadarLayerID,
                   let incomingLayer = style.layer(withIdentifier: activeLayer) as? MLNRasterStyleLayer {
                    incomingLayer.rasterOpacity = NSExpression(forConstantValue: 0.76)
                }
                for item in retiredRadarLayers {
                    if let layer = style.layer(withIdentifier: item.layerID) {
                        layer.isVisible = false
                        style.removeLayer(layer)
                    }
                    if let source = style.source(withIdentifier: item.sourceID) {
                        style.removeSource(source)
                    }
                }
                discardRadarTileErrors(for: retiredRadarLayers.map(\.sourceID))
                retiredRadarLayers.removeAll()
            }
            onRadarFrameReady()
        }

        func applyRadarIfReady() {
            guard styleReady, let style = mapView?.style else { return }
            let identity = latestImage.map { "smhi-\(ObjectIdentifier($0))" } ?? latestTileURL ?? "none"
            guard identity != appliedIdentity else { return }

            // If there is no replacement image, remove the current layer immediately.
            // There may be no incoming source to trigger mapViewDidBecomeIdle, so
            // deferring this cleanup could leave stale precipitation visible.
            guard latestImage != nil || latestTileURL != nil else {
                let sourcesToClear = retiredRadarLayers.map(\.sourceID) + [activeRadarSourceID].compactMap { $0 }
                if let layerID = activeRadarLayerID {
                    if let layer = style.layer(withIdentifier: layerID) {
                        style.removeLayer(layer)
                    }
                }
                if let sourceID = activeRadarSourceID {
                    if let source = style.source(withIdentifier: sourceID) {
                        style.removeSource(source)
                    }
                }
                activeRadarLayerID = nil
                activeRadarSourceID = nil
                // A feed can be cleared while a replacement frame is still
                // pending. Retired frames must also be removed here; otherwise
                // an older image can remain visible indefinitely because no
                // incoming source exists to drive the map back to idle.
                for item in retiredRadarLayers {
                    if let layer = style.layer(withIdentifier: item.layerID) {
                        style.removeLayer(layer)
                    }
                    if let source = style.source(withIdentifier: item.sourceID) {
                        style.removeSource(source)
                    }
                }
                discardRadarTileErrors(for: sourcesToClear)
                retiredRadarLayers.removeAll()
                appliedIdentity = identity
                mapView?.setNeedsDisplay()
                return
            }

            // Give every frame its own source/layer IDs. Keep the previous
            // frame visible while the incoming source loads, but add the new layer
            // hidden. mapViewDidBecomeIdle reveals the incoming layer and retires
            // the old one only after tiles settle; on failure the old frame remains
            // visible. This avoids both blank gaps and blending different times.
            // Keep at most one rollback frame so refreshes cannot accumulate sources.
            for item in retiredRadarLayers {
                if let layer = style.layer(withIdentifier: item.layerID) {
                    style.removeLayer(layer)
                }
                if let source = style.source(withIdentifier: item.sourceID) {
                    style.removeSource(source)
                }
            }
            discardRadarTileErrors(for: retiredRadarLayers.map(\.sourceID))
            retiredRadarLayers.removeAll()

            if let layerID = activeRadarLayerID, let sourceID = activeRadarSourceID {
                retiredRadarLayers.append((layerID, sourceID))
                // Keep the last successful radar frame visible while the incoming
                // frame requests and loads its tiles. Hiding this layer here creates
                // a blank map interval whenever the next frame is not ready yet.
                // The old layer is removed only after mapViewDidBecomeIdle confirms
                // that the incoming source settled without a tile error.
            }

            radarLayerSequence += 1
            let suffix = String(radarLayerSequence)
            let sourceID = "regnvakt-radar-source-\(suffix)"
            let layerID = "regnvakt-radar-layer-\(suffix)"
            radarTileErrorLock.lock()
            trackedRadarSourceIDs.insert(sourceID)
            radarTileErrorLock.unlock()

            if let image = latestImage {
                let source = MLNImageSource(
                    identifier: sourceID,
                    coordinateQuad: SWEREF99.imageQuad,
                    image: image
                )
                let layer = MLNRasterStyleLayer(identifier: layerID, source: source)
                layer.rasterOpacity = NSExpression(forConstantValue: 0.86)
                style.addSource(source)
                style.addLayer(layer)
            } else if let template = latestTileURL {
                let source = MLNRasterTileSource(
                    identifier: sourceID,
                    tileURLTemplates: [template],
                    options: nil
                )
                let layer = MLNRasterStyleLayer(identifier: layerID, source: source)
                layer.rasterOpacity = NSExpression(forConstantValue: 0.76)
                // A fade blends distinct observation times and creates a false
                // trailing echo. Keep it active for tile requests but transparent until ready.
                layer.rasterFadeDuration = NSExpression(forConstantValue: 0)
                layer.rasterOpacity = NSExpression(forConstantValue: 0)
                style.addSource(source)
                style.addLayer(layer)
            }

            activeRadarLayerID = layerID
            activeRadarSourceID = sourceID
            appliedIdentity = identity
            applyCloudsIfReady()
            applyPrecipitationTypesIfReady()
        }
    }
}
}
