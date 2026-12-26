import Foundation

/// Hands the virtual camera over to the HyprAvatar stage and back, without a webcam or a video app.
enum VerifyStageCamera {
    @MainActor
    static func run() async throws {
        let suite = "de.bettercam.stage-camera-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = URL(filePath: "/private/tmp/bettercam-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let socket = directory.appendingPathComponent("output.sock")
        let session = IdleWebcam()
        func model(socket: URL?) -> CameraModel {
            CameraModel(defaults: defaults, cameras: [CameraChoice(id: "test", name: "Test")], session: session,
                        stageOutputSocket: socket)
        }

        let camera = model(socket: socket)
        precondition(!camera.showsStage)
        camera.showsStage = true
        precondition(model(socket: socket).showsStage)

        camera.virtualCameraDemandChanged(true)
        await settle { camera.stageCameraIsRunning }
        precondition(FileManager.default.fileExists(atPath: socket.path) && !camera.stageCameraConnected)
        precondition(!camera.isRunning && !camera.isBusy, "a video app that sees the stage does not need the webcam")

        camera.showsStage = false
        await settle { camera.isRunning && !camera.stageCameraIsRunning }
        precondition(!FileManager.default.fileExists(atPath: socket.path))

        camera.showsStage = true
        await settle { !camera.isRunning && camera.stageCameraIsRunning }
        camera.virtualCameraDemandChanged(false)
        await settle { !camera.stageCameraIsRunning }
        precondition(!FileManager.default.fileExists(atPath: socket.path), "nobody listens without a video app")

        camera.virtualCameraDemandChanged(true)
        await settle { camera.stageCameraIsRunning }
        camera.shutdown()
        precondition(!FileManager.default.fileExists(atPath: socket.path))

        let unsigned = model(socket: nil)
        unsigned.virtualCameraDemandChanged(true)
        await settle { unsigned.stageCameraError != nil }
        precondition(!unsigned.stageCameraIsRunning && !unsigned.isRunning)
        unsigned.virtualCameraDemandChanged(false)
        unsigned.showsStage = false
        await settle { unsigned.stageCameraError == nil }
        unsigned.shutdown()
    }

    @MainActor
    private static func settle(_ isDone: () -> Bool) async {
        for _ in 0..<400 where !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
        precondition(isDone(), "the virtual camera did not settle")
    }
}

private actor IdleWebcam: CameraSession {
    nonisolated var notificationSource: AnyObject { self }
    func requestAccess() async -> Bool { true }
    func start(deviceID: String, configuration: OutputConfiguration) async throws {}
    func stop() async {}
}
