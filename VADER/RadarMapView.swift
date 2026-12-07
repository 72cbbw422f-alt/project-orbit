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
            let libreError = "LibreWXR:s radarbild kunde inte hämtas"
            // SMHI remains an independent fallback using its official composite.
            do {
                let frames = try await loadSMHIFrames()
                guard frames.contains(where: { $0.time <= Date() }) else {
                    throw URLError(.dataNotAllowed)
                }
                return ("", .smhi, frames, libreError)
            } catch {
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
        let tileCount = pow(2.0, zoom)
        let latitude = min(85.0511, max(-85.0511, coordinate.latitude))
        let x = Int(floor((coordinate.longitude + 180.0) / 360.0 * tileCount))
        let radians = latitude * .pi / 180.0
        let y = Int(floor((1.0 - log(tan(radians) + 1.0 / cos(radians)) / .pi) / 2.0 * tileCount))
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

    static func hasPrecipitation(host: String, frame: RadarFrame, coordinate: CLLocationCoordinate2D) async throws -> Bool {
        let zoom = frame.provider == .libreWXR ? 12.0 : 7.0
        let tileCount = pow(2.0, zoom)
        let latitude = min(85.0511, max(-85.0511, coordinate.latitude))
        let xPosition = (coordinate.longitude + 180.0) / 360.0 * tileCount
        let latitudeRadians = latitude * .pi / 180.0
        let yPosition = (1.0 - log(tan(latitudeRadians) + 1.0 / cos(latitudeRadians)) / .pi) / 2.0 * tileCount
        let tileX = Int(floor(xPosition))
        let tileY = Int(floor(yPosition))
        let pixelX = min(511, max(0, Int((xPosition - Double(tileX)) * 512)))
        let pixelY = min(511, max(0, Int((yPosition - Double(tileY)) * 512)))
        let normalizedHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedFramePath = frame.path.hasPrefix("/") ? frame.path : "/\(frame.path)"
        let urlString = "\(normalizedHost)\(normalizedFramePath)/512/\(Int(zoom))/\(tileX)/\(tileY)/10/1_1.png"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data),
              let cgImage = image.cgImage else { throw URLError(.cannotDecodeContentData) }

        let width = cgImage.width
        let height = cgImage.height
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

        var opaqueSamples = 0
        for dy in -2...2 {
            for dx in -2...2 {
                let px = min(width - 1, max(0, pixelX + dx))
                let py = min(height - 1, max(0, pixelY + dy))
                let alpha = pixels[(py * width + px) * bytesPerPixel + 3]
                if alpha > 24 { opaqueSamples += 1 }
            }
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
                    .font(.system(size: 19, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                Text(title)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color(red: 0.10, green: 0.13, blue: 0.17) : .white.opacity(0.86))
            .frame(maxWidth: .infinity)
            .frame(height: 66)
            .background {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(isSelected
                        ? LinearGradient(colors: [accent, Color(red: 0.96, green: 0.48, blue: 0.31)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(red: 0.15, green: 0.22, blue: 0.31), Color(red: 0.11, green: 0.17, blue: 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(isSelected ? .white.opacity(0.55) : .white.opacity(0.13), lineWidth: 1)
            }
            .shadow(color: isSelected ? accent.opacity(0.20) : .clear, radius: 9, y: 3)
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

    // This derived field depends only on model samples, map center and gust mode.
    // Keep it outside TimelineView so 8 Hz particle animation does not rebuild
    // the 120-cell interpolation grid on every animation tick.
    private var fieldGrid: [WindVector] {
        var grid = [WindVector](repeating: (0, 0, 0), count: nx * ny)
        guard samples.count >= 9, projectedPoints.count == samples.count else { return grid }
        let screenPositions = Dictionary(uniqueKeysWithValues: projectedPoints.map { ($0.id, $0) })
        // Ignore samples far beyond the visible viewport. The model grid already
        // includes a deliberate geographic margin, so a loose screen-space bound
        // preserves edge support while preventing distant samples from biasing
        // the interpolation after a pan or zoom.
        let visibleSamples = samples.filter { sample in
            guard let point = screenPositions[sample.id] else { return false }
            return point.x >= -0.35 && point.x <= 1.35 &&
                   point.y >= -0.35 && point.y <= 1.35
        }
        let interpolationSamples = visibleSamples.count >= 9 ? visibleSamples : samples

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
        TimelineView(.animation(minimumInterval: 1.0 / 8.0, paused: !show || samples.count < 9)) { timeline in
            Canvas { context, size in
                guard show, samples.count >= 9 else { return }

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

    // Derived once when SwiftUI evaluates this view body, not inside Canvas'
    // drawing closure. Canvas can then redraw without repeating 72×54×81
    // inverse-distance calculations.
    private var temperatureGrid: [Double] {
        guard show else { return [] }
        let valid = visibleTemperatureSamples
        guard valid.count >= 9 else { return [] }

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
        let grid = temperatureGrid
        let values = visibleTemperatureSamples.map(\.value)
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
    @State private var precipitationType = "Hämtar nederbördstyp…"
    @State private var typeDetail = "Modellbedömning vid vald plats"
    @State private var radarAtPlace = "Kontrollerar radar över vald plats…"
    @State private var radarPlaceRequestID = UUID()
    @State private var precipitationTypeRequestID = UUID()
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
                            Task { await refreshWindField(center: mapCoordinate) }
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
                                windRefreshTask?.cancel()
                                if windSamples.isEmpty {
                                    windRefreshTask = Task { @MainActor in
                                        await refreshWindField(center: center, zoom: zoom, size: size)
                                    }
                                } else {
                                    windRefreshTask = Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 700_000_000)
                                        guard !Task.isCancelled else { return }
                                        await refreshWindField(center: center, zoom: zoom, size: size)
                                    }
                                }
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

                Group {
                    if let radarSourceStatus, !showWind {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color(red: 0.98, green: 0.68, blue: 0.40))
                        Text(radarSourceStatus)
                            .foregroundStyle(.white.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 12)
                    .padding(.top, 5)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 52, alignment: .center)

                Group {
                    if showRadar, let selectedFrame {
                    HStack(spacing: 9) {
                        Button { selectedIndex = max(0, selectedIndex - 1) } label: {
                            Image(systemName: "backward.end.fill").font(.system(size: 12, weight: .bold))
                                .frame(width: 28, height: 34)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                let previewIndex = min(max(0, Int(scrubberIndex.rounded())), frames.count - 1)
                                let previewFrame = frames.indices.contains(previewIndex) ? frames[previewIndex] : selectedFrame
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider == .libreWXR ? "LIBREWXR" : provider == .rainViewer ? "RAINVIEWER" : "SMHI")
                                        .font(.system(size: 10, weight: .heavy)).tracking(0.8).foregroundStyle(Color.cyan)
                                    HStack(spacing: 5) {
                                        Circle().fill(radarFrameFreshnessColor(for: previewFrame)).frame(width: 6, height: 6)
                                        Text(radarFrameAgeText(for: previewFrame))
                                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.78))
                                    }
                                }
                                Spacer()
                                Text(previewFrame.time.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            }
                            Slider(value: $scrubberIndex,
                                   in: 0...Double(max(0, frames.count - 1)),
                                   onEditingChanged: { editing in
                                       if editing {
                                           isPlaying = false
                                       } else {
                                           selectedIndex = min(max(0, Int(scrubberIndex.rounded())), frames.count - 1)
                                       }
                                   })
                            .tint(Color(red: 0.98, green: 0.58, blue: 0.40))
                            .disabled(frames.count < 2)
                        }
                        Button { isPlaying.toggle() } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13, weight: .bold))
                                .frame(width: 34, height: 34)
                                .background(Color(red: 0.98, green: 0.66, blue: 0.47), in: Circle())
                                .foregroundStyle(Color(red: 0.07, green: 0.10, blue: 0.14))
                        }
                        Button { selectedIndex = min(frames.count - 1, selectedIndex + 1) } label: {
                            Image(systemName: "forward.end.fill").font(.system(size: 12, weight: .bold))
                                .frame(width: 28, height: 34)
                        }
                    }
                    .foregroundStyle(Color(red: 0.98, green: 0.66, blue: 0.47))
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
                    .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 3)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 76, alignment: .center)

                VStack(spacing: 12) {
                    HStack(spacing: 9) {
                        RadarLayerButton(title: "Regn", symbol: "cloud.rain.fill", isSelected: showRadar) {
                            withAnimation(.easeInOut(duration: 0.32)) {
                                showWind = false
                                showTemperature = false
                                showClouds = false
                                showPrecipitationTypes = false
                                showRadar = true
                                isPlaying = false
                            }
                            if frames.isEmpty { Task { await refreshRadar() } }
                            else { selectedIndex = latestObservedFrameIndex }
                        }
                        RadarLayerButton(title: "Vind", symbol: "wind", isSelected: showWind) {
                            withAnimation(.easeInOut(duration: 0.32)) {
                                showWind = true
                                showTemperature = false
                                showClouds = false
                                showPrecipitationTypes = false
                                showRadar = false
                            }
                            if windSamples.isEmpty { Task { await refreshWindField() } }
                        }
                        RadarLayerButton(title: "Temperatur", symbol: "thermometer.medium", isSelected: showTemperature) {
                            withAnimation(.easeInOut(duration: 0.32)) {
                                showWind = false
                                showTemperature = true
                                showClouds = false
                                showPrecipitationTypes = false
                                showRadar = false
                            }
                            if windSamples.isEmpty {
                                windRefreshTask?.cancel()
                                Task { await refreshWindField(center: windMapCenter ?? mapCoordinate) }
                            }
                        }
                    }
                    .padding(5)
                    .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))

                    Group {
                    if showWind {
                        HStack(spacing: 10) {
                            ForEach(WindLayer.allCases, id: \.self) { layer in
                                Button {
                                    windLayer = layer
                                    if windSamples.isEmpty { Task { await refreshWindField() } }
                                } label: {
                                    Text(layer.rawValue)
                                        .font(.system(size: 13, weight: .bold))
                                        .frame(maxWidth: .infinity).frame(height: 38)
                                        .foregroundStyle(windLayer == layer ? Color.white : .white.opacity(0.72))
                                        .background(windLayer == layer ? Color(red: 0.10, green: 0.47, blue: 0.62) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(windLayer == layer ? Color.cyan.opacity(0.9) : Color.white.opacity(0.14), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 0)
                            Text(windUpdated?.formatted(date: .omitted, time: .shortened) ?? "—")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    } else {
                        Color.clear
                    }
                    }
                    .frame(height: 38, alignment: .center)

                    if showTemperature {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("TEMPERATUR ÖVER KARTOMRÅDET")
                                .font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(Color.cyan)
                            Text("Open-Meteo • aktuell lufttemperatur på 2 meters höjd")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.68))
                            HStack {
                                Text(windStatus)
                                Spacer()
                                Text(windUpdated?.formatted(date: .omitted, time: .shortened) ?? "—")
                                    .monospacedDigit()
                            }
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                            if let center = windSamples.first(where: { $0.id == 40 }) {
                                Text("Temperatur vid kartans mittpunkt: \(String(format: "%.1f", center.temperature)) °C")
                                    .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            }
                            let projectedTemperaturePoints = Dictionary(uniqueKeysWithValues: windScreenPoints.map { ($0.id, $0) })
                            let temperatureValues = windSamples.compactMap { sample -> Double? in
                                guard let point = projectedTemperaturePoints[sample.id],
                                      sample.temperature.isFinite,
                                      point.x.isFinite, point.y.isFinite,
                                      point.x >= -0.20, point.x <= 1.20,
                                      point.y >= -0.20, point.y <= 1.20 else { return nil }
                                return sample.temperature
                            }
                            let minimumTemperature = temperatureValues.min() ?? 0
                            let maximumTemperature = temperatureValues.max() ?? 0
                            VStack(alignment: .leading, spacing: 5) {
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.10, green: 0.28, blue: 0.86),
                                        Color(red: 0.08, green: 0.68, blue: 0.98),
                                        Color(red: 0.12, green: 0.82, blue: 0.72),
                                        Color(red: 0.38, green: 0.82, blue: 0.30),
                                        Color(red: 0.96, green: 0.82, blue: 0.20),
                                        Color(red: 0.98, green: 0.48, blue: 0.18),
                                        Color(red: 0.86, green: 0.18, blue: 0.20)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(height: 8)
                                .clipShape(Capsule())
                                HStack {
                                    Text(String(format: "%.1f °C", minimumTemperature))
                                    Spacer()
                                    Text("Temperaturskala • lokalt intervall")
                                    Spacer()
                                    Text(String(format: "%.1f °C", maximumTemperature))
                                }
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.72))
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))
                        .frame(height: 148, alignment: .top)
                    }
                    if showWind {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(windStatus).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            if let sample = windSamples.first(where: { $0.id == 60 }) {
                                Text("\(windLayer == .gust ? "Byvind" : "Vind") vid kartans mittpunkt: \(String(format: "%.1f", windLayer == .gust ? sample.gust : sample.speed)) m/s • \(Int(sample.direction.rounded()))°")
                                    .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.82))
                            }
                            HStack(spacing: 10) {
                                ForEach([("0–4", Color.cyan), ("4–8", Color.green), ("8–12", Color.yellow), ("12–17", Color.orange), ("17+", Color.red)], id: \.0) { item in
                                    HStack(spacing: 4) { Circle().fill(item.1).frame(width: 7, height: 7); Text(item.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.75)) }
                                }
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))
                        .frame(height: 148, alignment: .top)
                    }
                    if showClouds {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("MOLNTÄCKE ÖVER KARTOMRÅDET")
                                .font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(Color.cyan)
                            Text("Open-Meteo-modell • geografiskt placerade mätpunkter, inte satellitbilder.")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.68))
                            HStack {
                                Text(windStatus)
                                Spacer()
                                Text(windUpdated?.formatted(date: .omitted, time: .shortened) ?? "—")
                                    .monospacedDigit()
                            }
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                            if let center = windSamples.first(where: { $0.id == 60 }) {
                                Text("Molnighet vid kartans mittpunkt: \(Int(center.cloudCover.rounded())) %")
                                    .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))
                        .frame(height: 148, alignment: .top)
                    }
                    if showPrecipitationTypes {
                        let rainCount = windSamples.filter { $0.precipitationType == 1 && $0.precipitation >= 0.05 }.count
                        let snowCount = windSamples.filter { $0.precipitationType == 2 && $0.precipitation >= 0.05 }.count
                        let mixedCount = windSamples.filter { $0.precipitationType == 3 && $0.precipitation >= 0.05 }.count
                        VStack(alignment: .leading, spacing: 9) {
                            Text("NEDERBÖRDSTYP ÖVER KARTAN")
                                .font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(Color.cyan)
                            Text("Prognosmodell från Open-Meteo – inte en klassificering av radarbildens pixlar.")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.68))
                            Text("Vill du se uppmätt nederbörd? Slå på regnlagret för radardata.")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(red: 0.98, green: 0.68, blue: 0.49))
                            Text(precipitationDiagnostics)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.82))
                            HStack(spacing: 12) {
                                legendItem("Regn", color: Color(red: 0.18, green: 0.58, blue: 0.96), count: rainCount)
                                legendItem("Snö", color: Color(red: 0.82, green: 0.92, blue: 1.0), count: snowCount)
                                legendItem("Blandat", color: Color(red: 0.68, green: 0.42, blue: 0.88), count: mixedCount)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))
                        .frame(height: 148, alignment: .top)
                    } else if showRadar {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("NEDERBÖRDSRADAR")
                                .font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(Color.cyan)
                            Text("Observerad nederbörd från \(provider.rawValue).")
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.78))
                            HStack {
                                Label("Senaste bild", systemImage: "dot.radiowaves.left.and.right")
                                Spacer()
                                Text(selectedFrame?.time.formatted(date: .omitted, time: .shortened) ?? "—")
                                    .monospacedDigit()
                            }
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.12, green: 0.16, blue: 0.21), in: RoundedRectangle(cornerRadius: 15))
                        .frame(height: 148, alignment: .top)
                    }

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
                                ForEach(nowcastPoints.prefix(6)) { point in
                                    VStack(spacing: 2) {
                                        Text(String(format: "%.1f", point.precipitationRate ?? 0))
                                            .font(.system(size: 13, weight: .bold).monospacedDigit())
                                            .foregroundStyle(.white)
                                        Capsule()
                                            .fill(Color.cyan.opacity(0.9))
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
                                    .accessibilityLabel("\(point.time.formatted(date: .omitted, time: .shortened)), \(String(format: "%.1f", point.precipitationRate ?? 0)) millimeter per hour")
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
            async let typeLoad: Void = refreshPrecipitationType()
            async let nowcastLoad: Void = refreshNowcast()
            _ = await (radarLoad, typeLoad, nowcastLoad)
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
            // Invalidate every location-bound response as soon as the map moves.
            radarPlaceRequestID = UUID()
            precipitationTypeRequestID = UUID()
            nowcastRequestID = UUID()
            // A newly selected town is a new geographic map context.
            Task {
                if showWind || showTemperature || showClouds || showPrecipitationTypes {
                    await refreshWindField(center: mapCoordinate)
                }
                await refreshPrecipitationType()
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

    private var precipitationSymbol: String {
        let text = precipitationType.lowercased()
        if text.contains("blandad") { return "cloud.sleet.fill" }
        if text.contains("snö") { return "cloud.snow.fill" }
        if text.contains("hagel") { return "cloud.hail.fill" }
        if text.contains("duggregn") { return "cloud.drizzle.fill" }
        if text.contains("regn") { return "cloud.rain.fill" }
        return "cloud.fill"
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
        // Each inspection owns a token. Only the newest request for the same
        // frame and coordinate may publish a result to the UI.
        let requestID = UUID()
        radarPlaceRequestID = requestID
        let requestedCoordinateKey = coordinateKey

        guard !isPlaying else { return }
        guard showRadar, let frame = selectedFrame, frame.provider == .rainViewer || frame.provider == .libreWXR else {
            radarAtPlace = "Platsavläsning inte tillgänglig för denna radarkälla"
            return
        }

        do {
            let hit = try await RadarService.hasPrecipitation(
                host: radarHost,
                frame: frame,
                coordinate: mapCoordinate
            )
            guard radarPlaceRequestID == requestID,
                  !isPlaying,
                  showRadar,
                  selectedFrame?.id == frame.id,
                  coordinateKey == requestedCoordinateKey else { return }
            radarAtPlace = hit ? "Radarträff vid vald plats" : "Ingen tydlig radarträff vid vald plats"
        } catch {
            guard radarPlaceRequestID == requestID,
                  !isPlaying,
                  showRadar,
                  selectedFrame?.id == frame.id,
                  coordinateKey == requestedCoordinateKey else { return }
            radarAtPlace = "Kunde inte läsa av radar över vald plats"
        }
    }

    @MainActor
    private func refreshPrecipitationType() async {
        let requestID = UUID()
        precipitationTypeRequestID = requestID
        let requestedCoordinate = mapCoordinate
        let requestedPlace = place

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(requestedCoordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(requestedCoordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,precipitation,rain,showers,snowfall"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components.url else {
            guard precipitationTypeRequestID == requestID else { return }
            precipitationType = "Nederbördstyp saknas"
            typeDetail = "Kunde inte skapa modellbegäran"
            return
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled, precipitationTypeRequestID == requestID,
                  coordinateKey == String(format: "%.5f,%.5f", requestedCoordinate.latitude, requestedCoordinate.longitude) else { return }
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = root["current"] as? [String: Any],
                  let temperature = (current["temperature_2m"] as? NSNumber)?.doubleValue,
                  temperature.isFinite,
                  let code = (current["weather_code"] as? NSNumber)?.intValue else {
                throw URLError(.cannotParseResponse)
            }

            // Optional precipitation components may be absent in a valid model
            // response; the WMO code remains the fallback classification.
            let rain = (current["rain"] as? NSNumber)?.doubleValue ?? 0
            let showers = (current["showers"] as? NSNumber)?.doubleValue ?? 0
            let snow = (current["snowfall"] as? NSNumber)?.doubleValue ?? 0
            guard rain.isFinite, showers.isFinite, snow.isFinite else {
                throw URLError(.cannotParseResponse)
            }

            guard !Task.isCancelled, precipitationTypeRequestID == requestID else { return }
            precipitationType = Self.precipitationName(
                code: code,
                temperature: temperature,
                rain: max(0, rain) + max(0, showers),
                snow: max(0, snow)
            )
            typeDetail = "Modellbedömning • \(Int(temperature.rounded()))°C vid \(requestedPlace)"
        } catch {
            guard !Task.isCancelled, precipitationTypeRequestID == requestID else { return }
            precipitationType = "Nederbördstyp saknas"
            typeDetail = "Kunde inte hämta modellbedömning"
        }
    }

    @MainActor
    private func refreshNowcast() async {
        let requestID = UUID()
        nowcastRequestID = requestID
        let requestedCoordinate = mapCoordinate

        var components = URLComponents(string: "https://api.met.no/weatherapi/nowcast/2.0/complete")!
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(requestedCoordinate.latitude)),
            URLQueryItem(name: "lon", value: String(requestedCoordinate.longitude))
        ]
        guard let url = components.url else {
            guard nowcastRequestID == requestID else { return }
            nowcastPoints = []
            nowcastStatus = "Kunde inte skapa närprognosbegäran."
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Regnvakt/1.0 (iOS weather app)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled, nowcastRequestID == requestID,
                  coordinateKey == String(format: "%.5f,%.5f", requestedCoordinate.latitude, requestedCoordinate.longitude) else { return }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }

            let result = try RadarNowcastParser.parse(data)
            let parsed = result.points
            guard !Task.isCancelled, nowcastRequestID == requestID else { return }
            nowcastPoints = Array(parsed.prefix(8))
            nowcastUpdated = Date()

            switch result.coverage {
            case .ok:
                let hasPrecipitation = parsed.contains { ($0.precipitationRate ?? 0) >= 0.1 }
                nowcastStatus = hasPrecipitation
                    ? "Radarbaserad korttidsprognos. Staplarna visar nederbördsintensitet (mm/h)."
                    : "Ingen nederbörd väntas de närmaste prognostimmarna. Värdena visas i mm/h."
            case .temporarilyUnavailable:
                nowcastStatus = "MET Norways radartäckning är tillfälligt ur funktion här."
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
            nowcastPoints = []
            nowcastStatus = "Kunde inte hämta MET Norways närprognos."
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
        windStatus = "Hämtar vinddata över området…"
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
            URLQueryItem(name: "current", value: "temperature_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,cloud_cover,precipitation,rain,showers,snowfall,weather_code"),
            URLQueryItem(name: "hourly", value: "precipitation_type,precipitation,rain,snowfall"),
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
            let commonForecastTarget = Date().addingTimeInterval(30 * 60)
            for (index, root) in locations.enumerated() {
                guard index < coordinates.count,
                      let current = root["current"] as? [String: Any],
                      let temperature = (current["temperature_2m"] as? NSNumber)?.doubleValue,
                      temperature.isFinite else { continue }
                // Temperature is the primary field for the temperature layer.
                // Missing wind variables must not discard a valid temperature
                // sample from the same Open-Meteo response.
                let speed = (current["wind_speed_10m"] as? NSNumber)?.doubleValue ?? 0
                let direction = (current["wind_direction_10m"] as? NSNumber)?.doubleValue ?? 0
                let gust = (current["wind_gusts_10m"] as? NSNumber)?.doubleValue ?? speed

                let cloud = (current["cloud_cover"] as? NSNumber)?.doubleValue ?? 0
                let rain = (current["rain"] as? NSNumber)?.doubleValue ?? 0
                let showers = (current["showers"] as? NSNumber)?.doubleValue ?? 0
                let snow = (current["snowfall"] as? NSNumber)?.doubleValue ?? 0
                let precipitation = (current["precipitation"] as? NSNumber)?.doubleValue ?? max(rain + showers, snow)
                let code = (current["weather_code"] as? NSNumber)?.intValue ?? 0

                // Prefer Open-Meteo's explicit hourly precipitation classification.
                // The hourly type is instantaneous; precipitation is the preceding-hour amount.
                let hourly = root["hourly"] as? [String: Any]
                let hourlyTimes = hourly?["time"] as? [String] ?? []
                let hourlyTypes = hourly?["precipitation_type"] as? [NSNumber] ?? []
                let hourlyAmounts = hourly?["precipitation"] as? [NSNumber] ?? []
                let hourlyRain = hourly?["rain"] as? [NSNumber] ?? []
                let hourlySnow = hourly?["snowfall"] as? [NSNumber] ?? []
                // Open-Meteo normally returns ISO-8601 timestamps with an explicit
                // UTC offset. Keep a local-time fallback for responses without an offset.
                let timeZoneName = root["timezone"] as? String ?? "Europe/Stockholm"
                let localTimeZone = TimeZone(identifier: timeZoneName) ?? .current
                let isoFormatter = ISO8601DateFormatter()
                isoFormatter.formatOptions = [.withInternetDateTime]
                let localFormatter = DateFormatter()
                localFormatter.locale = Locale(identifier: "en_US_POSIX")
                localFormatter.timeZone = localTimeZone
                localFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
                // Use one shared forecast instant for every point in the map.
                // Choosing each point's wettest hour independently creates a
                // spatially incoherent layer (different places, different times).
                // Aim 30 minutes ahead so the nearest hourly timestamp normally
                // resolves to the next forecast hour across the whole grid.
                let nearestHourlyIndex = hourlyTimes.enumerated().compactMap { item -> (Int, TimeInterval)? in
                    let date = isoFormatter.date(from: item.element) ?? localFormatter.date(from: item.element)
                    guard let date else { return nil }
                    return (item.offset, abs(date.timeIntervalSince(commonForecastTarget)))
                }.min { $0.1 < $1.1 }?.0

                let explicitType = nearestHourlyIndex.flatMap { hourlyTypes.indices.contains($0) ? hourlyTypes[$0].intValue : nil }
                let explicitAmount = nearestHourlyIndex.flatMap { hourlyAmounts.indices.contains($0) ? hourlyAmounts[$0].doubleValue : nil }
                let forecastRain = nearestHourlyIndex.flatMap { hourlyRain.indices.contains($0) ? hourlyRain[$0].doubleValue : nil } ?? 0
                let forecastSnow = nearestHourlyIndex.flatMap { hourlySnow.indices.contains($0) ? hourlySnow[$0].doubleValue : nil } ?? 0
                let classifiedAmount = explicitAmount ?? precipitation
                let type: Int
                // Use the model's actual rain/snow amount components first.
                // precipitation_type can be missing or reported as "none" at
                // the boundary of an hourly accumulation period.
                if forecastRain > 0.02 && forecastSnow > 0.02 {
                    type = 3
                } else if forecastSnow > 0.02 {
                    type = 2
                } else if forecastRain > 0.02 {
                    type = 1
                } else if let explicitType, classifiedAmount >= 0.05 {
                    switch explicitType {
                    case 1: type = 1                         // rain
                    case 5, 6: type = 2                      // snow / wet snow
                    case 3, 7, 8, 12: type = 3               // freezing / mixed / ice pellets
                    default: type = 0
                    }
                } else if snow > 0.02 && rain + showers > 0.02 {
                    type = 3
                } else if snow > 0.02 || (71...77).contains(code) || (85...86).contains(code) {
                    type = 2
                } else if rain + showers > 0.02 || (51...67).contains(code) || (80...82).contains(code) {
                    type = 1
                } else {
                    type = 0
                }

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
                    precipitation: classifiedAmount
                ))
            }

            guard !Task.isCancelled, windRequestID == requestID else { return }
            // Keep the last valid projection while replacing values for the same
            // grid. Projection identity is coordinate-based; clearing screen points
            // here would leave the overlay blank when the next grid has identical
            // coordinates and MapLibre correctly skips a redundant projection.
            windSamples = results.sorted { $0.id < $1.id }
            windSamplesCenter = center
            windUpdated = Date()
            let rainCount = results.filter { $0.precipitationType == 1 && $0.precipitation >= 0.05 }.count
            let snowCount = results.filter { $0.precipitationType == 2 && $0.precipitation >= 0.05 }.count
            let mixedCount = results.filter { $0.precipitationType == 3 && $0.precipitation >= 0.05 }.count
            let wetCount = results.filter { $0.precipitation >= 0.05 }.count
            precipitationDiagnostics = "Nederbördsdata: \(wetCount) våta punkter • regn \(rainCount), snö \(snowCount), blandat \(mixedCount) av \(results.count) svar"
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
                let layerName = showClouds ? "Molntäcke" : "Vindfält"
                windStatus = results.count == offsets.count
                    ? "\(layerName) • \(results.count) geografiskt placerade modellpunkter"
                    : "\(layerName) delvis tillgängligt • \(results.count) av \(offsets.count) punkter"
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

    private static func precipitationName(
        code: Int,
        temperature: Double,
        rain: Double,
        snow: Double
    ) -> String {
        // Prefer the model's current precipitation components when present.
        // This distinguishes mixed precipitation from a generic weather code.
        if rain > 0.02 && snow > 0.02 { return "Blandad nederbörd" }
        if snow > 0.02 { return "Snö" }
        if rain > 0.02 {
            return temperature <= 0 ? "Möjligen underkylt regn" : "Regn"
        }

        // Fall back to the WMO weather code when current amounts are zero.
        switch code {
        case 51...57: return temperature <= 0 ? "Möjligen underkylt duggregn" : "Duggregn"
        case 61...67: return temperature <= 0 ? "Möjligen underkylt regn" : "Regn"
        case 71...77, 85...86: return "Snö"
        case 80...82: return temperature <= 0 ? "Möjligen underkylda skurar" : "Regnskurar"
        case 95...99: return "Åska"
        default: return "Ingen nederbörd enligt modellen"
        }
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
            let identity = cloudsVisible
                ? latestCloudSamples.map { "\($0.id):\(String(format: "%.4f", $0.latitude)),\(String(format: "%.4f", $0.longitude)):\(Int($0.cloudCover.rounded()))" }.joined(separator: "|")
                : "hidden"
            guard identity != appliedCloudIdentity else { return }
            appliedCloudIdentity = identity

            let features: [MLNPointFeature] = latestCloudSamples.map { sample in
                let feature = MLNPointFeature()
                feature.coordinate = CLLocationCoordinate2D(latitude: sample.latitude, longitude: sample.longitude)
                feature.attributes = ["cloudCover": NSNumber(value: sample.cloudCover)]
                return feature
            }
            let shape = MLNShapeCollectionFeature(shapes: features)
            let sourceID = "regnvakt-cloud-source"
            let source: MLNShapeSource
            if let existing = style.source(withIdentifier: sourceID) as? MLNShapeSource {
                existing.shape = shape
                source = existing
            } else {
                source = MLNShapeSource(identifier: sourceID, shape: shape, options: nil)
                style.addSource(source)
            }
            let layerID = "regnvakt-cloud-layer"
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
                layer.isVisible = cloudsVisible
            }
        }

        func applyPrecipitationTypesIfReady() {
            guard styleReady, let style = mapView?.style else { return }
            let identity = precipitationTypesVisible
                ? latestCloudSamples.map { "\($0.id):\(String(format: "%.4f", $0.latitude)),\(String(format: "%.4f", $0.longitude)):\($0.precipitationType):\(String(format: "%.2f", $0.precipitation))" }.joined(separator: "|")
                : "hidden"
            guard identity != appliedPrecipitationIdentity else { return }
            appliedPrecipitationIdentity = identity

            let definitions: [(name: String, type: Int, color: UIColor)] = [
                ("rain", 1, UIColor(red: 0.12, green: 0.56, blue: 0.98, alpha: 1)),
                ("snow", 2, UIColor(red: 0.82, green: 0.93, blue: 1.0, alpha: 1)),
                ("mixed", 3, UIColor(red: 0.72, green: 0.42, blue: 0.92, alpha: 1))
            ]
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
                    layer.isVisible = precipitationTypesVisible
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
