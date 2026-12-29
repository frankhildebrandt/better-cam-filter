import SwiftUI

struct BackgroundLibrarySidebar: View {
    @ObservedObject var model: BackgroundLibraryModel
    @Binding var scope: BackgroundFilter.Scope
    @State private var editing: BackgroundFolder?
    @State private var removing: BackgroundFolder?

    var body: some View {
        let tags = model.contents.tags
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(BackgroundFilter.Scope.collections, id: \.self) { row($0) }
                row(.trash)
                HStack {
                    Text("Ordner").font(.headline)
                    Spacer()
                    Button { editing = BackgroundFolder(name: "") } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .buttonStyle(.plain).help("Neuer Ordner").accessibilityLabel("Neuer Ordner")
                }
                .padding(.horizontal, 9).padding(.top, 18).padding(.bottom, 5)
                if model.contents.folders.isEmpty {
                    Button("Ordner anlegen …") { editing = BackgroundFolder(name: "") }
                        .buttonStyle(.link).padding(.horizontal, 9)
                }
                ForEach(model.contents.folders) { folder in
                    HStack(spacing: 0) {
                        row(.folder(folder.id))
                        Menu {
                            Button("Umbenennen …") { editing = folder }
                            Button("Ordner entfernen …", role: .destructive) { removing = folder }
                        } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .accessibilityLabel("Optionen für \(folder.name)")
                    }
                }
                if !tags.isEmpty {
                    Text("Tags").font(.headline).padding(.leading, 9).padding(.top, 18).padding(.bottom, 5)
                    ForEach(tags, id: \.self) { tag in
                        row(.tag(tag))
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 184)
        .background(.quaternary.opacity(0.35))
        .onChange(of: tags) { _, current in
            if case .tag(let tag) = scope, !current.contains(tag) { scope = .all }
        }
        .sheet(item: $editing) { folder in
            FolderEditor(model: model, folder: folder, scope: $scope)
        }
        .alert("Ordner entfernen?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { folder in
            Button("Abbrechen", role: .cancel) {}
            Button("Entfernen", role: .destructive) {
                if model.update({ $0.removeFolder(folder.id) }), scope == .folder(folder.id) { scope = .unfiled }
            }
        } message: { folder in
            Text("Die Bilder in „\(folder.name)“ bleiben in der Mediathek und erscheinen unter „Ohne Ordner“.")
        }
    }

    private func row(_ target: BackgroundFilter.Scope) -> some View {
        Button { scope = target } label: {
            HStack(spacing: 8) {
                Image(systemName: target.icon).frame(width: 18)
                Text(target.title(in: model.contents)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .foregroundStyle(scope == target ? Color.white : Color.primary)
            .background(scope == target ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(scope == target ? .isSelected : [])
    }
}

private struct FolderEditor: View {
    @ObservedObject var model: BackgroundLibraryModel
    @State var folder: BackgroundFolder
    @Binding var scope: BackgroundFilter.Scope
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let existing = model.contents.folders.contains { $0.id == folder.id }
        VStack(alignment: .leading, spacing: 14) {
            Text(existing ? "Ordner umbenennen" : "Neuer Ordner").font(.headline)
            TextField("Ordnername", text: $folder.name).textFieldStyle(.roundedBorder)
            if let error = model.error { Text(error).foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    guard model.update({ try $0.saveFolder(folder) }) else { return }
                    scope = .folder(folder.id)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(folder.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(20).frame(width: 340)
    }
}
