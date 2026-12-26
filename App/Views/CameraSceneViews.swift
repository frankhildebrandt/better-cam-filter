import SwiftUI

struct SceneCommands: Commands {
    @ObservedObject var model: CameraSceneModel

    var body: some Commands {
        CommandMenu("Szenen") {
            if model.scenes.isEmpty {
                Text("Im Hauptfenster eine Szene speichern")
            } else {
                SceneMenuItems(model: model, shortcuts: true)
            }
        }
    }
}

struct SceneMenuItems: View {
    @ObservedObject var model: CameraSceneModel
    var shortcuts = false

    var body: some View {
        ForEach(Array(model.scenes.enumerated()), id: \.element.id) { index, scene in
            let action = Button(scene.name) { Task { await model.activate(scene.id) } }
                .disabled(model.isSwitching)
            if shortcuts && index < 9 {
                action.keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.option, .command])
            } else {
                action
            }
        }
    }
}

struct CameraSceneControls: View {
    @ObservedObject var model: CameraSceneModel
    @State private var managing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.scenes.isEmpty {
                Menu {
                    SceneMenuItems(model: model)
                } label: {
                    Label(model.isSwitching ? "Szene wird geladen …" : "Szene wechseln",
                          systemImage: "square.stack.3d.up")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .disabled(model.isSwitching)
                if let recent = model.lastApplied {
                    Text("Zuletzt geladen · \(recent.name)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Button(model.scenes.isEmpty ? "Als Szene speichern …" : "Szenen verwalten …",
                   systemImage: model.scenes.isEmpty ? "plus.square.on.square" : "slider.horizontal.3") {
                managing = true
            }
            .buttonStyle(.plain)
            .disabled(model.isSwitching)
            if let message = model.error {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
        }
        .sheet(isPresented: $managing) {
            SceneManager(model: model)
        }
    }
}

private struct SceneManager: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: CameraSceneModel
    @State private var name = ""
    @State private var renaming: CameraScene?
    @State private var replacing: CameraScene?
    @State private var deleting: CameraScene?
    @FocusState private var enteringName: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Szenen").font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Speichert Kamera, Ausgabeformat, Hintergrund, Erkennung, Schutzmarkierungen und Gesten. Privatsphäre und Energiesparen gelten für alle Szenen.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            HStack {
                TextField("Szenenname", text: $name)
                    .focused($enteringName)
                    .onSubmit(save)
                if renaming != nil { Button("Abbrechen") { resetEntry() } }
                Button(renaming == nil ? "Aktuell speichern" : "Umbenennen", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let message = model.error {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange).textSelection(.enabled)
            }
            if model.scenes.isEmpty {
                ContentUnavailableView("Noch keine Szenen", systemImage: "square.stack.3d.up",
                                       description: Text("Gib der aktuellen Kameraeinstellung oben einen Namen."))
            } else {
                List {
                    ForEach(Array(model.scenes.enumerated()), id: \.element.id) { index, scene in
                        sceneRow(scene, index: index)
                    }
                }
                .listStyle(.bordered)
            }
            Text("In BetterCam wechseln ⌥⌘1 bis ⌥⌘9 zu den ersten neun Szenen. Über das Menü jeder Szene kannst du die Reihenfolge ändern.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .disabled(model.isSwitching)
        .padding(22)
        .frame(width: 610, height: 480)
        .onAppear { enteringName = true }
        .alert("Szene aktualisieren?", isPresented: .init(get: { replacing != nil }, set: { if !$0 { replacing = nil } }),
               presenting: replacing) { scene in
            Button("Abbrechen", role: .cancel) {}
            Button("Ersetzen") { model.save(name: scene.name, replacing: scene.id) }
        } message: { scene in
            Text("Die aktuellen Einstellungen ersetzen die bisherige Szene „\(scene.name)“.")
        }
        .alert("Szene löschen?", isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { scene in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                if renaming?.id == scene.id { resetEntry() }
                model.remove(scene.id)
            }
        } message: { scene in
            Text("„\(scene.name)“ wird entfernt. Bilder und Modelle bleiben erhalten.")
        }
    }

    private func sceneRow(_ scene: CameraScene, index: Int) -> some View {
        HStack(spacing: 12) {
            Text(index < 9 ? "⌥⌘\(index + 1)" : "–")
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(scene.name).fontWeight(.semibold).lineLimit(1)
                Text(scene.summary).lineLimit(1).help(scene.summary)
                Text("\(scene.output.summary) · Gesten \(scene.gestures.enabled ? "an" : "aus") · \(scene.keepStrokes.count) Markierungen")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.switchingID == scene.id {
                ProgressView().controlSize(.small)
            } else {
                Button("Laden") {
                    Task {
                        await model.activate(scene.id)
                        if model.error == nil { dismiss() }
                    }
                }
                .accessibilityLabel("„\(scene.name)“ laden")
            }
            Menu {
                Button("Umbenennen …") {
                    renaming = scene
                    name = scene.name
                    enteringName = true
                }
                Button("Mit aktueller Einstellung ersetzen …") { replacing = scene }
                Divider()
                Button("Nach oben") { model.move(scene.id, by: -1) }.disabled(index == 0)
                Button("Nach unten") { model.move(scene.id, by: 1) }.disabled(index + 1 == model.scenes.count)
                Divider()
                Button("Löschen …", role: .destructive) { deleting = scene }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Aktionen für „\(scene.name)“")
        }
        .padding(.vertical, 5)
    }

    private func save() {
        let saved = if let renaming { model.rename(renaming.id, to: name) } else { model.save(name: name) }
        if saved { resetEntry() }
    }

    private func resetEntry() {
        renaming = nil
        name = ""
    }
}
