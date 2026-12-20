import Combine
import Foundation

@MainActor
final class RideStore: ObservableObject {
    @Published private(set) var rides: [RideSummary] = [] {
        didSet { hotspots = HotspotClusterer.hotspots(from: rides) }
    }
    /// Jolt locations merged across all rides. Recomputed whenever rides change.
    @Published private(set) var hotspots: [PotholeHotspot] = []
    @Published private(set) var persistenceError: String?

    var totalClaimed: Int {
        rides.reduce(0) { $0 + $1.protestTotal }
    }

    var totalEvents: Int {
        rides.reduce(0) { $0 + $1.events.count }
    }

    init() {
        load()
    }

    func add(_ ride: RideSummary) {
        rides.insert(ride, at: 0)
        save()
    }

    func ride(withID id: UUID) -> RideSummary? {
        rides.first { $0.id == id }
    }

    func fileURL(forRelativePath relativePath: String) -> URL? {
        try? RideFileSystem.fileURL(forRelativePath: relativePath)
    }

    func delete(_ ride: RideSummary) {
        rides.removeAll { $0.id == ride.id }
        if let directory = fileURL(forRelativePath: "Rides/\(ride.id.uuidString)") {
            try? FileManager.default.removeItem(at: directory)
        }
        save()
    }

    private func load() {
        do {
            let url = try summariesURL()
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            rides = try decoder.decode([RideSummary].self, from: data)
                .sorted { $0.startedAt > $1.startedAt }
        } catch {
            persistenceError = "Could not load ride history: \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(rides)
            try data.write(to: summariesURL(), options: .atomic)
            persistenceError = nil
        } catch {
            persistenceError = "Could not save ride history: \(error.localizedDescription)"
        }
    }

    private func summariesURL() throws -> URL {
        try RideFileSystem.rootDirectory().appendingPathComponent("rides.json")
    }
}
