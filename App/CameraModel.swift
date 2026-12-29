import AppKit
import AVFoundation
import Combine
import UniformTypeIdentifiers

struct CameraChoice: Identifiable {
    let id: String
    let name: String
}

@MainActor
final class CameraModel: ObservableObject {
    @Published private(set) var cameras: [CameraChoice] = []
    @Published var selectedCameraID = UserDefaults.standard.string(forKey: "selectedCameraID") ?? "" {
        didSet {
            UserDefaults.standard.set(selectedCameraID, forKey: "selectedCameraID")
            if oldValue != selectedCameraID {
                cancelRoomLearning()
                setRoomPreview(false)
                rooms.useCamera(selectedCameraID)
            }
        }
    }
    @Published private(set) var preview: CGImage?
    @Published private(set) var outputPreview: CGImage?
    @Published private(set) var isRunning = false
    @Published private(set) var isBusy = false
    @Published private(set) var outputConnected = false
    @Published private(set) var error: String?
    @Published private(set) var backgroundName: String?
    @Published private(set) var backgroundLibraryID: UUID?
    @Published private(set) var inputResolution = "–"
    @Published private(set) var framesPerSecond = 0
    @Published private(set) var detectedGesture: GestureKind?
    @Published private(set) var gestureError: String?
    @Published var gestureConfiguration = GestureSettingsStore.load() {
        didSet {
            GestureSettingsStore.save(gestureConfiguration)
            engine.setGestureConfiguration(gestureConfiguration)
            detectedGesture = nil
            gestureError = nil
        }
    }
    @Published private var storedOutputConfiguration: OutputConfiguration = {
        guard let data = UserDefaults.standard.data(forKey: "outputConfiguration"),
              let saved = try? JSONDecoder().decode(OutputConfiguration.self, from: data) else {
            return OutputConfiguration()
        }
        return saved.sanitized
    }()
    var outputConfiguration: OutputConfiguration {
        get { storedOutputConfiguration }
        set {
            guard !isRunning, !isBusy else { return }
            let configuration = newValue.sanitized
            guard configuration != storedOutputConfiguration else { return }
            storedOutputConfiguration = configuration
            if let data = try? JSONEncoder().encode(configuration) {
                UserDefaults.standard.set(data, forKey: "outputConfiguration")
            }
        }
    }
    let rooms: RoomProfileModel
    private var segmentationConfiguration = SegmentationConfiguration()
    @Published private(set) var roomPreview: CGImage?
    private var showingRoomPreview = false
    private var learningTask: Task<Void, Never>?
    @Published private(set) var keepStrokes: [KeepStroke] = []
    @Published var brushRadius = 0.025
    @Published var previewMask = UserDefaults.standard.bool(forKey: "previewMask") {
        didSet {
            UserDefaults.standard.set(previewMask, forKey: "previewMask")
            engine.setPreviewMask(previewMask)
        }
    }
    @Published var isEditingKeepMask = false {
        didSet { engine.setPreviewOriginal(isEditingKeepMask) }
    }
    private var backgroundImage: CGImage?
    @Published var backgroundEnabled = false {
        didSet {
            engine.setBackground(backgroundEnabled ? backgroundImage : nil)
            if !backgroundEnabled {
                rooms.finishLearning()
                if rooms.report(.searching) { clearKeepStrokes() }
                isEditingKeepMask = false
                endRoomPreview()
            }
        }
    }

    private var observations = Set<AnyCancellable>()
    private var previewSource: PreviewSource?
    private var sourceIsActive = false
    private var automaticStartSuppressed = false
    private var isShuttingDown = false
    private lazy var demand = VirtualCameraDemand { [weak self] active in
        guard let self else { return }
        self.sourceIsActive = active
        if !active { self.automaticStartSuppressed = false }
        self.reconcileCapture()
    }

