import SwiftUI

struct BackgroundGeneratorView: View {
    @ObservedObject var model: BackgroundModel
    let camera: CameraModel
    let scenes: CameraSceneModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settingsCategory") private var settingsCategory = SettingsCategory.camera.rawValue
    @AppStorage("activateGeneratedBackground") private var activate = true
    @State private var showingLibrary = false
    @State private var showingPrompt = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(model.hasUnsavedImage ? "Ungespeichertes Bild" : "Hintergrund erzeugen",
                      systemImage: model.hasUnsavedImage ? "photo" : "sparkles").font(.title2.bold())
                Spacer()
                Button("Mediathek öffnen …", systemImage: "photo.on.rectangle.angled") { showingLibrary = true }
                Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(20)
            Divider()
            ScrollView {
                if model.hasUnsavedImage, let image = model.generatedImage {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 310)
                        .clipShape(RoundedRectangle(cornerRadius: 8)).padding(20)
                } else {
                    requestForm.padding(24).disabled(model.isGenerating)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).textSelection(.enabled).lineLimit(4).help(error)
                }
                if model.hasUnsavedImage {
                    recoveryControls
                } else {
                    generationControls
                }
            }
            .padding(20)
        }
        .frame(width: 760, height: 600)
        .sheet(isPresented: $showingLibrary) {
            BackgroundLibraryView(model: model.library, camera: camera, scenes: scenes,
                                  initialScope: model.library.quickScope ?? .all)
        }
    }

    private var requestForm: some View {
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

    @ViewBuilder private var recoveryControls: some View {
        Text("Das Bild bleibt bis zum Beenden von BetterCam verfügbar. Du kannst es ohne neue Generierung speichern.")
            .font(.callout)
        HStack {
            Button("Bild verwerfen", role: .destructive) { model.discardUnsavedImage() }
            Button(copied ? "Bild kopiert" : "Bild kopieren", systemImage: "doc.on.doc") {
                guard let image = model.generatedImage else { return }
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.writeObjects([image])
            }
            .onDisappear { copied = false }
            Spacer()
            Button("Erneut speichern") { model.retrySave() }.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var generationControls: some View {
        HStack {
            Text("Beim Erzeugen gehen Profilname, Vorgaben, Bildbeschreibung und Referenzbilder über Codex an OpenAI. Kamerabilder bleiben lokal.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Anfrage prüfen …") { showingPrompt = true }
                .popover(isPresented: $showingPrompt) { BackgroundRequestPreview(model: model) }
        }
        HStack {
            if model.isGenerating { ProgressView().controlSize(.small) }
            if model.invalidAddress {
                Label("Prüfe die lokale Server-Adresse unter „Profile verwalten“.", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            } else if model.isCheckingConnection {
                Text("Die Codex-Verbindung wird gerade geprüft.").font(.callout).foregroundStyle(.secondary)
            } else if model.error == nil {
                Text(model.canGenerate || model.isGenerating ? model.status : "Wähle eine Idee oder beschreibe dein Motiv.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isGenerating {
                Button("Abbrechen") { Task { await model.cancel() } }
            } else {
                Button("Hintergrund erzeugen", systemImage: "sparkles") {
                    model.generate(camera: camera, activate: activate)
                }
                .buttonStyle(.borderedProminent).disabled(!model.canGenerate)
            }
        }
    }
}

private struct BackgroundRequestPreview: View {
    @ObservedObject var model: BackgroundModel
    @State private var references = BackgroundReferences()
    @State private var error: String?

    var body: some View {
        let profile = model.selectedProfile ?? BackgroundProfile()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bildbeschreibung").font(.headline)
                Text(verbatim: profile.prompt(context: model.design.context(notes: model.context)))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else if !references.files.isEmpty {
                    Divider()
                    let size = Double(references.byteCount) / 1_048_576
                    Text("Referenzbilder · \(size, format: .number.precision(.fractionLength(1))) MiB von 45 MiB")
                        .foregroundStyle(.secondary)
                    ForEach(Array(zip(profile.assets, references.files)), id: \.0.id) { asset, file in
                        HStack(spacing: 10) {
                            BackgroundThumbnail(url: file.url, height: 45, contentMode: .fit)
                            Text(asset.name).lineLimit(2)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
            .onChange(of: model.selectedProfile, initial: true) { _, selected in
                do {
                    references = try selected.map { try model.references(for: $0) } ?? BackgroundReferences()
                    error = nil
                } catch { self.error = error.localizedDescription }
            }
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
