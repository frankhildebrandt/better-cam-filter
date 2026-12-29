import CoreImage
import Foundation
import os

extension VerifyCameraSettings {
    /// Check empty-room sampling, image import and profile switches without opening a real camera.
    @MainActor
    static func verifyRoomLearning() async throws {
        let bounds = CGRect(x: 0, y: 0, width: 512, height: 288)
        let white = CIImage(color: .white).cropped(to: bounds)
        let black = CIImage(color: .black).cropped(to: bounds)
        let body = CGRect(x: 180, y: 0, width: 135, height: 230)
        let person = white.cropped(to: body).composited(over: black)
        let empty = CIImage.empty().applyingFilter("CICheckerboardGenerator", parameters: [
            "inputWidth": 64, "inputCenter": CIVector(x: 0, y: 0), "inputSharpness": 1,
            "inputColor0": CIColor.gray, "inputColor1": CIColor.white
        ]).cropped(to: bounds)
        let updates = OSAllocatedUnfairLock(initialState: [RoomLearningUpdate]())
        func capture(_ target: RoomLearningTarget, image: CIImage, mask: CIImage) -> RoomLearningUpdate {
            updates.withLock { $0.removeAll() }
            let session = RoomCalibration(target: target) { update in updates.withLock { $0.append(update) } }
            let count = target == .view ? 24 : 12
            for index in 0..<count {
                let time = Double(index) / 8
                let done = session.observe(image, at: time, person: mask)
                precondition(done == (index == count - 1))
                if !done { precondition(!session.observe(image, at: time + 0.04, person: nil)) }
            }
            let events = updates.withLock { $0 }
            precondition(events.count == count)
            return events.last!
        }
        guard case .reference(let reference?) = capture(.emptyRoom, image: empty, mask: black),
              case .reference(nil) = capture(.emptyRoom, image: empty, mask: person) else {
            fatalError("Empty room sample acceptance failed")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = CIContext()
        let photo = directory.appendingPathComponent("room.png")
        try context.writePNGRepresentation(of: empty, to: photo, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        let imported = try await RoomReference.read(photo)
        precondition(imported.preview?.width == 512 && imported.preview?.height == 288)
        precondition(imported.fingerprint == reference.fingerprint && reference.fingerprint != nil)

        let store = RoomProfileStore(directory: directory)
        let camera = CameraModel(roomStore: store)
        let rooms = camera.rooms
        rooms.useCamera("camera-a")
        let abandoned = rooms.beginLearning()
        rooms.receive(.countdown(5), session: abandoned)
        precondition(rooms.countdown == 5)
        rooms.cancelLearning()
        let current = rooms.beginLearning()
        rooms.receive(.reference(reference), session: abandoned)
        precondition(rooms.learnedReference == nil && rooms.countdown == nil)
        rooms.receive(.reference(reference), session: current)
        precondition(rooms.learnedReference == reference && rooms.selected == nil)
        precondition(rooms.save(id: nil, name: "Studio", reference: rooms.learnedReference))
        let studio = try store.load().selected(for: "camera-a")!
        precondition(studio.reference == reference)

        let other = empty.applyingFilter("CIColorInvert")
        guard case .view(let view?) = capture(.view, image: other, mask: person) else { fatalError("Missing room view") }
        camera.addKeepStroke(KeepStroke(points: [CGPoint(x: 0.2, y: 0.2)], radius: 0.02))
        precondition(rooms.save(id: nil, name: "Mobil", reference: nil, fingerprint: view))
        let mobileID = rooms.selected!.id
        precondition(camera.keepStrokes.isEmpty)
        rooms.recognizeAutomatically()
        precondition(rooms.automatic && rooms.selected == nil)
        let refiner = SegmentationRefiner(context: context)
        refiner.roomMode = rooms.mode
        let analysis = SegmentationAnalysis(primary: person, supportingPerson: nil, rawPerson: person)
        let chair = CGRect(x: 315, y: 0, width: 57, height: 251)
        func studioScene(_ y: Int, room: CIImage = empty) -> CIImage {
            let arm = CGRect(x: 0, y: y, width: 180, height: 10)
            return [chair, body, arm].reduce(room) { black.cropped(to: $1).composited(over: $0) }
        }
        func opacity(_ mask: CIImage, _ x: Int, _ y: Int) -> UInt8 {
            var value: UInt8 = 0
            context.render(mask, toBitmap: &value, rowBytes: 1,
                           bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .L8, colorSpace: nil)
            return value
        }
        for index in 0...2 {
            let mask = refiner.refine(analysis, image: studioScene(95), time: Double(index) / 2)
            precondition(opacity(mask, 50, 100) == (index == 2 ? 255 : 0))
        }
        precondition(rooms.report(refiner.detection) && rooms.selected?.id == studio.id)
        let moved = refiner.refine(analysis, image: studioScene(130), time: 1.04)
        precondition(opacity(moved, 50, 135) == 255 && opacity(moved, 50, 100) == 0)
        precondition(opacity(moved, 340, 235) == 255 && opacity(moved, 490, 235) == 0)
        for index in 0..<8 {
            let shift = CGAffineTransform(translationX: CGFloat(index - 4), y: CGFloat(index % 5) - 2.25)
            let room = empty.clampedToExtent().transformed(by: shift).cropped(to: bounds)
                .applyingFilter("CIExposureAdjust", parameters: ["inputEV": Double(index - 4) / 8])
            let frame = studioScene(140 + index, room: room)
            let mask = refiner.refine(analysis, image: frame, time: 1.08 + Double(index) / 30)
            precondition(opacity(mask, 50, 145 + index) == 255 && opacity(mask, 50, 100) == 0)
            precondition(opacity(mask, 340, 235) == 255 && opacity(mask, 490, 235) == 0)
        }
        for index in 3...5 {
            let mask = refiner.refine(analysis, image: other, time: Double(index) / 2)
            precondition(opacity(mask, 50, 135) == 0)
        }
        precondition(rooms.report(refiner.detection) && rooms.selected?.id == mobileID)
        let persisted = try store.load()
        precondition(persisted.isAutomatic(for: "camera-a") && persisted.selected(for: "camera-a")?.id == mobileID)
        rooms.select(mobileID)
        precondition(!rooms.automatic && !rooms.report(.matched(studio.id)) && rooms.selected?.id == mobileID)
        let stale = rooms.beginLearning()
        rooms.useCamera("camera-b")
        rooms.receive(.reference(reference), session: stale)
        precondition(rooms.profiles.isEmpty && rooms.selected == nil && rooms.learnedReference == nil)
        try verifyContinuousLearning(store, image: empty, analysis: analysis, studio: studio)
    }

    /// Drive automatic selection, local light drift, checkpointing and stale updates as one session.
    @MainActor
    private static func verifyContinuousLearning(_ store: RoomProfileStore, image: CIImage,
                                                  analysis: SegmentationAnalysis, studio: RoomProfile) throws {
        let rooms = RoomProfileModel(store: store)
        rooms.useCamera(studio.cameraID)
        rooms.recognizeAutomatically()
        let refiner = SegmentationRefiner()
        refiner.roomMode = rooms.mode
        refiner.configureLearning(rooms.learningSetups)
        let litPatch = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": 0.23])
            .cropped(to: CGRect(x: 32, y: 80, width: 96, height: 64))
        let scene = litPatch.composited(over: image)
        let protection = CIImage(color: .white).cropped(to: CGRect(x: 32, y: 80, width: 32, height: 64))
            .composited(over: CIImage(color: .black).cropped(to: image.extent))
        refiner.setLearningProtection(protection)
        for i in 0...15 {
            _ = refiner.refine(analysis, image: scene, time: Double(i) / 2)
            rooms.report(refiner.detection)
            rooms.reportLearning(refiner.learningReport)
            if i < 2 { precondition(refiner.learningReport == nil) }
        }
        guard let learned = refiner.learningReport else { fatalError("No active room learner") }
        precondition(rooms.selected?.id == studio.id && learned.status == .learning)
        precondition(learned.adaptation != RoomAdaptation())
        for row in 9...12 {
            for column in 2...3 { precondition(learned.adaptation.offsets[row * RoomAdaptation.columns + column] == 0) }
        }
        rooms.finishLearning()
        let restored = RoomProfileModel(store: store)
        restored.useCamera(studio.cameraID)
        restored.report(.matched(studio.id))
        precondition(restored.learningSetups[studio.id]?.adaptation == learned.adaptation)
        restored.setLearningEnabled(false, for: studio.id)
        refiner.configureLearning(restored.learningSetups)
        for i in 16...22 { _ = refiner.refine(analysis, image: image, time: Double(i) / 2) }
        precondition(refiner.learningReport?.status == .paused)
        precondition(refiner.learningReport?.adaptation == learned.adaptation)
        precondition(restored.automatic && restored.selected?.id == studio.id)
        restored.resetAdaptation(for: studio.id)
        restored.setLearningEnabled(true, for: studio.id)
        restored.reportLearning(learned)
        restored.finishLearning()
        let afterReset = try store.loadAdaptations()
        precondition(afterReset.isEmpty)
        precondition(restored.selected?.reference == studio.reference)
        refiner.configureLearning(restored.learningSetups)
        _ = refiner.refine(analysis, image: scene, time: 11.5)
        precondition(refiner.learningReport?.adaptation == RoomAdaptation())
        precondition(refiner.learningReport?.key != learned.key)
    }
}
