import SwiftUI
import UniformTypeIdentifiers

struct BackgroundLibraryView: View {
    @ObservedObject var model: BackgroundModel
    // Observe the two selection fields below. Preview frames must not refilter the library.
    let camera: CameraModel
    let scenes: CameraSceneModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: UUID?
    @State private var replacementEnabled = false
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var sizes: [UUID: Int64]?
    @State private var deleting: GeneratedBackground?
    @State private var exporting: Task<Void, Never>?
    @State private var document: BackgroundPNG?
    @State private var showingExporter = false
    @State private var actionError: String?

    private var results: [GeneratedBackground] {
        model.library.filter { $0.matches(search, favoritesOnly: favoritesOnly) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Mediathek", systemImage: "photo.on.rectangle.angled").font(.title2.bold())
                if let sizes {
                    let count = model.library.count
                    let size = ByteCountFormatter.string(fromByteCount: sizes.values.reduce(0, +), countStyle: .file)
                    Text(count == 1 ? "1 Bild · \(size)" : "\(count) Bilder · \(size)")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if exporting != nil || model.isLoadingImage { ProgressView().controlSize(.small) }
                Button("Fertig") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let error = model.libraryError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange).textSelection(.enabled)
            }
            if model.library.isEmpty {
                ContentUnavailableView("Noch keine Bilder", systemImage: "photo.on.rectangle", description:
                    Text("Importierte und erzeugte Hintergründe werden hier gespeichert und bleiben nach einem Neustart verfügbar."))
            } else {
                filters
                let visible = results
                if visible.isEmpty {
                    ContentUnavailableView {
                        Label(favoritesOnly && search.isEmpty ? "Noch keine Favoriten" : "Keine Treffer",
                              systemImage: favoritesOnly ? "star" : "magnifyingglass")
                    } description: {
                        Text(favoritesOnly && search.isEmpty ? "Markiere Bilder mit dem Stern, um sie hier zu sammeln."
                                                            : "Ändere den Suchbegriff oder zeige alle Bilder an.")
                    } actions: {
                        Button("Alle Bilder anzeigen") { favoritesOnly = false; search = "" }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 196), spacing: 16)], spacing: 16) {
                            ForEach(visible) { entry in libraryItem(entry) }
                        }.padding(4)
                    }
                }
                Text("Ein Klick aufs Bild aktiviert es. Zum Löschen des ausgewählten Bildes wähle zuerst ein anderes aus.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(24).frame(width: 756, height: 620)
        .onReceive(camera.$backgroundLibraryID) { selectedID = $0 }
        .onReceive(camera.$backgroundEnabled) { replacementEnabled = $0 }
        .task(id: model.library.map(\.id)) {
            sizes = nil
            do {
                let current = try await model.libraryFileSizes()
                if !Task.isCancelled { sizes = current }
            } catch {
                if !Task.isCancelled { sizes = nil; actionError = error.localizedDescription }
            }
        }
        .onDisappear { exporting?.cancel() }
        .confirmationDialog("„\(deleting?.name ?? "")“ aus der Mediathek löschen?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { entry in
            Button("Bild löschen", role: .destructive) { model.deleteBackground(entry, camera: camera) }
            Button("Abbrechen", role: .cancel) {}
        } message: { entry in
            let warning = scenes.deletionWarning { $0.backgroundID == entry.id }
            Text("Das Bild vom \(entry.createdAt.formatted(date: .abbreviated, time: .standard)) wird dauerhaft entfernt. Importierte Originale bleiben erhalten.\(warning)")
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
    }

    private var filters: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Nach Namen suchen", text: $search)
                    .textFieldStyle(.plain)
                if !search.isEmpty {
                    Button("Suche löschen", systemImage: "xmark.circle.fill") { search = "" }
                        .buttonStyle(.plain).labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .padding(7).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Picker("Bilder anzeigen", selection: $favoritesOnly) {
                Text("Alle").tag(false)
                Text("Favoriten").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 190)
        }
    }

    private func libraryItem(_ entry: GeneratedBackground) -> some View {
        let selected = selectedID == entry.id
        let isActive = selected && replacementEnabled
        let missing = sizes != nil && sizes?[entry.id] == nil
        let favoriteTitle = entry.isFavorite ? "Aus Favoriten entfernen" : "Zu Favoriten hinzufügen"
        return VStack(alignment: .leading, spacing: 8) {
            Button { Task { await model.select(entry, camera: camera) } } label: {
                VStack(alignment: .leading, spacing: 6) {
                    BackgroundThumbnail(url: model.imageURL(entry), validate: { try model.validatedImageURL(entry) })
                        .overlay(alignment: .bottomTrailing) {
                            if selected {
                                Label(isActive ? "Aktiv" : "Ausgewählt", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold)).padding(6)
                                    .background(.regularMaterial, in: Capsule()).padding(6)
                            }
                        }
                    Text(entry.name).font(.callout.weight(.medium)).lineLimit(1)
                    HStack {
                        Text(entry.createdAt, format: .dateTime.day().month().year().hour().minute())
                        Spacer(minLength: 2)
                        if let bytes = sizes?[entry.id] {
                            Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                        } else if missing {
                            Text("Fehlt").foregroundStyle(.orange)
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(model.isLoadingImage || missing)
            .help("„\(entry.name)“ als Hintergrund verwenden")
            .accessibilityValue(isActive ? "Aktiver Hintergrund" : selected ? "Ausgewählt" : "")
            HStack(spacing: 8) {
                Button(favoriteTitle, systemImage: entry.isFavorite ? "star.fill" : "star") {
                    model.toggleFavorite(entry)
                }
                .labelStyle(.iconOnly).help(favoriteTitle)
                .foregroundStyle(entry.isFavorite ? Color.orange : Color.secondary)
                Spacer()
                Button("Als PNG …", systemImage: "square.and.arrow.up") { export(entry) }
                    .disabled(exporting != nil || missing)
                    .accessibilityLabel("„\(entry.name)“ als PNG exportieren")
                    .help("„\(entry.name)“ als PNG exportieren")
                Button("Bild löschen …", systemImage: "trash", role: .destructive) { deleting = entry }
                    .labelStyle(.iconOnly).disabled(selected || model.isLoadingImage || exporting != nil)
                    .help(selected ? "Wähle zuerst ein anderes Bild." : "„\(entry.name)“ aus der Mediathek löschen")
            }
            .controlSize(.small)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isActive ? Color.accentColor : .clear, lineWidth: 2))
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

struct BackgroundThumbnail: View {
    let url: URL
    var height: CGFloat = 112
    var contentMode: ContentMode = .fill
    var validate: (() throws -> URL)?
    @State private var image: NSImage?

    var body: some View {
        Color.black.opacity(0.12)
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: contentMode)
                } else {
                    Image(systemName: "photo").font(.title2).foregroundStyle(.secondary)
                }
            }
            .frame(height: height).clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: url) {
                image = nil
                guard let thumbnail = try? await BackgroundImages.shared.read(validate?() ?? url, maxDimension: 512),
                      !Task.isCancelled else { return }
                image = NSImage(cgImage: thumbnail, size: .zero)
            }
    }
}
