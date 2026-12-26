import AppKit
import Combine
import SwiftUI

@main
struct BetterCamApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("BetterCam", id: "main") {
            ContentView(camera: delegate.camera, backgrounds: delegate.backgrounds, scenes: delegate.scenes)
        }
        .defaultSize(width: 1080, height: 680)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            SceneCommands(model: delegate.scenes)
        }
        Settings {
            ConfigurationView(settings: delegate.segmentationSettings, camera: delegate.camera,
                              extensionManager: delegate.extensionManager, backgrounds: delegate.backgrounds, scenes: delegate.scenes)
        }
        MenuBarExtra {
            BetterCamMenu(camera: delegate.camera, scenes: delegate.scenes)
        } label: {
            BetterCamMenuLabel(camera: delegate.camera)
        }
    }
}

private struct BetterCamMenu: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var camera: CameraModel
    @ObservedObject var scenes: CameraSceneModel

    var body: some View {
        Button("BetterCam öffnen") {
            openWindow(id: "main")
            NSApp.activate()
        }
        SettingsLink { Text("Einstellungen …") }
        if !scenes.scenes.isEmpty {
            Menu("Szenen") { SceneMenuItems(model: scenes) }
        }
        StageToggle(camera: camera)
        if let message = scenes.error { Text(message) }
        Divider()
        Text(camera.isBusy ? "Kamera wird umgeschaltet …" : camera.isRunning ? "Kamera aktiv" : "Kamera aus")
        if camera.isRunning, camera.automaticPrivacy { Text(camera.privacy.title) }
        if camera.isRunning, camera.quality != .full { Text(camera.quality.title) }
        if camera.stageIsActive { Text("Auf der HyprAvatar-Bühne") }
        if camera.faceIsActive { Text("Eine Figur in HyprAvatar macht dich nach") }
        if let status = camera.stageCameraStatus { Text(status) }
        if let error = camera.error ?? camera.stageCameraError ?? camera.stageError { Text(error) }
        if camera.isRunning {
            Button("Kamera stoppen") { camera.stop() }
                .disabled(camera.isBusy)
        }
        Divider()
        Button("BetterCam beenden") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private struct BetterCamMenuLabel: View {
    @ObservedObject var camera: CameraModel

    var body: some View {
        Label("BetterCam", systemImage: camera.isRunning ? "video.fill" : "video")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let camera = CameraModel()
    let extensionManager = ExtensionManager()
    let backgrounds = BackgroundModel()
    let segmentationSettings = SegmentationSettingsModel()
    lazy var scenes = CameraSceneModel(camera: camera, backgrounds: backgrounds, settings: segmentationSettings)
    private var segmentationObservation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        segmentationObservation = segmentationSettings.$configuration.sink { [weak camera] in
            camera?.setSegmentationConfiguration($0)
        }
        camera.observeCameraUsage()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        camera.endPreview(.mainWindow)
        camera.endPreview(.gestures)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard backgrounds.hasUnsavedImage else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Das erzeugte Hintergrundbild ist noch nicht gespeichert."
        alert.informativeText = "Wenn du BetterCam beendest, geht das Bild verloren. Im Hauptfenster kannst du es erneut speichern oder kopieren."
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Bild verwerfen und beenden")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        camera.shutdown()
        backgrounds.shutdown()
        extensionManager.openAgainIfNeeded()
    }
}
