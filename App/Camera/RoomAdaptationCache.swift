import Foundation

/// Checkpoint small corrections separately from room photos. All writes run on the main actor,
/// outside the capture and analysis queues, and only when a correction has actually changed.
@MainActor
final class RoomAdaptationCache {
    private let store: RoomProfileStore
    private var values: [UUID: RoomAdaptation] = [:]
    private var dirty = false
    private var nextWrite = 0.0

    init(store: RoomProfileStore) {
        self.store = store
        values = (try? store.loadAdaptations()) ?? [:]
    }

    func setups(for profiles: [RoomProfile]) -> [UUID: RoomLearningSetup] {
        var setups = [UUID: RoomLearningSetup]()
        for profile in profiles where profile.reference != nil {
            let key = profile.learningKey
            setups[profile.id] = RoomLearningSetup(key: key, enabled: profile.learningEnabled,
                                                  adaptation: values[key] ?? RoomAdaptation())
        }
        return setups
    }

    func receive(_ report: RoomLearningReport) throws {
        let now = ProcessInfo.processInfo.systemUptime
        if report.status == .learning, values[report.key] != report.adaptation {
            if values[report.key] != nil || report.adaptation.offsets.contains(where: { $0 != 0 }) {
                values[report.key] = report.adaptation
                dirty = true
            }
        }
        if dirty, now >= nextWrite {
            nextWrite = now + 30
            try flush()
        }
    }

    /// A replacement reference, reset or deletion invalidates even updates still queued for the UI.
    func discardObsolete(in library: RoomProfiles) throws {
        let valid = Set(library.profiles.filter { $0.reference != nil }.map(\.learningKey))
        let previous = values.count
        values = values.filter { valid.contains($0.key) }
        if values.count != previous {
            dirty = true
            try flush()
        }
    }

    func flush() throws {
        guard dirty else { return }
        try store.saveAdaptations(values)
        dirty = false
    }
}
