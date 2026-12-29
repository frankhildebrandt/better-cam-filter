import AppKit
import AVFoundation
import Combine

struct CameraChoice: Identifiable {
    let id: String
    let name: String
}

@MainActor
final class CameraModel: ObservableObject {
    private let defaults: UserDefaults
    private let suppliedSession: (any CameraSession)?
    private var session: any CameraSession { suppliedSession ?? engine }
    private let sessionMonitor = CameraSessionMonitor()
    @Published private(set) var cameras: [CameraChoice]
    @Published var selectedCameraID: String {
        didSet {
            defaults.set(selectedCameraID, forKey: "selectedCameraID")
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
    @Published var rehearsingGestures = false {
        didSet {
            engine.setGestureRehearsal(rehearsingGestures)
            detectedGesture = nil
            gestureError = nil
        }
    }
    @Published var automaticPrivacy: Bool {
        didSet {
            defaults.set(automaticPrivacy, forKey: "automaticPrivacy")
            updatePrivacy()
        }
    }
    @Published var absenceDelay: AbsenceDelay {
        didSet {
            defaults.set(absenceDelay.rawValue, forKey: "absenceDelay")
            updatePrivacy()
        }
    }
    @Published private(set) var privacy: CameraPrivacy = .off
    private var privacyRevision: UInt64 = 0
    @Published var adaptivePowerSaving: Bool {
        didSet {
            defaults.set(adaptivePowerSaving, forKey: "adaptivePowerSaving")
            engine.setAdaptive(adaptivePowerSaving)
            if !adaptivePowerSaving { quality = .full }
        }
    }
    @Published private(set) var quality: CaptureQuality = .full
    @Published var gestureConfiguration: GestureConfiguration {
        didSet {
            GestureSettingsStore.save(gestureConfiguration, to: defaults)
            engine.setGestureConfiguration(gestureConfiguration)
            detectedGesture = nil
            gestureError = nil
        }
    }
    @Published private var storedOutputConfiguration: OutputConfiguration

    init(defaults: UserDefaults = .standard, cameras: [CameraChoice] = [], session: (any CameraSession)? = nil,
         stageOutputSocket: URL? = CameraConfiguration.stageOutputSocket,
         roomStore: RoomProfileStore = .applicationStore) {
        self.defaults = defaults
        rooms = RoomProfileModel(store: roomStore)
        suppliedSession = session
        self.stageOutputSocket = stageOutputSocket
        showsStage = defaults.bool(forKey: "virtualCameraShowsStage")
        self.cameras = cameras
        selectedCameraID = defaults.string(forKey: "selectedCameraID") ?? cameras.first?.id ?? ""
        gestureConfiguration = GestureSettingsStore.load(from: defaults)
        previewMask = defaults.bool(forKey: "previewMask")
        automaticPrivacy = defaults.bool(forKey: "automaticPrivacy")
        absenceDelay = (defaults.object(forKey: "absenceDelay") as? Int).flatMap(AbsenceDelay.init) ?? .normal
        adaptivePowerSaving = defaults.bool(forKey: "adaptivePowerSaving")
        storedOutputConfiguration = defaults.data(forKey: "outputConfiguration").flatMap {
            try? JSONDecoder().decode(OutputConfiguration.self, from: $0)
        }?.sanitized ?? OutputConfiguration()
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

    private func updatePrivacy() {
        privacy = automaticPrivacy ? .checking : .off
        if automaticPrivacy {
            preview = nil
            roomPreview = nil
            outputPreview = nil
            isEditingKeepMask = false
        }
        privacyRevision &+= 1
        engine.setPrivacy(PrivacyPolicy(delay: automaticPrivacy ? absenceDelay : nil, revision: privacyRevision))
    }

    var outputConfiguration: OutputConfiguration {
        get { storedOutputConfiguration }
        set {
            guard !isRunning, !isBusy else { return }
            let configuration = newValue.sanitized
            guard configuration != storedOutputConfiguration else { return }
            storedOutputConfiguration = configuration
            if let data = try? JSONEncoder().encode(configuration) {
                defaults.set(data, forKey: "outputConfiguration")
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
    @Published var previewMask: Bool {
        didSet {
            defaults.set(previewMask, forKey: "previewMask")
            engine.setPreviewMask(previewMask)
        }
    }
    @Published var isEditingKeepMask = false {
        didSet { engine.setPreviewOriginal(isEditingKeepMask) }
    }
    private var backgroundImage: CGImage?
    /// Marks every selection, including reselecting the same image or toggling the filter.
    private(set) var backgroundRevision: UInt64 = 0
    @Published var backgroundEnabled = false {
        didSet {
            backgroundRevision &+= 1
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
    /// HyprAvatar shows its live figure.
    @Published private(set) var stageIsActive = false
    /// A figure in HyprAvatar follows the face.
    @Published private(set) var faceIsActive = false
    @Published private(set) var stageError: String?
    /// Video apps see the HyprAvatar stage instead of the webcam. The choice applies at once, also during a call.
    @Published var showsStage: Bool {
        didSet {
            defaults.set(showsStage, forKey: "virtualCameraShowsStage")
            guard oldValue != showsStage else { return }
            demandChanged()
        }
    }
    /// The HyprAvatar stage delivers the picture of the virtual camera.
    @Published private(set) var stageCameraConnected = false
    @Published private(set) var stageCameraError: String?
    /// A video app shows the stage or its pause screen.
    @Published private(set) var stageCameraIsRunning = false
    /// What a video app gets from the stage at the moment.
    var stageCameraStatus: String? {
        guard stageCameraIsRunning else { return nil }
        return stageCameraConnected ? "Video-Apps sehen die HyprAvatar-Bühne" : "Wartet auf das Fenster von HyprAvatar"
    }
    private var isSwitchingSource = false
    private var engineHasOutput = true
    private let stageOutputSocket: URL?
    private lazy var stageCamera = StageCamera(accepts: StageAuthorization().allows) { [weak self] connected in
        guard let self else { return }
        self.stageCameraConnected = connected && self.stageCameraIsRunning
    }
    private var automaticStartSuppressed = false
    private var isShuttingDown = false
    private lazy var demand = VirtualCameraDemand { [weak self] in self?.virtualCameraDemandChanged($0) }
    private lazy var stage: StageFeed = StageFeed(accepts: StageAuthorization().allows) { [weak self] active in
        DispatchQueue.main.async {
            guard let self else { return }
            self.stageIsActive = active
            self.engine.setStageEnabled(active)
            self.demandChanged()
        }
    }

    private lazy var face: FaceFeed = FaceFeed(accepts: StageAuthorization().allows) { [weak self] active in
        DispatchQueue.main.async {
            guard let self else { return }
            self.faceIsActive = active
            self.demandChanged()
        }
    }

    private lazy var engine = CaptureEngine(stage: stage, face: face) { [weak self] update in
        guard let self, self.isRunning, update.permit.isCurrent else { return }
        // @Published emits even for unchanged values. Most frames only change a visible image.
        if self.backgroundEnabled {
            if self.rooms.report(update.roomDetection) {
                self.isEditingKeepMask = false
                self.clearKeepStrokes()
            }
            self.rooms.reportLearning(update.learningReport)
        }
        if self.showingRoomPreview, !update.privacy.coversCamera {
            if self.roomPreview !== update.roomPreview { self.roomPreview = update.roomPreview }
        } else if update.roomPreview == nil {
            if self.roomPreview != nil { self.roomPreview = nil }
            if self.preview !== update.preview { self.preview = update.preview }
        }
        if self.outputPreview !== update.outputPreview { self.outputPreview = update.outputPreview }
        if self.outputConnected != update.outputConnected { self.outputConnected = update.outputConnected }
        if self.error != update.error { self.error = update.error }
        if self.inputResolution != update.inputResolution { self.inputResolution = update.inputResolution }
        if self.framesPerSecond != update.framesPerSecond { self.framesPerSecond = update.framesPerSecond }
        if self.detectedGesture != update.detectedGesture { self.detectedGesture = update.detectedGesture }
        if self.gestureError != update.gestureError { self.gestureError = update.gestureError }
        if self.privacy != update.privacy { self.privacy = update.privacy }
        if update.privacy.coversCamera && self.isEditingKeepMask { self.isEditingKeepMask = false }
        if self.quality != update.quality { self.quality = update.quality }
    }

    func observeCameraUsage() {
        refreshCameras()
        let notifications = NotificationCenter.default
        notifications.publisher(for: AVCaptureDevice.wasConnectedNotification)
            .merge(with: notifications.publisher(for: AVCaptureDevice.wasDisconnectedNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshCameras() }
            .store(in: &observations)
        observeSessionErrors()
        reconcileStageCamera()
        demand.start()
        startStage(pictures: CameraConfiguration.stageSocket, movements: CameraConfiguration.faceSocket)
    }

    func observeSessionErrors() {
        NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification, object: session.notificationSource)
            .compactMap { @Sendable [sessionMonitor] _ in sessionMonitor.recordError() }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] id in
                guard let self, self.sessionMonitor.isCurrent(id) else { return }
                self.stop()
                self.error = "Die Kamera wurde unterbrochen. Bitte erneut starten."
            }
            .store(in: &observations)
    }

    /// Without its app group, as in an unsigned build, BetterCam simply has no connection to the stage.
    func startStage(pictures: URL?, movements: URL?) {
        var failures: [String] = []
        if let pictures {
            do { try stage.start(at: pictures) }
            catch { failures.append("HyprAvatar-Bühne nicht verfügbar. \(error.localizedDescription)") }
        }
        if let movements {
            do { try face.start(at: movements) }
            catch { failures.append("HyprAvatar-Gesichtstracking nicht verfügbar. \(error.localizedDescription)") }
        }
        stageError = failures.isEmpty ? nil : failures.joined(separator: "\n")
    }

    /// A video app has opened the virtual camera, or the last one has closed it.
    func virtualCameraDemandChanged(_ active: Bool) {
        sourceIsActive = active
        demandChanged()
    }

    /// Another app has started or stopped to use the picture.
    private func demandChanged() {
        if !isRequested { automaticStartSuppressed = false }
        reconcileCapture()
        reconcileStageCamera()
    }

    private var wantsStageCamera: Bool { !isShuttingDown && sourceIsActive && showsStage }

    /// Hand over the virtual camera. The last producer has to let go before the next one can begin. With the stage as
    /// the source, a webcam that runs for a preview or for HyprAvatar never reaches the virtual camera.
    private func reconcileStageCamera() {
        guard !isSwitchingSource else { return }
        isSwitchingSource = true
        Task {
            defer { isSwitchingSource = false }
            while engineHasOutput == showsStage || wantsStageCamera != stageCameraIsRunning {
                if stageCameraIsRunning, !wantsStageCamera {
                    stageCameraIsRunning = false
                    stageCameraConnected = false
                    stageCamera.stop()
                }
                engineHasOutput = !showsStage
                if engineHasOutput { stageCameraError = nil }
                await engine.setOutputEnabled(engineHasOutput)
                if wantsStageCamera, !engineHasOutput, !stageCameraIsRunning, !startStageCamera() { return }
            }
        }
    }

    private func startStageCamera() -> Bool {
        do {
            guard let stageOutputSocket else { throw StageCameraError.unsigned }
            try stageCamera.start(at: stageOutputSocket, configuration: outputConfiguration)
            stageCameraIsRunning = true
            stageCameraError = nil
        } catch {
            stageCameraError = "HyprAvatar-Bühne nicht als Kamera verfügbar. \(error.localizedDescription)"
        }
        return stageCameraIsRunning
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
        if source == .gestures {
            rehearsingGestures = false
            outputPreview = nil
        }
        engine.setPreviewVisible(false, for: source)
        guard previewSource == source else { return }
        previewSource = nil
        reconcileCapture()
    }

    func stop() {
        previewSource = nil
        // A manual stop applies until the current use by other apps ends.
        automaticStartSuppressed = isRequested
        reconcileCapture()
    }

    /// A video app uses the virtual camera, or HyprAvatar shows its live figure or follows the face.
    private var isRequested: Bool {
        (sourceIsActive && !showsStage) || stageIsActive || faceIsActive
    }

    private var wantsCapture: Bool {
        !isShuttingDown && !selectedCameraID.isEmpty
            && (previewSource != nil || (isRequested && !automaticStartSuppressed))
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
        let allowed = await session.requestAccess()
        guard wantsCapture else { return }
        guard allowed else {
            stop()
            error = "Bitte Kamerazugriff unter Systemeinstellungen → Datenschutz & Sicherheit → Kamera erlauben."
            return
        }
        do {
            updatePrivacy()
            engine.setAdaptive(adaptivePowerSaving)
            engine.setPreviewMask(previewMask)
            engine.setGestureConfiguration(gestureConfiguration)
            engine.setGestureRehearsal(rehearsingGestures)
            try await sessionMonitor.start(session, deviceID: selectedCameraID, configuration: outputConfiguration)
            isRunning = true
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    private func stopCapture() async {
        sessionMonitor.invalidate()
        isRunning = false
        rooms.finishLearning()
        if rooms.report(.searching) { clearKeepStrokes() }
        endRoomPreview()
        isEditingKeepMask = false
        preview = nil
        outputPreview = nil
        outputConnected = false
        framesPerSecond = 0
        quality = .full
        privacy = .off
        detectedGesture = nil
        gestureError = nil
        await session.stop()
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

    /// Reuse a running session for same-device switches. A new source or format
    /// requires reconfiguration, retaining the current preview demand and manual stop.
    func applyScene(_ scene: CameraScene, image: CGImage?, validate: () throws -> Void, commit: () throws -> Void) async throws {
        guard !isBusy, !isShuttingDown else { throw CameraSceneError.busy }
        guard (image != nil) == (scene.backgroundID != nil) else { throw CameraSceneError.image }
        let originalID = selectedCameraID
        let originalOutput = outputConfiguration
        let cameraID = scene.cameraID.isEmpty ? selectedCameraID : scene.cameraID
        let liveSwitch = isRunning
        let restart = liveSwitch && (cameraID != originalID || originalOutput != scene.output)
        func checkSelection() throws {
            try Task.checkCancellation()
            guard !isShuttingDown else { throw CancellationError() }
            if !cameraID.isEmpty, !cameras.contains(where: { $0.id == cameraID }) {
                throw CameraSceneError.camera(scene.cameraName)
            }
            try validate()
        }
        try checkSelection()
        isBusy = true
        defer {
            isBusy = false
            reconcileCapture()
        }
        if liveSwitch { engine.beginSceneChange() }
        do {
            if restart {
                // Start behind the closed output gate. No settings have been persisted yet.
                outputConnected = false
                try await sessionMonitor.start(session, deviceID: cameraID, configuration: scene.output)
                try checkSelection()
            }
            try commit()
        } catch {
            if restart {
                if wantsCapture && selectedCameraID == originalID {
                    do { try await sessionMonitor.start(session, deviceID: originalID, configuration: originalOutput) }
                    catch {
                        stop()
                        await stopCapture()
                        self.error = "Die bisherige Kamera konnte nicht erneut gestartet werden. \(error.localizedDescription)"
                    }
                } else { await stopCapture() }
            }
            if liveSwitch { await engine.finishSceneChange() }
            throw error
        }
        isEditingKeepMask = false
        selectedCameraID = cameraID
        if storedOutputConfiguration != scene.output {
            storedOutputConfiguration = scene.output
            defaults.set(try? JSONEncoder().encode(scene.output), forKey: "outputConfiguration")
        }
        backgroundImage = image
        backgroundName = scene.backgroundName
        backgroundLibraryID = scene.backgroundID
        backgroundEnabled = image != nil
        keepStrokes = scene.keepStrokes
        updateKeepMask()
        gestureConfiguration = scene.gestures
        error = nil
        if liveSwitch {
            if !wantsCapture { await stopCapture() }
            await engine.finishSceneChange()
        }
    }

    func reportError(_ message: String) { error = message }

    func assignReaction(_ reaction: ReactionKind?, to gesture: GestureKind) {
        gestureConfiguration.assign(reaction, to: gesture)
    }

    func previewReaction(for gesture: GestureKind) {
        guard isRunning, !privacy.coversCamera, let reaction = gestureConfiguration.reaction(for: gesture) else { return }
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
        sessionMonitor.invalidate()
        observations.removeAll()
        demand.stop()
        stage.stop()
        face.stop()
        stageCamera.stop()
        engine.shutdown()
        rooms.finishLearning()
    }
}
