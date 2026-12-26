import SwiftUI
import UniformTypeIdentifiers

struct ModelCatalogSection: View {
    @ObservedObject var settings: SegmentationSettingsModel
    let scenes: CameraSceneModel
    @State private var removing: InstalledSegmentationModel?
    @State private var repairing: InstalledSegmentationModel?
    @State private var replacement: InstalledSegmentationModel?
    @State private var choosingReplacement = false
    @State private var refreshing = false

    var body: some View {
        library
        Section {
            ForEach(SegmentationModelCatalog.models) { model in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(model.title).font(.headline)
                        if model.id == SegmentationModelCatalog.recommendedID {
                            Text("Empfehlung").font(.caption.weight(.medium)).foregroundStyle(.tint)
                        }
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: model.byteCount, countStyle: .file))
                            .foregroundStyle(.secondary)
                    }
                    Text(model.summary).font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Link("Quelle & Modellinfos", destination: model.sourceURL)
                        Spacer()
                        Text(model.license).foregroundStyle(.secondary)
                    }.font(.caption)
                    if settings.downloadingModelID == model.id {
                        ProgressView(value: settings.downloadProgress)
                        HStack {
                            Text(settings.isImporting ? "Modell wird vorbereitet …"
                                 : "Download: \(Int(settings.downloadProgress * 100)) %")
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Abbrechen") { settings.cancelDownload() }.disabled(settings.isImporting)
                        }
                    } else {
                        let installed = settings.installedModels.first { $0.catalogID == model.id }
                        if let installed, settings.isActive(installed) {
                            Label("Aktiv", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if settings.managedModels.contains(where: {
                            $0.model.catalogID == model.id && !$0.status.canUse
                        }) {
                            Text("Bitte oben unter „Installierte Modelle“ reparieren.").foregroundStyle(.secondary)
                        } else {
                            Button(installed == nil ? "Herunterladen und verwenden" : "Verwenden") { settings.use(model) }
                                .disabled(settings.isBusy)
                        }
                    }
                }.padding(.vertical, 6)
            }
        } header: {
            Text("Modelle herunterladen")
        } footer: {
            Text("Die Modelle wählen Vordergrundobjekte automatisch. Mikrofon und Stuhl können je nach Bild fehlen. Nur der Modelldownload benötigt Internet. Deine Kamerabilder bleiben lokal.")
        }
    }

    private var library: some View {
        Section {
            HStack {
                let total = settings.managedModels.reduce(Int64.zero) { $0 + $1.byteCount }
                Text("Lokale Modellkopien").foregroundStyle(.secondary)
                Spacer()
                if refreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Text(size(total)).monospacedDigit()
                }
                Button("Aktualisieren", systemImage: "arrow.clockwise") { Task { await refresh() } }
                    .disabled(settings.isBusy || refreshing)
            }
            .task { await refresh() }
            if settings.managedModels.isEmpty && !refreshing {
                Text("Noch keine Modelle installiert. Apple Vision ist in macOS enthalten.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(settings.managedModels) { entry in
                libraryRow(entry)
            }
        } header: {
            Text("Installierte Modelle")
        } footer: {
            Text("„Prüfen“ testet die Modellkopie mit einem künstlichen Bild. Zum Reparieren oder Löschen eines aktiven Modells wähle zuerst ein anderes Modell aus.")
        }
        .confirmationDialog("„\(removing?.name ?? "")“ löschen?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { model in
            Button("Modell löschen", role: .destructive) { Task { await settings.delete(model) } }
        } message: { model in
            let warning = scenes.deletionWarning { $0.recognition.modelFile == model.modelURL.lastPathComponent }
            Text("Die lokale Kopie und ihre Modelleinstellungen werden dauerhaft entfernt. Die Originaldatei bleibt erhalten.\(warning)")
        }
        .confirmationDialog("„\(repairing?.name ?? "")“ reparieren?", isPresented: Binding(
            get: { repairing != nil }, set: { if !$0 { repairing = nil } }
        ), presenting: repairing) { model in
            if model.catalogID == nil {
                Button("Modell erneut auswählen …") {
                    replacement = model
                    choosingReplacement = true
                }
            } else {
                Button("Erneut herunterladen") { settings.repairCatalogModel(model) }
            }
        } message: { model in
            if let catalog = SegmentationModelCatalog.models.first(where: { $0.id == model.catalogID }) {
                Text("BetterCam lädt \(size(catalog.byteCount)) und prüft die Datei vor dem Ersetzen. Deine Modelleinstellungen und Szenen bleiben erhalten.")
            } else {
                Text("Wähle die Originaldatei (.mlmodel, .mlpackage oder .mlmodelc). BetterCam prüft die Datei vor dem Ersetzen. Deine Modelleinstellungen und Szenen bleiben erhalten.")
            }
        }
        .fileImporter(isPresented: $choosingReplacement, allowedContentTypes: [.item, .folder]) { result in
            guard let model = replacement else { return }
            replacement = nil
            switch result {
            case .success(let url): Task { await settings.repairCustomModel(model, from: url) }
            case .failure(let error): settings.reportImportError(error)
            }
        }
    }

    private func libraryRow(_ entry: ManagedSegmentationModel) -> some View {
        let model = entry.model
        let active = settings.isActive(model)
        let catalog = SegmentationModelCatalog.models.first(where: { $0.id == model.catalogID })
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.name).font(.headline).lineLimit(2)
                if active { Label("Aktiv", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                Spacer()
                Text(size(entry.byteCount)).monospacedDigit().foregroundStyle(.secondary)
            }
            if settings.busyModelID == model.id || (settings.downloadingModelID != nil && settings.downloadingModelID == model.catalogID) {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Modell wird bearbeitet …").foregroundStyle(.secondary)
                }
            } else {
                statusLabel(entry.status).font(.callout)
            }
            if model.catalogID != nil && catalog == nil {
                Text("Dieses Modell ist nicht mehr zum Download verfügbar.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Prüfen") { Task { await settings.verify(model) } }
                if !active {
                    Button("Verwenden") { settings.select(model) }.disabled(!entry.status.canUse)
                }
                Spacer()
                Button("Reparieren …") { repairing = model }.disabled(active || (model.catalogID != nil && catalog == nil))
                Button("Löschen …", role: .destructive) { removing = model }.disabled(active)
            }
            .disabled(settings.isBusy || refreshing)
        }.padding(.vertical, 4)
    }

    @ViewBuilder private func statusLabel(_ status: ManagedSegmentationModel.Status) -> some View {
        switch status {
        case .unchecked: Label("Noch nicht geprüft", systemImage: "circle.dotted").foregroundStyle(.secondary)
        case .verified: Label("Prüfung bestanden", systemImage: "checkmark.shield").foregroundStyle(.green)
        case .missing: Label("Modellkopie fehlt", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .damaged(let reason):
            Label("Beschädigt oder nicht lesbar. \(reason)", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }

    private func size(_ bytes: Int64) -> String {
        bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func refresh() async {
        refreshing = true
        defer { refreshing = false }
        await settings.refreshModelLibrary()
    }
}

private extension ManagedSegmentationModel.Status {
    var canUse: Bool {
        switch self {
        case .unchecked, .verified: true
        case .damaged, .missing: false
        }
    }
}
