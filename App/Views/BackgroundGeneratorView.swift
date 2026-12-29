import SwiftUI

struct BackgroundGeneratorView: View {
    @ObservedObject var model: BackgroundModel
    let camera: CameraModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settingsCategory") private var settingsCategory = SettingsCategory.camera.rawValue
    @AppStorage("activateGeneratedBackground") private var activate = true
    @State private var showingLibrary = false
    @State private var showingPrompt = false

    private var context: String { model.design.context(notes: model.context) }
    private var canGenerate: Bool { model.design.canGenerate(notes: model.context, profile: model.selectedProfile) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Hintergrund erzeugen", systemImage: "sparkles").font(.title2.bold())
                Spacer()
                Button("Mediathek öffnen …", systemImage: "photo.on.rectangle.angled") { showingLibrary = true }
                Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(20)
            Divider()
            ScrollView {
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        profilePicker
                        scenePicker
                        TextField("Beschreibe dein Motiv oder ergänze eine Idee …", text: $model.context, axis: .vertical)
                            .lineLimit(4...7).textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Bildbeschreibung")
                        HStack(spacing: 16) {
                            Picker("Stil", selection: $model.design.style) {
                                ForEach(BackgroundDesign.Style.allCases, id: \.self) { Text($0.rawValue) }
                            }
                            Picker("Licht", selection: $model.design.light) {
                                ForEach(BackgroundDesign.Light.allCases, id: \.self) { Text($0.rawValue) }
                            }
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 16) {
                        BackgroundCompositionView(position: $model.design.position, result: model.generatedImage)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Name in der Mediathek").font(.headline)
                            TextField("Optional", text: $model.design.name).textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Name in der Mediathek")
                        }
                        Toggle("Nach dem Erzeugen aktivieren", isOn: $activate)
                    }
                    .frame(width: 260)
                }
                .padding(24)
                .disabled(model.isGenerating)
            }
            Divider()
            footer
        }
        .frame(width: 760, height: 580)
        .sheet(isPresented: $showingLibrary) {
            BackgroundLibraryView(model: model.library, camera: camera)
        }
    }

    private var profilePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Profil", selection: $model.selectedProfileID) {
                    Text("Ohne Profil").tag(UUID?.none)
                    ForEach(model.profiles) { Text($0.name).tag(Optional($0.id)) }
                }
                Button("Profile verwalten …", systemImage: "gearshape") {
                    settingsCategory = SettingsCategory.backgrounds.rawValue
                    openSettings()
                }
            }
            if let profile = model.selectedProfile {
                if !profile.prePrompt.isEmpty {
                    Text(profile.prePrompt).lineLimit(2).textSelection(.enabled)
                }
                Label("Referenzbilder im Profil: \(profile.assets.count)", systemImage: "photo.on.rectangle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var scenePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Szenenideen").font(.headline)
            HStack {
                ForEach(BackgroundDesign.Scene.allCases, id: \.self) { scene in
                    Toggle(isOn: Binding(
                        get: { model.design.scene == scene },
                        set: { model.design.scene = $0 ? scene : nil }
                    )) {
                        VStack(spacing: 6) {
                            Image(systemName: scene.symbol).font(.title2).frame(height: 22)
                            Text(scene.rawValue).font(.callout)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .toggleStyle(.button).help(scene.description)
                }
            }
            if let scene = model.design.scene {
                Text(scene.description).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Beim Erzeugen gehen Bildbeschreibung und Profilbilder über Codex an OpenAI. Dein Kamerabild bleibt lokal.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Anfrage prüfen …") { showingPrompt = true }
                    .popover(isPresented: $showingPrompt) { prompt }
            }
            HStack {
                if model.isGenerating { ProgressView().controlSize(.small) }
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).textSelection(.enabled)
                } else {
                    Text(canGenerate || model.isGenerating ? model.status : "Wähle eine Idee oder beschreibe dein Motiv.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.isGenerating {
                    Button("Abbrechen") { Task { await model.cancel() } }
                } else {
                    Button("Hintergrund erzeugen", systemImage: "sparkles") {
                        model.generate(camera: camera, context: context, name: model.design.name, activate: activate)
                    }
                    .buttonStyle(.borderedProminent).disabled(!canGenerate)
                }
            }
        }
        .padding(20)
    }

    private var prompt: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bildbeschreibung").font(.headline)
                Text((model.selectedProfile ?? BackgroundProfile()).prompt(context: context))
                if let profile = model.selectedProfile, !profile.assets.isEmpty {
                    Text("Referenzbilder").font(.headline)
                    ForEach(profile.assets) { asset in Label(asset.name, systemImage: "photo") }
                }
            }
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(18)
        }
        .frame(width: 420, height: 320)
    }
}

private extension BackgroundDesign.Scene {
    var symbol: String {
        switch self {
        case .atelier: "paintpalette"
        case .alps: "mountain.2"
        case .library: "books.vertical"
        case .orbit: "moon.stars"
        }
    }
}