    private lazy var engine = CaptureEngine { [weak self] update in
        Task { @MainActor [weak self] in
            guard let self, self.isRunning else { return }
            if self.backgroundEnabled, self.rooms.report(update.roomDetection) {
                self.isEditingKeepMask = false
                self.clearKeepStrokes()
            }
            if self.backgroundEnabled { self.rooms.reportLearning(update.learningReport) }
            if self.showingRoomPreview {
                if self.roomPreview !== update.roomPreview { self.roomPreview = update.roomPreview }
            } else if update.roomPreview == nil, self.preview !== update.preview {
                self.preview = update.preview
            }
            if self.outputPreview !== update.outputPreview { self.outputPreview = update.outputPreview }
            if self.outputConnected != update.outputConnected { self.outputConnected = update.outputConnected }
            if self.error != update.error { self.error = update.error }
            if self.inputResolution != update.inputResolution { self.inputResolution = update.inputResolution }
            if self.framesPerSecond != update.framesPerSecond { self.framesPerSecond = update.framesPerSecond }
            if self.detectedGesture != update.detectedGesture { self.detectedGesture = update.detectedGesture }
            if self.gestureError != update.gestureError { self.gestureError = update.gestureError }
        }
    }

    init(roomStore: RoomProfileStore = .applicationStore) {
        rooms = RoomProfileModel(store: roomStore)
        rooms.useCamera(selectedCameraID)
        rooms.learningChanged = { [weak self] in
            guard let self else { return }
            self.engine.setRoomLearning(self.rooms.learningSetups)
        }
        rooms.selectionChanged = { [weak self] in
            guard let self else { return }
            self.isEditingKeepMask = false
            self.clearKeepStrokes()
            self.setSegmentationConfiguration(self.segmentationConfiguration)
        }
    }

    func observeCameraUsage() {
        refreshCameras()
        let notifications = NotificationCenter.default
        notifications.publisher(for: AVCaptureDevice.wasConnectedNotification)
            .merge(with: notifications.publisher(for: AVCaptureDevice.wasDisconnectedNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshCameras() }
            .store(in: &observations)
        notifications.publisher(for: AVCaptureSession.runtimeErrorNotification, object: engine.captureSession)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.stop()
                self?.error = "Die Kamera wurde unterbrochen. Bitte erneut starten."
            }
            .store(in: &observations)
        demand.start()
    }

