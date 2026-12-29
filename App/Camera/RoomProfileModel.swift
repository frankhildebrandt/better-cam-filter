import Combine
import Foundation

@MainActor
final class RoomProfileModel: ObservableObject {
    @Published private var library = RoomProfiles()
    @Published private(set) var cameraID = ""
    @Published private(set) var progress: Double?
    @Published private(set) var countdown: Int?
    @Published private(set) var learnedReference: RoomReference?
    @Published private(set) var learnedFingerprint: RoomFingerprint?
    @Published private(set) var detection = RoomDetection.searching
    @Published private(set) var learningStatus = RoomLearningStatus.waiting
    @Published var error: String?
    private let store: RoomProfileStore
    private let adaptations: RoomAdaptationCache
    private(set) var loadError: String?
    private var session: UUID?
    var selectionChanged: (() -> Void)?
    var learningChanged: (() -> Void)?

    var profiles: [RoomProfile] { library.profiles.filter { $0.cameraID == cameraID } }
    var automatic: Bool { library.isAutomatic(for: cameraID) }
    var canRecognize: Bool { library.canRecognize(for: cameraID) }
    var selected: RoomProfile? {
        guard automatic else { return library.selected(for: cameraID) }
        guard let id = detection.profileID else { return nil }
        return profiles.first { $0.id == id }
    }
    var mode: RoomMode { automatic ? .automatic(profiles.filter(\.canRecognize)) : .manual(selected) }
    var learningSetups: [UUID: RoomLearningSetup] { adaptations.setups(for: profiles) }

    init(store: RoomProfileStore) {
        self.store = store
        adaptations = RoomAdaptationCache(store: store)
        do { library = try store.load() }
        catch { loadError = "Raumprofile konnten nicht geladen werden. \(error.localizedDescription)" }
        if loadError == nil { checkpoint { try adaptations.discardObsolete(in: library) } }
    }

    func useCamera(_ id: String) {
        guard id != cameraID else { return }
        cancelLearning()
        finishLearning()
        cameraID = id
        detection = .searching
        selectionChanged?()
    }

    func recognizeAutomatically() {
        guard !automatic else { return }
        update { try $0.setAutomatic(true, for: cameraID) }
    }

    /// Live choices never write to disk or restart the segmentation pipeline.
    @discardableResult
    func report(_ status: RoomDetection) -> Bool {
        guard automatic, detection != status else { return false }
        if let id = status.profileID, !profiles.contains(where: { $0.id == id && $0.canRecognize }) { return false }
        let switched = detection.profileID != status.profileID
        detection = status
        if switched { learningStatus = .waiting }
        return switched
    }

    func reportLearning(_ report: RoomLearningReport?) {
        guard let report, let selected, selected.learningKey == report.key, selected.learningEnabled else { return }
        if learningStatus != report.status { learningStatus = report.status }
        checkpoint { try adaptations.receive(report) }
    }

    func finishLearning() {
        learningStatus = .waiting
        checkpoint { try adaptations.flush() }
    }

    func setLearningEnabled(_ enabled: Bool, for id: UUID) {
        update(learningOnly: true) { try $0.setLearningEnabled(enabled, for: id, cameraID: cameraID) }
    }

    func resetAdaptation(for id: UUID) {
        update(learningOnly: true) { try $0.resetAdaptation(for: id, cameraID: cameraID) }
    }

    private func checkpoint(_ operation: () throws -> Void) {
        do { try operation() }
        catch { self.error = "Lernfortschritt konnte nicht gespeichert werden. \(error.localizedDescription)" }
    }

    func select(_ id: UUID?) {
        guard automatic || selected?.id != id else { return }
        update { try $0.select(id, for: cameraID) }
    }

    func remove(_ id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        update { $0.remove(id) }
    }

    func save(id: UUID?, name: String, reference: RoomReference?, fingerprint: RoomFingerprint? = nil) -> Bool {
        let profile = RoomProfile(id: id ?? UUID(), cameraID: cameraID, name: name,
                                  reference: reference, fingerprint: fingerprint)
        return update { try $0.save(profile) }
    }

    /// A failed write leaves both the running camera and the previous library untouched.
    @discardableResult
    private func update(learningOnly: Bool = false, _ edit: (inout RoomProfiles) throws -> Void) -> Bool {
        guard loadError == nil else { return false }
        do {
            var next = library
            try edit(&next)
            try store.save(next)
            let previous = mode
            library = next
            error = nil
            checkpoint { try adaptations.discardObsolete(in: library) }
            if learningOnly {
                finishLearning()
                learningChanged?()
                return true
            }
            let changed: Bool
            switch (previous, mode) {
            case (.manual(let before), .manual(let after)):
                changed = before?.id != after?.id || before?.reference != after?.reference || before?.needsReference != after?.needsReference
            case (_, let current):
                changed = previous != current
            }
            if changed {
                finishLearning()
                detection = .searching
                selectionChanged?()
            } else { learningChanged?() }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func beginLearning() -> UUID {
        let id = UUID()
        session = id
        progress = 0
        countdown = nil
        learnedReference = nil
        learnedFingerprint = nil
        error = nil
        return id
    }

    func cancelLearning() {
        session = nil
        progress = nil
        countdown = nil
        learnedReference = nil
        learnedFingerprint = nil
        error = nil
    }

    /// Ignore late samples from a cancelled session or the previously connected camera.
    func receive(_ update: RoomLearningUpdate, session id: UUID) {
        guard session == id else { return }
        switch update {
        case .countdown(let seconds):
            countdown = seconds
        case .progress(let fraction):
            countdown = nil
            progress = fraction
        case .view(let fingerprint):
            progress = nil
            session = nil
            learnedFingerprint = fingerprint
            if fingerprint == nil {
                error = "Zu wenig Raumstruktur sichtbar. Zeige mehr vom Raum und halte die Kamera ruhig."
            }
        case .reference(let reference):
            cancelLearning()
            learnedReference = reference
            if reference == nil {
                error = "Die Aufnahme war unruhig oder es war noch eine Person zu sehen. Bitte den Raum freimachen und wiederholen."
            }
        case .failed(let message):
            cancelLearning()
            error = message
        case .interrupted:
            cancelLearning()
            error = "Lernen unterbrochen. Prüfe die Kamera und starte den Lernlauf erneut."
        }
    }
}
