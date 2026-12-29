import SwiftUI
import UniformTypeIdentifiers

struct BackgroundLibraryView: View {
    @ObservedObject var model: BackgroundLibraryModel
    let camera: CameraModel
    let scenes: CameraSceneModel
    @Environment(\.dismiss) private var dismiss
    @State private var filter: BackgroundFilter
    @State private var selection = Set<UUID>()
    @State private var cameraID: UUID?
    @State private var replacementEnabled = false
    @State private var importing = false
    @State private var editing = false
    @State private var deletion: Deletion?
    @State private var sizes: [UUID: Int64]?
    @State private var exporting: Task<Void, Never>?
    @State private var document: BackgroundPNG?
    @State private var showingExporter = false
    @State private var actionError: String?

    private struct Deletion {
        let ids: Set<UUID>
        let permanent: Bool
        let warning: String
    }

    init(model: BackgroundLibraryModel, camera: CameraModel, scenes: CameraSceneModel,
         initialScope: BackgroundFilter.Scope = .all) {
        self.model = model
        self.camera = camera
        self.scenes = scenes
        _filter = State(initialValue: BackgroundFilter(scope: initialScope))
    }

    var body: some View {
        let results = filter.results(in: model.contents)
        let selected = results.filter { selection.contains($0.id) }
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                BackgroundLibrarySidebar(model: model, scope: $filter.scope)
                Divider()
                VStack(spacing: 0) {
                    toolbar(results)
                    if let error = model.error {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange).textSelection(.enabled).padding(.horizontal)
                    }
                    grid(results)
                }
            }
            Divider()
            actions(selected)
        }
        .frame(width: 900, height: 580)
        .onReceive(camera.$backgroundLibraryID) { cameraID = $0 }
        .onReceive(camera.$backgroundEnabled) { replacementEnabled = $0 }
        .onChange(of: filter.scope) { selection.removeAll() }
        .onChange(of: results.map(\.id)) { selection.formIntersection($1) }
        .sheet(isPresented: $editing) {
            BackgroundMetadataEditor(model: model, camera: camera, entries: selected)
        }
        .task(id: model.contents.images.map(\.id)) {
            sizes = nil
            do {
                let current = try await model.libraryFileSizes()
                if !Task.isCancelled { sizes = current }
            } catch {
                if !Task.isCancelled { sizes = nil; actionError = error.localizedDescription }
            }
        }
        .onDisappear { exporting?.cancel() }
        .confirmationDialog(deletion?.permanent == true ? "Auswahl endgültig löschen?" : "In den Papierkorb verschieben?",
                            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
                            titleVisibility: .visible, presenting: deletion) { request in
            Button(request.permanent ? "Endgültig löschen" : "In den Papierkorb", role: .destructive) {
                if request.permanent { model.purge(request.ids) }
                else { model.edit(request.ids, camera: camera) { $0.isTrashed = true } }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { request in
            let detail = request.permanent
                ? "Die ausgewählten Kopien werden aus BetterCam entfernt. Die Originaldateien bleiben erhalten."
                : "Die ausgewählten Bilder lassen sich aus dem Papierkorb wiederherstellen."
            Text(detail + request.warning)
        }
        .fileExporter(isPresented: $showingExporter, document: document, contentTypes: [.png],
                      defaultFilename: document?.name) { result in
            document = nil
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                actionError = error.localizedDescription
            }
        } onCancellation: {
            document = nil
        }
        .alert("Aktion fehlgeschlagen", isPresented: Binding(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } }
        )) {
            Button("OK") { actionError = nil }
        } message: {
            Text(actionError ?? "")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            do {
                let urls = try result.get()
                filter.query = ""
                if filter.scope.folderID == nil { filter.scope = .all }
                model.importImages(urls, folderID: filter.scope.folderID)
            } catch {
                if (error as? CocoaError)?.code != .userCancelled { model.error = error.localizedDescription }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Label("Mediathek", systemImage: "photo.on.rectangle.angled").font(.title2.bold())
            if let sizes {
                let count = model.contents.images.count
                let size = ByteCountFormatter.string(fromByteCount: sizes.values.reduce(0, +), countStyle: .file)
                Text(count == 1 ? "1 Bild · \(size)" : "\(count) Bilder · \(size)").foregroundStyle(.secondary)
                    .help("Gesamte Mediathek einschließlich Papierkorb")
            }
            Spacer()
            if exporting != nil || model.isLoadingImage { ProgressView().controlSize(.small) }
            Button("Importieren …", systemImage: "square.and.arrow.down") { importing = true }
                .disabled(model.isLoadingImage)
                .help("Bilder in die Mediathek kopieren, ohne den Kamerahintergrund zu wechseln")
            Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    private func toolbar(_ results: [GeneratedBackground]) -> some View {
        HStack(spacing: 12) {
            Text(results.count == 1 ? "1 Bild" : "\(results.count) Bilder").font(.headline)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Name, Ordner oder Tag", text: $filter.query).textFieldStyle(.plain)
                if !filter.query.isEmpty {
                    Button { filter.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Suche löschen")
                }
            }
            .padding(7).frame(width: 226).background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
            Menu {
                Picker("Sortieren", selection: $filter.order) {
                    ForEach(BackgroundFilter.Order.allCases, id: \.self) { Text($0.rawValue) }
                }
            } label: { Label("Sortieren", systemImage: "arrow.up.arrow.down") }
            .fixedSize()
            Button(selection.count == results.count && !results.isEmpty ? "Auswahl aufheben" : "Alle auswählen") {
                selection = selection.count == results.count ? [] : Set(results.map(\.id))
            }
            .disabled(results.isEmpty)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    @ViewBuilder
    private func grid(_ results: [GeneratedBackground]) -> some View {
        if results.isEmpty {
            if !filter.query.isEmpty || filter.scope == .favorites {
                let favorites = filter.query.isEmpty
                ContentUnavailableView {
                    Label(favorites ? "Noch keine Favoriten" : "Keine Treffer",
                          systemImage: favorites ? "star" : "magnifyingglass")
                } description: {
                    Text(favorites ? "Markiere Bilder mit dem Stern, um sie hier zu sammeln."
                                   : "Ändere den Suchbegriff oder zeige alle Bilder an.")
                } actions: {
                    Button("Alle Bilder anzeigen") {
                        filter.scope = .all
                        filter.query = ""
                    }
                }
            } else if filter.scope == .trash {
                ContentUnavailableView("Papierkorb ist leer", systemImage: "trash")
            } else {
                ContentUnavailableView("Keine Bilder", systemImage: "photo.on.rectangle",
                    description: Text("Importiere Bilder oder wähle einen anderen Bereich der Mediathek."))
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 188), spacing: 12)], spacing: 14) {
                    ForEach(results) { entry in
                        tile(entry)
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 14)
            }
            .id(filter.scope)
        }
    }

    private func tile(_ entry: GeneratedBackground) -> some View {
        let status = replacementEnabled ? "Aktiv" : "Gewählt"
        return BackgroundLibraryTile(entry: entry, model: model, cameraStatus: entry.id == cameraID ? status : nil,
                                     bytes: sizes?[entry.id], missing: missing(entry), selection: $selection) {
            model.edit([entry.id], camera: camera) { $0.isFavorite.toggle() }
        }
        .contextMenu {
            if entry.isTrashed {
                Button("Wiederherstellen") { model.edit([entry.id], camera: camera) { $0.isTrashed = false } }
            } else {
                activateButton(entry)
                Button("Bearbeiten …") { selection = [entry.id]; editing = true }
                exportButton(entry)
                trashButton([entry.id])
            }
        }
    }

    private func missing(_ entry: GeneratedBackground) -> Bool {
        sizes != nil && sizes?[entry.id] == nil
    }

    private func activateButton(_ entry: GeneratedBackground) -> some View {
        Button("Als Hintergrund verwenden", systemImage: "video") { model.select(entry, camera: camera) }
            .disabled(model.isLoadingImage || missing(entry))
    }

    private func exportButton(_ entry: GeneratedBackground) -> some View {
        Button("Als PNG …", systemImage: "square.and.arrow.up") { export(entry) }
            .disabled(exporting != nil || missing(entry))
            .help("„\(entry.name)“ als PNG exportieren")
    }

    private func trashButton(_ ids: Set<UUID>) -> some View {
        let inUse = cameraID.map(ids.contains) ?? false
        return Button("In den Papierkorb", systemImage: "trash", role: .destructive) {
            requestDeletion(ids, permanent: false)
        }
        .disabled(inUse || model.isLoadingImage || exporting != nil)
        .help(inUse ? "Wähle zuerst einen anderen Hintergrund." : "In den Papierkorb verschieben")
    }

    /// Confirm irreversible deletions and any change that would break a saved camera scene.
    private func requestDeletion(_ ids: Set<UUID>, permanent: Bool) {
        let warning = scenes.deletionWarning { $0.backgroundID.map(ids.contains) ?? false }
        if permanent || !warning.isEmpty {
            deletion = Deletion(ids: ids, permanent: permanent, warning: warning)
        } else {
            model.edit(ids, camera: camera) { $0.isTrashed = true }
        }
    }

    private func actions(_ selected: [GeneratedBackground]) -> some View {
        HStack(spacing: 10) {
            if selected.isEmpty {
                Label("Wähle ein Bild aus. Mit ⌘-Klick kannst du mehrere auswählen.", systemImage: "cursorarrow.click")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                Text("\(selected.count) ausgewählt").foregroundStyle(.secondary)
                Spacer()
                if filter.scope == .trash {
                    Button("Endgültig löschen …", role: .destructive) { requestDeletion(selection, permanent: true) }
                        .disabled(exporting != nil || model.isLoadingImage)
                    Button("Wiederherstellen", systemImage: "arrow.uturn.backward") {
                        model.edit(selection, camera: camera) { $0.isTrashed = false }
                    }.buttonStyle(.borderedProminent)
                } else {
                    trashButton(selection).labelStyle(.iconOnly)
                    Menu("Verschieben", systemImage: "folder") {
                        Button("Ohne Ordner") { model.edit(selection, camera: camera) { $0.folderID = nil } }
                        Divider()
                        ForEach(model.contents.folders) { folder in
                            Button(folder.name) { model.edit(selection, camera: camera) { $0.folderID = folder.id } }
                        }
                    }.fixedSize()
                    Button(selected.count == 1 ? "Bearbeiten …" : "Tags hinzufügen …", systemImage: "tag") { editing = true }
                    if selected.count == 1, let entry = selected.first {
                        exportButton(entry)
                        activateButton(entry)
                            .buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
                    } else {
                        let favorite = !selected.allSatisfy(\.isFavorite)
                        Button(favorite ? "Zu Favoriten" : "Aus Favoriten entfernen", systemImage: "star") {
                            model.edit(selection, camera: camera) { $0.isFavorite = favorite }
                        }
                    }
                }
            }
        }
        .frame(height: 56).padding(.horizontal, 18)
    }

    private func export(_ entry: GeneratedBackground) {
        exporting = Task {
            defer { exporting = nil }
            do {
                let data = try await model.exportPNG(entry)
                try Task.checkCancellation()
                document = BackgroundPNG(name: entry.exportName, data: data)
                showingExporter = true
            } catch {
                if !Task.isCancelled { actionError = error.localizedDescription }
            }
        }
    }
}

private struct BackgroundPNG: FileDocument {
    static let readableContentTypes = [UTType.png]
    let name: String
    let data: Data

    init(name: String, data: Data) {
        self.name = name
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.init(name: configuration.file.preferredFilename ?? "Hintergrund", data: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
