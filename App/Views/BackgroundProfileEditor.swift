import SwiftUI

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
