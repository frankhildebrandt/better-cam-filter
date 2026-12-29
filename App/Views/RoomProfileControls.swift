import SwiftUI

struct RoomProfileControls: View {
    @ObservedObject var camera: CameraModel
    @ObservedObject var rooms: RoomProfileModel
    @State private var editing: Draft?
    @State private var deleting: RoomProfile?
    @State private var resetting: RoomProfile?

    private struct Draft: Identifiable {
        let id = UUID()
        let profile: RoomProfile?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Raumprofil").font(.headline)
                Spacer()
                Button("Lernmodus …", systemImage: "viewfinder") { edit(nil) }
                    .controlSize(.small).help("Ein neues Raumprofil für diese Kamera erstellen")
            }
            Menu {
                Button {
                    rooms.recognizeAutomatically()
                } label: {
                    Label("Automatisch", systemImage: rooms.automatic ? "checkmark" : "viewfinder")
                }
                .disabled(!rooms.canRecognize)
                Button {
                    rooms.select(nil)
                } label: {
                    Label("Ohne Profil", systemImage: !rooms.automatic && rooms.selected == nil ? "checkmark" : "slider.horizontal.3")
                }
                ForEach(rooms.profiles) { profile in
                    Button {
                        rooms.select(profile.id)
                    } label: {
                        Label(profile.name, systemImage: !rooms.automatic && profile.id == rooms.selected?.id ? "checkmark" : icon(profile))
                    }
                }
                if let profile = rooms.selected, profile.reference != nil {
                    Section("Lernen für „\(profile.name)“") {
                        Toggle("Im Betrieb weiterlernen", isOn: Binding(
                            get: { profile.learningEnabled },
                            set: { rooms.setLearningEnabled($0, for: profile.id) }
                        ))
                        Button("Lernfortschritt zurücksetzen …", systemImage: "arrow.counterclockwise") {
                            resetting = profile
                        }
                    }
                }
                Divider()
                Button("Neues Profil …", systemImage: "plus") { edit(nil) }
                if let selected = rooms.selected {
                    Button("Bearbeiten oder neu lernen …", systemImage: "pencil") { edit(selected) }
                    Button("Profil löschen …", systemImage: "trash", role: .destructive) { deleting = selected }
                }
            } label: {
                Label(menuTitle, systemImage: rooms.automatic ? "viewfinder" : icon(rooms.selected))
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityLabel("Raumprofil").accessibilityValue(menuTitle)
            if let error = rooms.loadError ?? rooms.error, editing == nil {
                Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            } else if rooms.automatic {
                Label(automaticStatus, systemImage: rooms.selected == nil ? "viewfinder" : "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel(automaticStatus)
            } else if let selected = rooms.selected {
                Text(profileHint(selected))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(rooms.cameraID.isEmpty || rooms.loadError != nil)
        .sheet(item: $editing) { draft in
            RoomProfileEditor(camera: camera, rooms: rooms, profile: draft.profile)
        }
        .alert("Lernfortschritt zurücksetzen?",
               isPresented: Binding(get: { resetting != nil }, set: { if !$0 { resetting = nil } }),
               presenting: resetting) { profile in
            Button("Abbrechen", role: .cancel) {}
            Button("Zurücksetzen", role: .destructive) { rooms.resetAdaptation(for: profile.id) }
        } message: { profile in
            Text("Für „\(profile.name)“ werden die im Betrieb gelernten Anpassungen entfernt. Das Referenzbild bleibt erhalten.")
        }
        .alert("Raumprofil löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { profile in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) { rooms.remove(profile.id) }
        } message: { profile in
            Text("„\(profile.name)“ und die zugehörigen Lerndaten werden gelöscht.")
        }
    }

    private var menuTitle: String {
        rooms.automatic ? "Automatisch" : rooms.selected?.name ?? "Ohne Profil"
    }

    private var automaticStatus: String {
        guard camera.isRunning, camera.backgroundEnabled else { return "Wartet auf Kamera und Hintergrund" }
        switch rooms.detection {
        case .searching: return "Raum wird erkannt …"
        case .unknown: return "Kein Treffer · Nur Person"
        case .ambiguous: return "Mehrdeutig · Nur Person"
        case .matched: return rooms.selected.map(profileHint) ?? "Raum wird erkannt …"
        }
    }

    private func profileHint(_ profile: RoomProfile) -> String {
        if profile.reference != nil, camera.isRunning, camera.backgroundEnabled {
            let title = rooms.automatic ? profile.name : "Bewegliches Zubehör"
            switch profile.learningEnabled ? rooms.learningStatus : .paused {
            case .waiting: return "\(title) · Lernbereit"
            case .learning: return "\(title) · Lernt weiter"
            case .paused: return "\(title) · Lernen pausiert"
            }
        }
        if rooms.automatic { return profile.name }
        if profile.needsReference { return "Profil bearbeiten und ein Bild des leeren Raums hinzufügen." }
        if profile.reference != nil {
            return profile.canRecognize ? "Vision · Bewegliches Zubehör" : "Bewegliches Zubehör · Manuelle Auswahl"
        }
        return profile.canRecognize ? "Vision · Nur Person" : "Für die Automatik im Profil „Blickwinkel merken“ wählen."
    }

    private func icon(_ profile: RoomProfile?) -> String {
        guard let profile else { return "slider.horizontal.3" }
        return profile.reference == nil && !profile.needsReference ? "person" : "person.crop.rectangle"
    }

    private func edit(_ profile: RoomProfile?) {
        camera.isEditingKeepMask = false
        camera.cancelRoomLearning()
        editing = Draft(profile: profile)
    }
}

struct RoomProfileNotice: View {
    @ObservedObject var rooms: RoomProfileModel

    var body: some View {
        if rooms.automatic || rooms.selected != nil {
            Section("Raumprofil aktiv") {
                Label("Die Raumprofile verwenden die Personenerkennung von Apple Vision mit zeitlicher Stabilisierung.",
                      systemImage: "viewfinder")
                Text("Die Einstellungen für das Modell und seine Maske bleiben gespeichert. Wähle im Hauptfenster „Ohne Profil“, um sie wieder zu verwenden.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Ohne Profil fortfahren") { rooms.select(nil) }
            }
        }
    }
}
