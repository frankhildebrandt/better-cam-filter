import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var camera: CameraModel
    @ObservedObject var backgrounds: BackgroundModel
    let scenes: CameraSceneModel
    @State private var choosingBackground = false
    @State private var showingGenerator = false
    @State private var showingLibrary = false

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        HStack(spacing: 10) {
                            Image(nsImage: NSApplication.shared.applicationIconImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 36, height: 36)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("BetterCam").font(.headline)
                                Text("Dein Bild. Dein Hintergrund.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        cameraControls
                        RoomProfileControls(camera: camera, rooms: camera.rooms)
                        CameraSceneControls(model: scenes)
                        Divider()
                        BackgroundControls(camera: camera, backgrounds: backgrounds, library: backgrounds.library,
                                           choosingBackground: $choosingBackground, showingGenerator: $showingGenerator,
                                           showingLibrary: $showingLibrary)
                    }
                    .padding(20)
                }
                Divider()
                SettingsLink { Label("Einstellungen …", systemImage: "gearshape") }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .help("Kamera, Gesten, Bilderkennung und Ausgabe konfigurieren (⌘,)")
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 290, max: 340)
        } detail: {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(camera.previewMask && camera.backgroundEnabled && !camera.isEditingKeepMask && !camera.privacy.coversCamera
                             ? "Vorschau der Maske" : "Dein Kamera-Ausgang").font(.title2.bold())
                        Text(camera.isRunning && camera.privacy.coversCamera ? camera.privacy.title :
                            camera.rehearsingGestures ? "Gestentest läuft nur in den Einstellungen." :
                            camera.isEditingKeepMask || (camera.previewMask && camera.backgroundEnabled)
                            || camera.showsStage
                            ? "Diese Ansicht ist nur in BetterCam sichtbar." : "So wird dein Bild an andere Apps weitergegeben.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(camera.isRunning ? "Live" : "Gestoppt", systemImage: "circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(camera.isRunning ? .green : .secondary)
                }
                PreviewView(image: camera.preview, isRunning: camera.isRunning)
                    .overlay {
                        if camera.isEditingKeepMask && !camera.privacy.coversCamera {
                            KeepMaskOverlay(camera: camera).clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                HStack {
                    Label(camera.outputConfiguration.summary, systemImage: "video")
                    Spacer()
                    if camera.adaptivePowerSaving && camera.quality != .full {
                        Label(camera.quality.title, systemImage: "leaf")
                    }
                    Text(camera.isRunning ? "Aktuell \(camera.framesPerSecond) FPS · BetterCam" : "Ausgang: BetterCam")
                        .monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
                if camera.isRunning && camera.privacy.coversCamera {
                    Label("Die Kamera bleibt zur Erkennung deiner Rückkehr aktiv.", systemImage: "eye.slash")
                        .font(.caption).foregroundStyle(.secondary)
                } else if camera.isEditingKeepMask {
                    Label("Original zum Markieren · der Kamera-Ausgang bleibt gefiltert", systemImage: "paintbrush.pointed")
                        .font(.caption).foregroundStyle(.cyan)
                } else if camera.previewMask && camera.backgroundEnabled {
                    Label("Weiß bleibt, Schwarz wird ersetzt · Kamera-Ausgang bleibt gefiltert", systemImage: "circle.lefthalf.filled")
                        .font(.caption).foregroundStyle(.secondary)
                } else if camera.isRunning {
                    Text("Kamera-Eingang: \(camera.inputResolution)").font(.caption).foregroundStyle(.secondary)
                }
                if let error = camera.error ?? camera.stageError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange).textSelection(.enabled)
                }
                outputStatus
                Spacer(minLength: 0)
            }
            .padding(28)
            .frame(minWidth: 580, minHeight: 540)
        }
        .fileImporter(isPresented: $choosingBackground, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url): Task { await backgrounds.importBackground(url, camera: camera) }
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled { camera.reportError(error.localizedDescription) }
            }
        }
        .sheet(isPresented: $showingGenerator) {
            BackgroundGeneratorView(model: backgrounds, camera: camera, scenes: scenes)
        }
        .sheet(isPresented: $showingLibrary) {
            BackgroundLibraryView(model: backgrounds.library, camera: camera, scenes: scenes,
                                  initialScope: backgrounds.library.quickScope ?? .all)
        }
        .onAppear { camera.previewAppeared(.mainWindow) }
        .onDisappear { camera.endPreview(.mainWindow) }
    }

    private var cameraControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "video.fill").foregroundStyle(.secondary)
                Text(camera.cameras.first(where: { $0.id == camera.selectedCameraID })?.name ?? "Keine Kamera gefunden")
                    .font(.callout.weight(.medium)).lineLimit(2)
            }
            Button {
                if camera.isRunning { camera.stop() } else { camera.startPreview(.mainWindow) }
            } label: {
                HStack {
                    if camera.isBusy { ProgressView().controlSize(.small) }
                    Label(camera.isRunning ? "Kamera stoppen" : "Kamera starten",
                          systemImage: camera.isRunning ? "stop.fill" : "play.fill")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
            }
            .buttonStyle(.borderedProminent)
            .disabled(camera.isBusy || camera.selectedCameraID.isEmpty)
            StageToggle(camera: camera).toggleStyle(.switch).controlSize(.small)
        }
    }

    private var hasOutput: Bool { camera.outputConnected || camera.stageCameraConnected }

    private var outputMessage: String {
        if camera.showsStage {
            return camera.stageCameraError ?? camera.stageCameraStatus
                ?? "„BetterCam“ zeigt in Video-Apps die HyprAvatar-Bühne, nicht diese Vorschau."
        }
        return camera.outputConnected
            ? "Verbunden. Wähle „BetterCam“ in deiner Video-App."
            : "Für andere Apps die virtuelle Kamera unter Einstellungen → Ausgabe aktivieren."
    }

    private var outputStatus: some View {
        Label {
            Text(outputMessage)
        } icon: {
            Image(systemName: hasOutput ? "checkmark.circle.fill" : "info.circle")
                .foregroundStyle(hasOutput ? .green : .secondary)
        }
        .font(.callout).padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}
