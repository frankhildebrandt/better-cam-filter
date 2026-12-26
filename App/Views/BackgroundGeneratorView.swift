import SwiftUI

struct BackgroundGeneratorView: View {
    @ObservedObject var model: BackgroundModel
    let camera: CameraModel
    let scenes: CameraSceneModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settingsCategory") private var settingsCategory = SettingsCategory.camera.rawValue
    @State private var showingLibrary = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Hintergrund erzeugen", systemImage: "sparkles").font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let image = model.generatedImage {
                        Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if !model.hasUnsavedImage { requestForm }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(3)
            }
            .scrollBounceBehavior(.basedOnSize)
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange).textSelection(.enabled)
                    .lineLimit(4).help(error)
            } else if model.invalidAddress {
                Label("Prüfe die lokale Server-Adresse unter „Profile verwalten“.", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            } else if model.isCheckingConnection {
                Text("Die Codex-Verbindung wird gerade geprüft.").font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            if model.hasUnsavedImage {
                recoveryControls
            } else {
                generationControls
            }
        }
        .padding(24)
        .frame(width: 640).frame(minHeight: 480, idealHeight: 550, maxHeight: 720)
        .sheet(isPresented: $showingLibrary) {
            BackgroundLibraryView(model: model, camera: camera, scenes: scenes)
        }
    }

    @ViewBuilder private var requestForm: some View {
        HStack {
            Picker("Profil", selection: $model.selectedProfileID) {
                Text("Profil auswählen").tag(UUID?.none)
                ForEach(model.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
            Button("Profile verwalten …", systemImage: "gearshape") {
                settingsCategory = SettingsCategory.backgrounds.rawValue
                openSettings()
            }
        }
        .disabled(model.isGenerating)
        if let profile = model.selectedProfile {
            VStack(alignment: .leading, spacing: 6) {
                if !profile.prePrompt.isEmpty {
                    Text(profile.prePrompt).lineLimit(3).textSelection(.enabled)
                }
                Label(profile.assets.count == 1 ? "1 Referenzbild" : "\(profile.assets.count) Referenzbilder",
                      systemImage: "photo.on.rectangle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        } else {
            Text("Lege unter „Profile verwalten“ ein Profil mit deinen Vorgaben und optionalen Referenzbildern an.")
                .font(.callout).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("Zusätzlicher Kontext").font(.headline)
            TextField("Zum Beispiel: Abendlicht, Blick auf Berlin, dezente Pflanzen …", text: $model.context, axis: .vertical)
                .lineLimit(4...7).textFieldStyle(.roundedBorder)
                .disabled(model.isGenerating || model.selectedProfile == nil)
            Text("Optional. Die festen Vorgaben und Referenzbilder gelten für jede Generierung.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Text("Codex überträgt den Profilnamen, deine Vorgaben, den Kontext und die Referenzbilder an OpenAI. Kamerabilder bleiben auf dem Mac.")
            .font(.caption).foregroundStyle(.secondary)
        if let profile = model.selectedProfile {
            BackgroundRequestPreview(profile: profile, model: model).id(profile.id)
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
        if !model.status.isEmpty {
            HStack {
                if model.isGenerating { ProgressView().controlSize(.small) }
                Text(model.status).font(.callout).foregroundStyle(.secondary)
            }
        }
        HStack {
            Button("Mediathek öffnen …", systemImage: "photo.on.rectangle.angled") { showingLibrary = true }
            Spacer()
            if model.isGenerating {
                Button("Abbrechen") { Task { await model.cancel() } }
            } else {
                Button("Hintergrund erzeugen", systemImage: "sparkles") { model.generate(camera: camera) }
                    .buttonStyle(.borderedProminent).disabled(!model.canGenerate)
            }
        }
    }
}

private struct BackgroundRequestPreview: View {
    let profile: BackgroundProfile
    @ObservedObject var model: BackgroundModel
    @State private var references = BackgroundReferences()
    @State private var error: String?

    var body: some View {
        DisclosureGroup("Anfrage und Referenzbilder ansehen") {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: profile.prompt(context: model.context))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else if !references.files.isEmpty {
                    Divider()
                    let size = Double(references.byteCount) / 1_048_576
                    Text("\(size, format: .number.precision(.fractionLength(1))) MiB von 45 MiB")
                        .foregroundStyle(.secondary)
                    ForEach(Array(zip(profile.assets, references.files)), id: \.0.id) { asset, file in
                        HStack(spacing: 10) {
                            BackgroundThumbnail(url: file.url, height: 45, contentMode: .fit).frame(width: 80)
                            Text(asset.name).lineLimit(2)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.callout).padding(.top, 6)
            .onChange(of: profile, initial: true) { _, profile in
                do {
                    references = try model.references(for: profile)
                    error = nil
                } catch { self.error = error.localizedDescription }
            }
        }
    }
}

struct BackgroundProfileEditor: View {
    @State var profile: BackgroundProfile
    @ObservedObject var model: BackgroundModel
    @Environment(\.dismiss) private var dismiss
    @State private var imports: [BackgroundAssetImport] = []
    @State private var choosingAssets = false
    @State private var importing: Task<Void, Never>?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Hintergrundprofil").font(.title2.bold())
            TextField("Profilname", text: $profile.name).textFieldStyle(.roundedBorder)
            Text("Pre-Prompt").font(.headline)
            Text("Diese Vorgaben gelten für jeden Hintergrund aus diesem Profil.")
                .font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $profile.prePrompt).font(.body).padding(6)
                .frame(height: 140).background(.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            HStack {
                Text("Feste Referenzbilder").font(.headline)
                Spacer()
                if importing != nil { ProgressView().controlSize(.small) }
                Button("Bilder hinzufügen …", systemImage: "plus") { choosingAssets = true }
                    .disabled(importing != nil)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profile.assets) { asset in
                        assetRow(asset.name) { profile.assets.removeAll { $0.id == asset.id } }
                    }
                    ForEach(imports) { item in
                        assetRow(item.name) { imports.removeAll { $0.id == item.id } }
                    }
                    if profile.assets.isEmpty && imports.isEmpty {
                        Text("Optional: Logos, Stilvorlagen oder andere Referenzbilder.").foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 110)
            Text("Zusammen höchstens 45 MiB nach der Umwandlung in PNG.")
                .font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).font(.callout).foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Profil speichern") {
                    do { try model.save(profile, imports: imports); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!profile.isValid || importing != nil || model.isGenerating)
            }
        }
        .padding(24).frame(width: 560)
        .fileImporter(isPresented: $choosingAssets, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            importing = Task {
                defer { importing = nil }
                do {
                    let existing = try model.references(for: profile, pending: imports)
                    let images = try await BackgroundImages.shared.references(result.get(), addingTo: existing)
                    try Task.checkCancellation()
                    imports.append(contentsOf: images)
                    error = nil
                } catch {
                    if !Task.isCancelled && (error as? CocoaError)?.code != .userCancelled { self.error = error.localizedDescription }
                }
            }
        }
        .onDisappear { importing?.cancel() }
    }

    private func assetRow(_ name: String, remove: @escaping () -> Void) -> some View {
        HStack {
            Label(name, systemImage: "photo").lineLimit(1)
            Spacer()
            Button(action: remove) { Image(systemName: "minus.circle") }.buttonStyle(.plain).help("Bild entfernen")
        }
    }
}
