import Combine
import SwiftUI

struct BackgroundQuickList: View {
    @ObservedObject var model: BackgroundLibraryModel
    let camera: CameraModel
    let openLibrary: () -> Void
    @State private var page = 0
    @State private var activeID: UUID?
    @State private var editing: GeneratedBackground?
    private let pageSize = 8

    var body: some View {
        let images = model.quickAccess
        let lastPage = max(0, images.count - 1) / pageSize
        let index = min(page, lastPage)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                scopeMenu
                Spacer(minLength: 0)
                if lastPage > 0 {
                    Button { page = index - 1 } label: { Image(systemName: "chevron.left") }
                        .disabled(index == 0).help("Vorherige Bilder").accessibilityLabel("Vorherige Bilder")
                    Text("\(index + 1)/\(lastPage + 1)").monospacedDigit().foregroundStyle(.secondary)
                    Button { page = index + 1 } label: { Image(systemName: "chevron.right") }
                        .disabled(index == lastPage).help("Nächste Bilder").accessibilityLabel("Nächste Bilder")
                } else if model.quickScope != nil && !images.isEmpty {
                    Text(images.count == 1 ? "1 Bild" : "\(images.count) Bilder")
                        .font(.caption).foregroundStyle(.secondary).fixedSize()
                }
            }
            .controlSize(.small).font(.callout)
            if images.isEmpty {
                VStack(spacing: 6) {
                    Text(model.quickScope == .favorites ? "Noch keine Favoriten" : "Keine Bilder in dieser Auswahl")
                        .foregroundStyle(.secondary)
                    Button("Zum Schnellzugriff") { model.quickScope = nil }.buttonStyle(.link)
                }
                .font(.caption).frame(maxWidth: .infinity).padding(.vertical, 12)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 10) {
                    ForEach(images.dropFirst(index * pageSize).prefix(pageSize)) { entry in
                        tile(entry)
                    }
                }
            }
        }
        .onChange(of: model.quickScope) { page = 0 }
        .onChange(of: lastPage) { page = min(page, lastPage) }
        .onReceive(camera.$backgroundLibraryID.combineLatest(camera.$backgroundEnabled)) { id, enabled in
            activeID = enabled ? id : nil
        }
        .sheet(item: $editing) { entry in
            BackgroundMetadataEditor(model: model, camera: camera, entries: [entry])
        }
    }

    private var scopeMenu: some View {
        let scope = model.quickScope
        let title = scope?.title(in: model.contents) ?? "Schnellzugriff"
        let tags = model.contents.tags
        return Menu {
            option(nil)
            ForEach(BackgroundFilter.Scope.collections, id: \.self) { option($0) }
            if !model.contents.folders.isEmpty {
                Section("Ordner") {
                    ForEach(model.contents.folders) { option(.folder($0.id)) }
                }
            }
            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags, id: \.self) { option(.tag($0)) }
                }
            }
            Divider()
            Button("Mediathek öffnen …", systemImage: "photo.on.rectangle.angled", action: openLibrary)
        } label: {
            Label(title, systemImage: scope?.icon ?? "square.grid.2x2").lineLimit(1)
        }
        .menuIndicator(.visible)
        .help("Hintergründe filtern · \(title)")
        .accessibilityLabel("Hintergründe filtern").accessibilityValue(title)
    }

    private func option(_ scope: BackgroundFilter.Scope?) -> some View {
        Button {
            model.quickScope = scope
        } label: {
            Label(scope?.title(in: model.contents) ?? "Schnellzugriff",
                  systemImage: scope == model.quickScope ? "checkmark" : scope?.icon ?? "square.grid.2x2")
        }
    }

    private func tile(_ entry: GeneratedBackground) -> some View {
        let active = activeID == entry.id
        return VStack(alignment: .leading, spacing: 4) {
            Button { model.select(entry, camera: camera) } label: {
                BackgroundThumbnail(url: model.imageURL(entry), height: 88)
                    .overlay(alignment: .bottomTrailing) {
                        if active {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor).padding(5).shadow(radius: 2)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? Color.accentColor : .clear, lineWidth: 2))
            }
            .buttonStyle(.plain)
            .help("„\(entry.name)“ als Hintergrund verwenden")
            .accessibilityLabel(entry.name).accessibilityValue(active ? "Aktiver Hintergrund" : "")
            HStack(spacing: 4) {
                Text(entry.name).font(.caption).lineLimit(1).foregroundStyle(active ? .primary : .secondary)
                Spacer(minLength: 0)
                BackgroundFavoriteButton(entry: entry) {
                    model.edit([entry.id], camera: camera) { $0.isFavorite.toggle() }
                }
                .font(.caption)
            }
        }
        .contextMenu {
            Button("Als Hintergrund verwenden", systemImage: "video") { model.select(entry, camera: camera) }
            Button("Bearbeiten …", systemImage: "tag") { editing = entry }
        }
    }
}
