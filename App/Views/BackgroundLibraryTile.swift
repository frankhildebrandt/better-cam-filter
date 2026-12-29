import SwiftUI

struct BackgroundLibraryTile: View {
    let entry: GeneratedBackground
    let model: BackgroundLibraryModel
    let cameraStatus: String?
    let bytes: Int64?
    let missing: Bool
    @Binding var selection: Set<UUID>
    let toggleFavorite: () -> Void
    @State private var hovered = false

    private var selected: Bool { selection.contains(entry.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                if NSEvent.modifierFlags.contains(.command) { toggleSelection() }
                else { selection = [entry.id] }
            } label: {
                BackgroundThumbnail(model: model, entry: entry, height: 142)
                    .overlay(alignment: .bottomTrailing) {
                        if let cameraStatus {
                            Label(cameraStatus, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold()).padding(6)
                                .background(.regularMaterial, in: Capsule()).padding(6)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.name)
            .accessibilityValue(cameraStatus ?? "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .overlay(alignment: .topLeading) {
                if selected || hovered || selection.count > 1 {
                    Button(action: toggleSelection) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .font(.title3).background(.black.opacity(0.35), in: Circle()).padding(7)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(selected ? "Auswahl entfernen" : "Zur Auswahl hinzufügen")
                }
            }
            HStack {
                Text(entry.name).font(.callout.weight(.medium)).lineLimit(1)
                Spacer(minLength: 2)
                if !entry.isTrashed {
                    BackgroundFavoriteButton(entry: entry, toggle: toggleFavorite)
                }
            }
            HStack(spacing: 5) {
                if entry.isGenerated == true { Image(systemName: "sparkles").help("Mit Codex erzeugt") }
                if entry.tags.isEmpty {
                    Text(entry.createdAt, format: .dateTime.day().month().year())
                } else {
                    Text(entry.tags.map { "#\($0)" }.joined(separator: "  ")).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let bytes {
                    Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)).fixedSize()
                } else if missing {
                    Text("Fehlt").foregroundStyle(.orange).fixedSize()
                }
            }.font(.caption).foregroundStyle(.secondary)
        }
        .padding(6)
        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
        .onHover { hovered = $0 }
    }

    private func toggleSelection() {
        if selected { selection.remove(entry.id) }
        else { selection.insert(entry.id) }
    }
}

struct BackgroundFavoriteButton: View {
    let entry: GeneratedBackground
    let toggle: () -> Void

    var body: some View {
        let title = entry.isFavorite ? "Aus Favoriten entfernen" : "Zu Favoriten hinzufügen"
        Button(action: toggle) {
            Image(systemName: entry.isFavorite ? "star.fill" : "star")
                .foregroundStyle(entry.isFavorite ? Color.orange : Color.secondary)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel("„\(entry.name)“: \(title)")
    }
}
