import Foundation

struct RadarTilePixels: Sendable {
    let x: Int
    let y: Int
    let pixels: [UInt8]
    let width: Int
    let height: Int
}

/// Coalesces concurrent requests for the same radar tile.
///
/// Each in-flight entry carries an identity token. A waiter may resume after a
/// newer request for the same key has already been installed, so cleanup must
/// only remove the exact task it originally awaited.
actor TilePixelRequestCoordinator {
    private struct Entry {
        let id: UUID
        let task: Task<RadarTilePixels, Error>
    }

    private var inFlight: [String: Entry] = [:]

    func value(
        for key: String,
        operation: @escaping @Sendable () async throws -> RadarTilePixels
    ) async throws -> RadarTilePixels {
        let entry: Entry
        if let existing = inFlight[key] {
            entry = existing
        } else {
            let created = Entry(id: UUID(), task: Task { try await operation() })
            inFlight[key] = created
            entry = created
        }

        do {
            let result = try await entry.task.value
            // Awaiting an unstructured shared task does not automatically
            // propagate cancellation from this individual waiter.
            try Task.checkCancellation()
            removeEntry(for: key, matching: entry.id)
            return result
        } catch {
            removeEntry(for: key, matching: entry.id)
            throw error
        }
    }

    private func removeEntry(for key: String, matching id: UUID) {
        guard inFlight[key]?.id == id else { return }
        inFlight[key] = nil
    }
}