    func refreshCameras() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified
        )
        cameras = discovery.devices
            .filter { $0.uniqueID.caseInsensitiveCompare(CameraConfiguration.deviceID.uuidString) != .orderedSame }
            .map { CameraChoice(id: $0.uniqueID, name: $0.localizedName) }
        if !cameras.contains(where: { $0.id == selectedCameraID }) {
            if !selectedCameraID.isEmpty, isRunning || isBusy {
                stop()
                error = "Kamera wurde getrennt. Bitte eine Kamera auswählen."
            }
            selectedCameraID = cameras.first?.id ?? ""
        }
        reconcileCapture()
    }

    func startPreview(_ source: PreviewSource) {
        previewSource = source
        automaticStartSuppressed = false
        reconcileCapture()
    }

    func previewAppeared(_ source: PreviewSource) {
        engine.setPreviewVisible(true, for: source)
    }

    func endPreview(_ source: PreviewSource) {
        if source == .mainWindow { endRoomPreview() }
        engine.setPreviewVisible(false, for: source)
        guard previewSource == source else { return }
        previewSource = nil
        reconcileCapture()
    }

    func stop() {
        previewSource = nil
        // A manual stop applies until the current use of the virtual camera ends.
        automaticStartSuppressed = sourceIsActive
        reconcileCapture()
    }

    private var wantsCapture: Bool {
        !isShuttingDown && !selectedCameraID.isEmpty
            && (previewSource != nil || (sourceIsActive && !automaticStartSuppressed))
    }

    private func reconcileCapture() {
        guard !isBusy, wantsCapture != isRunning else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            // Demand and preview visibility can change while permissions or AVFoundation are pending.
            while wantsCapture != isRunning {
                if wantsCapture { await startCapture() } else { await stopCapture() }
            }
        }
    }

    private func startCapture() async {
        error = nil
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard wantsCapture else { return }
        guard allowed else {
            stop()
            error = "Bitte Kamerazugriff unter Systemeinstellungen → Datenschutz & Sicherheit → Kamera erlauben."
            return
        }
        do {
            engine.setPreviewMask(previewMask)
            engine.setGestureConfiguration(gestureConfiguration)
            try await engine.start(deviceID: selectedCameraID, configuration: outputConfiguration)
            isRunning = true
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    private func stopCapture() async {
        isRunning = false
        rooms.finishLearning()
        if rooms.report(.searching) { clearKeepStrokes() }
        endRoomPreview()
        isEditingKeepMask = false
        preview = nil
        outputPreview = nil
        outputConnected = false
        framesPerSecond = 0
        detectedGesture = nil
        gestureError = nil
        await engine.stop()
    }

    func loadBackground(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            error = "Das Hintergrundbild konnte nicht geöffnet werden."
            return
        }
        applyBackground(cgImage, name: url.lastPathComponent)
    }

    func applyBackground(_ image: CGImage, name: String, libraryID: UUID? = nil) {
        backgroundImage = image
        backgroundName = name
        backgroundLibraryID = libraryID
        backgroundEnabled = true
        error = nil
    }

    /// Rename the current selection without restarting segmentation. Only forget a disabled image.
    func updateBackgroundName(_ name: String?) {
        if let name {
            if name != backgroundName { backgroundName = name }
        } else if !backgroundEnabled {
            backgroundImage = nil
            backgroundName = nil
            backgroundLibraryID = nil
        }
    }

    func reportError(_ message: String) { error = message }

    func assignReaction(_ reaction: ReactionKind?, to gesture: GestureKind) {
        gestureConfiguration.assign(reaction, to: gesture)
    }

    func previewReaction(for gesture: GestureKind) {
        guard isRunning, let reaction = gestureConfiguration.reaction(for: gesture) else { return }
        engine.previewReaction(reaction, for: gesture)
    }

    func setSegmentationConfiguration(_ configuration: SegmentationConfiguration) {
        segmentationConfiguration = configuration
        engine.setSegmentationConfiguration(configuration, roomMode: rooms.mode, learning: rooms.learningSetups)
    }

    func setRoomPreview(_ enabled: Bool) {
        showingRoomPreview = enabled && isRunning && backgroundEnabled
        if !showingRoomPreview { roomPreview = nil }
        engine.setRoomPreview(showingRoomPreview)
    }

    private func endRoomPreview() {
        guard showingRoomPreview || rooms.progress != nil else { return }
        setRoomPreview(false)
        cancelRoomLearning()
    }

    func startRoomLearning() {
        guard showingRoomPreview else { return }
        startLearning(.emptyRoom)
    }

    func startRoomRecognition() {
        startLearning(.view)
    }

    func importRoomReference(_ url: URL) {
        cancelRoomLearning()
        let session = rooms.beginLearning()
        learningTask = Task { [weak self] in
            do {
                let reference = try await RoomReference.read(url)
                self?.rooms.receive(.reference(reference), session: session)
            } catch {
                self?.rooms.receive(.failed(error.localizedDescription), session: session)
            }
        }
    }

    private func startLearning(_ target: RoomLearningTarget) {
        guard isRunning, backgroundEnabled else {
            rooms.error = "Starte die Kamera und aktiviere einen Hintergrund."
            return
        }
        cancelRoomLearning()
        let session = rooms.beginLearning()
        learningTask = Task { [weak self] in
            if target == .emptyRoom {
                for seconds in (1...5).reversed() {
                    self?.rooms.receive(.countdown(seconds), session: session)
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
            guard !Task.isCancelled else { return }
            self?.rooms.receive(.progress(0), session: session)
            self?.engine.learnRoom(target) { [weak self] update in
                Task { @MainActor [weak self] in
                    self?.rooms.receive(update, session: session)
                }
            }
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            guard let self, self.rooms.progress != nil else { return }
            self.engine.cancelRoomLearning()
            self.rooms.receive(.interrupted, session: session)
        }
    }

    func cancelRoomLearning() {
        learningTask?.cancel()
        learningTask = nil
        engine.cancelRoomLearning()
        rooms.cancelLearning()
    }

    func addKeepStroke(_ stroke: KeepStroke) {
        keepStrokes.append(stroke)
        updateKeepMask()
    }

    func undoKeepStroke() {
        guard !keepStrokes.isEmpty else { return }
        keepStrokes.removeLast()
        updateKeepMask()
    }

    func clearKeepStrokes() {
        keepStrokes.removeAll()
        updateKeepMask()
    }

    private func updateKeepMask() { engine.setKeepMask(KeepMask.render(keepStrokes)) }

    func shutdown() {
        isShuttingDown = true
        observations.removeAll()
        demand.stop()
        engine.shutdown()
        rooms.finishLearning()
    }
}
