import SwiftUI

struct RoomProfileEditor: View {
    @ObservedObject var camera: CameraModel
    @ObservedObject var rooms: RoomProfileModel
    let profile: RoomProfile?
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var accessories: Bool
    @State private var reference: RoomReference?
    @State private var fingerprint: RoomFingerprint?
    @State private var keepFingerprint = true
    @State private var confirmRemoval = false

    init(camera: CameraModel, rooms: RoomProfileModel, profile: RoomProfile?) {
        self.camera = camera
        self.rooms = rooms
        self.profile = profile
        _name = State(initialValue: profile?.name ?? "")
        _accessories = State(initialValue: profile == nil || profile?.reference != nil || profile?.needsReference == true)
        _reference = State(initialValue: profile?.reference)
        _fingerprint = State(initialValue: profile?.fingerprint)
    }

    private var learning: Bool { rooms.progress != nil }
    private var removesReference: Bool { !accessories && (reference != nil || profile?.needsReference == true) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header.disabled(learning)
            if accessories {
                RoomLearningPreview(camera: camera, rooms: rooms, reference: reference,
                                    needsReference: profile?.needsReference == true)
            } else {
                Label("Für Orte ohne sichtbares Zubehör. Das Profil ist sofort einsatzbereit.", systemImage: "person")
                recognition
                if removesReference {
                    Text("Beim Speichern werden die bisherigen Zubehördaten aus dem Profil entfernt.")
                        .foregroundStyle(.orange)
                }
            }
            if let error = rooms.error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).lineLimit(3)
            }
            Divider()
            footer
        }
        .padding(22).frame(width: 824)
        .onChange(of: rooms.learnedReference) {
            if let captured = rooms.learnedReference { reference = captured }
        }
        .onChange(of: rooms.learnedFingerprint) {
            if !accessories, let learned = rooms.learnedFingerprint {
                fingerprint = learned
                keepFingerprint = true
            }
        }
        .onChange(of: accessories) { rooms.error = nil }
        .onChange(of: camera.selectedCameraID) { dismiss() }
        .onDisappear { camera.cancelRoomLearning() }
        .confirmationDialog("Zubehördaten entfernen?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Als „Nur Person“ speichern", role: .destructive, action: save)
        }
    }

    @ViewBuilder
    private var header: some View {
        HStack {
            Label(profile == nil ? "Neues Raumprofil" : "Raumprofil bearbeiten", systemImage: "viewfinder")
                .font(.title2.bold())
            Spacer()
            if let cameraName = camera.cameras.first(where: { $0.id == camera.selectedCameraID })?.name {
                Label(cameraName, systemImage: "video").foregroundStyle(.secondary).lineLimit(1)
            }
        }
        HStack(spacing: 20) {
            TextField("Profilname, z. B. Büro · seitlich", text: $name)
                .textFieldStyle(.roundedBorder).accessibilityLabel("Profilname")
            Picker("Erkennung", selection: $accessories) {
                Text("Mit Zubehör").tag(true)
                Text("Nur Person").tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 248)
        }
    }

    private var recognition: some View {
        HStack(spacing: 16) {
            if let progress = rooms.progress {
                Label("Blickwinkel wird erfasst", systemImage: "viewfinder")
                ProgressView(value: progress)
                Button("Erfassung abbrechen") { camera.cancelRoomLearning() }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    if fingerprint != nil {
                        Toggle("Blickwinkel für „Automatisch“ speichern", isOn: $keepFingerprint)
                    } else {
                        Label("Blickwinkel für „Automatisch“", systemImage: "viewfinder")
                    }
                    Text(recognitionHint).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(fingerprint == nil ? "Blickwinkel merken" : "Neu erfassen", systemImage: "camera.viewfinder") {
                    camera.startRoomRecognition()
                }
                .disabled(!camera.isRunning || !camera.backgroundEnabled)
            }
        }
    }

    private var recognitionHint: String {
        if fingerprint != nil {
            return keepFingerprint ? "Wähle im Hauptfenster „Automatisch“ im Menü „Raumprofil“."
                : "Beim Speichern wird das Raummuster entfernt."
        }
        guard camera.isRunning, camera.backgroundEnabled else {
            return "Zum Erfassen starte die Kamera und aktiviere einen Hintergrund."
        }
        return "Optional für die automatische Profilwahl. Halte die Kamera etwa drei Sekunden ruhig."
    }

    private var footer: some View {
        HStack {
            Label(accessories
                  ? "Referenzbild (512 × 288) und gelernte Helligkeitswerte bleiben auf diesem Mac. Das Weiterlernen lässt sich im Profilmenü pausieren."
                  : "Für die Automatik bleibt ein grobes Raummuster ohne erkannte Personen lokal gespeichert. Es wird kein Foto abgelegt.",
                  systemImage: "lock")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Profil speichern") {
                if removesReference { confirmRemoval = true } else { save() }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(learning || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || (accessories && reference == nil))
        }
    }

    private func save() {
        if rooms.save(id: profile?.id, name: name, reference: accessories ? reference : nil,
                      fingerprint: !accessories && keepFingerprint ? fingerprint : nil) { dismiss() }
    }
}
