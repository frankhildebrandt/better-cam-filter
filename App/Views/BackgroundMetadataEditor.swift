import SwiftUI

struct BackgroundMetadataEditor: View {
    @ObservedObject var model: BackgroundLibraryModel
    let camera: CameraModel
    let entries: [GeneratedBackground]
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var folderID: UUID?
    @State private var tags = ""

    private var single: Bool { entries.count == 1 }
    private var tagNames: [String] {
        tags.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(single ? "Bild bearbeiten" : "Tags für \(entries.count) Bilder hinzufügen").font(.title3.bold())
            if single, let entry = entries.first {
                BackgroundThumbnail(model: model, entry: entry, height: 224)
                    .frame(maxWidth: .infinity)
                TextField("Bildname", text: $name).textFieldStyle(.roundedBorder)
                Picker("Ordner", selection: $folderID) {
                    Text("Ohne Ordner").tag(UUID?.none)
                    ForEach(model.contents.folders) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Tags").font(.headline)
                TextField("Mit Kommas trennen, z. B. Büro, Sommer", text: $tags).textFieldStyle(.roundedBorder)
                if !single { Text("Vorhandene Tags bleiben erhalten.").font(.caption).foregroundStyle(.secondary) }
                if !model.contents.tags.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(model.contents.tags, id: \.self) { tag in
                                let selected = tagNames.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
                                Button(tag, systemImage: selected ? "checkmark" : "plus") {
                                    let others = tagNames.filter { $0.caseInsensitiveCompare(tag) != .orderedSame }
                                    tags = (selected ? others : others + [tag]).joined(separator: ", ")
                                }
                                .controlSize(.small)
                            }
                        }.padding(.vertical, 2)
                    }
                }
            }
            if let error = model.error { Text(error).foregroundStyle(.orange).lineLimit(3) }
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    let saved = model.edit(Set(entries.map(\.id)), camera: camera) { image in
                        if single {
                            image.name = name
                            image.folderID = folderID
                            image.tags = tagNames
                        } else { image.tags += tagNames }
                    }
                    if saved { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(single ? name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : tagNames.isEmpty)
            }
        }
        .padding(22).frame(width: 450)
        .onAppear {
            guard single, let entry = entries.first else { return }
            name = entry.name
            folderID = entry.folderID
            tags = entry.tags.joined(separator: ", ")
        }
    }
}
