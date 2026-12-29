import Combine
import SwiftUI

struct BackgroundLibraryView: View {
    @ObservedObject var model: BackgroundLibraryModel
    let camera: CameraModel
    @Environment(\.dismiss) private var dismiss
    @State private var filter: BackgroundFilter
    @State private var selection = Set<UUID>()
    @State private var activeID: UUID?
    @State private var importing = false
    @State private var editing = false
    @State private var confirmingDeletion = false

    init(model: BackgroundLibraryModel, camera: CameraModel, initialScope: BackgroundFilter.Scope = .all) {
        self.model = model
        self.camera = camera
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
        .onReceive(camera.$backgroundLibraryID.combineLatest(camera.$backgroundEnabled)) { id, enabled in
            activeID = enabled ? id : nil
        }
        .onChange(of: filter.scope) { selection.removeAll() }
        .onChange(of: results.map(\.id)) { selection.formIntersection($1) }
        .sheet(isPresented: $editing) {
            BackgroundMetadataEditor(model: model, camera: camera, entries: selected)
        }
        .alert("Auswahl endgültig löschen?", isPresented: $confirmingDeletion) {
            Button("Abbrechen", role: .cancel) {}
            Button("Endgültig löschen", role: .destructive) { model.purge(selection) }
        } message: {
            Text("Die ausgewählten Kopien werden aus BetterCam entfernt. Die Originaldateien bleiben erhalten.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            do {
                let urls = try result.get()
                filter.query = ""
                if filter.scope.folderID == nil { filter.scope = .all }
                model.importImages(urls, folderID: filter.scope.folderID)
            } catch { model.error = error.localizedDescription }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Label("Mediathek", systemImage: "photo.on.rectangle.angled").font(.title2.bold())
            Spacer()
            if model.isImporting { ProgressView().controlSize(.small) }
            Button("Importieren …", systemImage: "square.and.arrow.down") { importing = true }
                .disabled(model.isImporting)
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
            if !filter.query.isEmpty {
                ContentUnavailableView.search(text: filter.query)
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
                        BackgroundLibraryTile(entry: entry, url: model.imageURL(entry),
                                              isActive: entry.id == activeID, selection: $selection) {
                            model.edit([entry.id], camera: camera) { $0.isFavorite.toggle() }
                        }
                        .contextMenu {
                            if entry.isTrashed {
                                Button("Wiederherstellen") { model.edit([entry.id], camera: camera) { $0.isTrashed = false } }
                            } else {
                                Button("Als Hintergrund verwenden") { model.select(entry, camera: camera) }
                                Button("Bearbeiten …") { selection = [entry.id]; editing = true }
                                Button("In den Papierkorb", role: .destructive) {
                                    model.edit([entry.id], camera: camera) { $0.isTrashed = true }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 14)
            }
            .id(filter.scope)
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
                    Button("Endgültig löschen …", role: .destructive) { confirmingDeletion = true }
                    Button("Wiederherstellen", systemImage: "arrow.uturn.backward") {
                        model.edit(selection, camera: camera) { $0.isTrashed = false }
                    }.buttonStyle(.borderedProminent)
                } else {
                    Button("Papierkorb", systemImage: "trash") {
                        model.edit(selection, camera: camera) { $0.isTrashed = true }
                    }
                    Menu("Verschieben", systemImage: "folder") {
                        Button("Ohne Ordner") { model.edit(selection, camera: camera) { $0.folderID = nil } }
                        Divider()
                        ForEach(model.contents.folders) { folder in
                            Button(folder.name) { model.edit(selection, camera: camera) { $0.folderID = folder.id } }
                        }
                    }.fixedSize()
                    Button(selected.count == 1 ? "Bearbeiten …" : "Tags hinzufügen …", systemImage: "tag") { editing = true }
                    if selected.count == 1, let entry = selected.first {
                        Button("Als Hintergrund verwenden", systemImage: "video") { model.select(entry, camera: camera) }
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
}
