import SwiftUI
import UniformTypeIdentifiers

struct RoomLearningPreview: View {
    @ObservedObject var camera: CameraModel
    @ObservedObject var rooms: RoomProfileModel
    let reference: RoomReference?
    let needsReference: Bool
    @State private var cachedImage: CGImage?
    @State private var recognizable = false
    @State private var showReference = true
    @State private var choosingPhoto = false
    @State private var loadingPhoto = false

    private var ready: Bool { camera.isRunning && camera.backgroundEnabled }
    private var learning: Bool { rooms.progress != nil }
    private var reviewing: Bool { reference != nil && !learning && (showReference || !ready) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 12) {
                    preview
                    source
                }
                .frame(width: 512)
                VStack(alignment: .leading, spacing: 12) {
                    if let progress = rooms.progress {
                        captureProgress(progress)
                    } else {
                        instructions
                        captureActions
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Label("Stuhl und Mikrofonarm dürfen sich bewegen. Auch andere Änderungen im Raum können im Video sichtbar werden.",
                  systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.secondary)
        }
        .onChange(of: reference, initial: true) {
            cachedImage = reference?.preview
            recognizable = reference?.fingerprint != nil
            showReference = true
        }
        .onChange(of: ready, initial: true) { camera.setRoomPreview(ready) }
        .onDisappear { camera.setRoomPreview(false) }
        .fileImporter(isPresented: $choosingPhoto, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                loadingPhoto = true
                camera.importRoomReference(url)
            case .failure(let error): rooms.error = error.localizedDescription
            }
        }
    }

    private var preview: some View {
        ZStack {
            Color(red: 0.055, green: 0.065, blue: 0.08)
            if let image = reviewing ? cachedImage : camera.roomPreview {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    .accessibilityLabel(reviewing ? "Referenzbild" : "Lokales Originalbild")
            } else if ready && camera.privacy.coversCamera {
                Label("Livebild durch automatische Privatsphäre verdeckt", systemImage: "eye.slash")
                    .foregroundStyle(.white)
            } else if ready || learning {
                ProgressView().controlSize(.small)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle").font(.largeTitle)
                    Text("Lade ein Foto des leeren Raums.")
                    Text("Für eine Aufnahme starte die Kamera und aktiviere einen Hintergrund.")
                        .font(.callout).foregroundStyle(.white.opacity(0.7))
                }.foregroundStyle(.white)
            }
            if let seconds = rooms.countdown {
                Text("\(seconds)").monospacedDigit().font(.system(size: 54, weight: .medium))
                    .foregroundStyle(.white).frame(width: 108, height: 108)
                    .background(.black.opacity(0.65), in: Circle())
                    .accessibilityLabel("Aufnahme in \(seconds) Sekunden")
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var source: some View {
        if ready && reference != nil && !learning {
            Picker("Vorschau", selection: $showReference) {
                Text("Referenz").tag(true)
                Text("Livebild").tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 224)
        } else if reviewing {
            Label("Referenzbild", systemImage: "photo").font(.caption).foregroundStyle(.secondary)
        } else if ready {
            Label("Lokales Originalbild · Kamera-Ausgang bleibt gefiltert", systemImage: "eye")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var instructions: some View {
        if reference == nil {
            Label("Leeren Raum erfassen", systemImage: "viewfinder").font(.headline)
            if needsReference {
                Text("Dieses ältere Profil braucht ein neues Referenzbild.").foregroundStyle(.orange)
            }
            Text("Richte die Kamera wie für einen Anruf aus. Nimm Stuhl und Mikrofonarm aus dem Bild und geh nach dem Start zur Seite.")
        } else {
            Label("Referenz prüfen", systemImage: "checkmark.circle").font(.headline)
            Text(ready ? "Vergleiche Referenz und Livebild. Für einen anderen Blickwinkel lege ein eigenes Profil an."
                       : "Zum Vergleich mit dem Livebild starte die Kamera und aktiviere einen Hintergrund.")
            Text(recognizable ? "Für die automatische Profilwahl wähle „Automatisch“ im Menü „Raumprofil“."
                              : "Zu wenig Struktur für „Automatisch“. Wähle dieses Profil von Hand.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Text("Nutze ein ungespiegeltes Foto des leeren Raums aus demselben Blickwinkel. Leichtes Wackeln und wechselndes Licht gleicht BetterCam aus.")
            .font(.callout).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var captureActions: some View {
        Button("Aufnehmen · 5 s Vorlauf", systemImage: "timer") {
            loadingPhoto = false
            camera.startRoomLearning()
        }
        .buttonStyle(.borderedProminent)
        .disabled(!ready || camera.roomPreview == nil)
        .help("Starte die Kamera und aktiviere einen Hintergrund, um den leeren Raum aufzunehmen.")
        Button("Foto laden …", systemImage: "photo.badge.plus") { choosingPhoto = true }
    }

    @ViewBuilder
    private func captureProgress(_ progress: Double) -> some View {
        if loadingPhoto {
            Label("Foto wird geprüft", systemImage: "photo").font(.headline)
            ProgressView().controlSize(.small)
        } else if rooms.countdown != nil {
            Label("Aufnahme startet gleich", systemImage: "timer").font(.headline)
            Text("Geh jetzt mit Stuhl und Mikrofon aus dem Bild. Halte den Raum frei, bis die Aufnahme fertig ist.")
        } else {
            Label("Referenz wird erstellt", systemImage: "camera.viewfinder").font(.headline)
            ProgressView(value: progress)
            Text("Halte den Bildausschnitt noch kurz frei.")
        }
        Button(loadingPhoto ? "Import abbrechen" : "Aufnahme abbrechen") { camera.cancelRoomLearning() }
    }
}
