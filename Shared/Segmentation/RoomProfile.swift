import Foundation

struct RoomProfile: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let cameraID: String
    var name: String
    let reference: RoomReference?
    private var signature: LegacyRoomSignature?
    fileprivate var learningPaused: Bool?
    fileprivate var learningRevision: UUID?
    var fingerprint: RoomFingerprint?
    var canRecognize: Bool { fingerprint != nil }
    var needsReference: Bool { signature != nil && reference == nil }
    var learningEnabled: Bool { reference != nil && learningPaused != true }
    var learningKey: UUID { learningRevision ?? id }

    init(id: UUID = UUID(), cameraID: String, name: String, reference: RoomReference? = nil,
         fingerprint: RoomFingerprint? = nil) {
        self.id = id
        self.cameraID = cameraID
        self.name = name
        self.reference = reference
        self.fingerprint = reference?.fingerprint ?? fingerprint
    }
}

struct RoomProfiles: Codable, Equatable, Sendable {
    private(set) var profiles: [RoomProfile] = []
    private var selectedIDs: [String: UUID] = [:]
    private var automaticCameraIDs = Set<String>()

    init() {}

    /// Apply the same checks to restored profiles and selections as to interactive edits.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let saved = try values.decode([RoomProfile].self, forKey: .profiles)
        guard Set(saved.map(\.id)).count == saved.count else { throw RoomProfileError.invalidData }
        for profile in saved { try save(profile) }
        selectedIDs.removeAll()
        for (camera, id) in try values.decode([String: UUID].self, forKey: .selectedIDs) {
            try select(id, for: camera)
        }
        for camera in try values.decodeIfPresent(Set<String>.self, forKey: .automaticCameraIDs) ?? [] {
            if !canRecognize(for: camera), profiles.contains(where: { $0.cameraID == camera && $0.needsReference }) {
                continue
            }
            try setAutomatic(true, for: camera)
        }
    }

    func selected(for cameraID: String) -> RoomProfile? {
        guard let id = selectedIDs[cameraID] else { return nil }
        return profiles.first { $0.id == id && $0.cameraID == cameraID }
    }

    func canRecognize(for cameraID: String) -> Bool {
        profiles.contains { $0.cameraID == cameraID && $0.canRecognize }
    }

    func isAutomatic(for cameraID: String) -> Bool {
        automaticCameraIDs.contains(cameraID)
    }

    /// Automatic recognition leaves the previous manual choice available when turned off.
    mutating func setAutomatic(_ enabled: Bool, for cameraID: String) throws {
        if enabled {
            guard canRecognize(for: cameraID) else { throw RoomProfileError.missingReference }
            automaticCameraIDs.insert(cameraID)
        } else {
            automaticCameraIDs.remove(cameraID)
        }
    }

    mutating func select(_ id: UUID?, for cameraID: String) throws {
        if let id, !profiles.contains(where: { $0.id == id && $0.cameraID == cameraID }) {
            throw RoomProfileError.wrongCamera
        }
        selectedIDs[cameraID] = id
        automaticCameraIDs.remove(cameraID)
    }

    mutating func save(_ profile: RoomProfile) throws {
        var profile = profile
        profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !profile.name.isEmpty else { throw RoomProfileError.emptyName }
        guard !profile.cameraID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RoomProfileError.wrongCamera
        }
        if let reference = profile.reference {
            guard reference.width == AccessoryDetail.standard.rawValue, reference.height == reference.width * 9 / 16
            else { throw RoomProfileError.invalidData }
        }
        if let fingerprint = profile.fingerprint, !fingerprint.isValid { throw RoomProfileError.invalidData }
        guard !profiles.contains(where: {
            $0.cameraID == profile.cameraID && $0.id != profile.id && $0.name.caseInsensitiveCompare(profile.name) == .orderedSame
        }) else { throw RoomProfileError.duplicateName }
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            let old = profiles[index]
            guard old.cameraID == profile.cameraID else { throw RoomProfileError.wrongCamera }
            if profile.reference != nil {
                profile.learningPaused = old.learningPaused
                profile.learningRevision = old.reference == profile.reference ? old.learningRevision : UUID()
            }
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        selectedIDs[profile.cameraID] = profile.id
        disableIfUnavailable(for: profile.cameraID)
    }

    /// Learning settings never select a different view or switch off automatic recognition.
    mutating func setLearningEnabled(_ enabled: Bool, for id: UUID, cameraID: String) throws {
        let index = try referenceIndex(id, cameraID: cameraID)
        profiles[index].learningPaused = !enabled
    }

    mutating func resetAdaptation(for id: UUID, cameraID: String) throws {
        let index = try referenceIndex(id, cameraID: cameraID)
        profiles[index].learningRevision = UUID()
    }

    private func referenceIndex(_ id: UUID, cameraID: String) throws -> Int {
        guard let index = profiles.firstIndex(where: { $0.id == id && $0.cameraID == cameraID }) else {
            throw RoomProfileError.wrongCamera
        }
        guard profiles[index].reference != nil else { throw RoomProfileError.missingReference }
        return index
    }

    mutating func remove(_ id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        let cameraID = profiles.remove(at: index).cameraID
        if selectedIDs[cameraID] == id { selectedIDs[cameraID] = nil }
        disableIfUnavailable(for: cameraID)
    }

    private mutating func disableIfUnavailable(for cameraID: String) {
        if isAutomatic(for: cameraID), !canRecognize(for: cameraID) {
            automaticCameraIDs.remove(cameraID)
        }
    }
}

enum RoomProfileError: LocalizedError {
    case emptyName, duplicateName, wrongCamera, missingReference, invalidData

    var errorDescription: String? {
        switch self {
        case .emptyName: "Bitte gib dem Raumprofil einen Namen."
        case .duplicateName: "Für diese Kamera gibt es bereits ein Raumprofil mit diesem Namen."
        case .wrongCamera: "Das Raumprofil ist für diese Kamera nicht verfügbar."
        case .missingReference: "Lerne zuerst ein Raumprofil für diese Kamera ein."
        case .invalidData: "Die Daten des Raumprofils sind ungültig."
        }
    }
}
