import AppKit
import Combine
import Foundation
import SystemExtensions

@MainActor
final class ExtensionManager: NSObject, ObservableObject, @preconcurrency OSSystemExtensionRequestDelegate {
    @Published private(set) var status = "Virtuelle Kamera noch nicht aktiviert"
    @Published private(set) var isBusy = false
    /// A running app does not see an extension that was activated after its start.
    @Published private(set) var needsRelaunch = false
    private var isRelaunching = false

    func activate() {
        guard Bundle.main.bundleURL.path.hasPrefix("/Applications/") else {
            status = "Bitte BetterCam zuerst nach /Applications kopieren und von dort öffnen."
            return
        }
        isBusy = true
        status = "Aktivierung wird angefragt …"
        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: CameraConfiguration.extensionIdentifier, queue: .main
        )
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    /// Quit and open BetterCam again. The user may still cancel to keep an unsaved image.
    func relaunch() {
        isRelaunching = true
        NSApp.terminate(nil)
        isRelaunching = false
    }

    /// The next instance starts only after this one has released its camera and sockets.
    func openAgainIfNeeded() {
        guard isRelaunching else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        let opened = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in opened.signal() }
        _ = opened.wait(timeout: .now() + 5)
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        status = "Bitte BetterCam in den Systemeinstellungen unter Kameraerweiterungen erlauben."
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        isBusy = false
        needsRelaunch = result == .completed
        status = needsRelaunch
            ? "Kameraerweiterung aktiviert. Starte BetterCam neu, damit Video-Apps dein Bild sehen."
            : "Aktivierung nach dem nächsten Neustart des Mac abgeschlossen"
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        isBusy = false
        status = "Aktivierung fehlgeschlagen: \(error.localizedDescription)"
    }

    func request(_ request: OSSystemExtensionRequest,
                 actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        .replace
    }
}
