import Foundation
import Testing
@testable import BetterCamCore

struct CapturePoliciesTests {
    @Test func outputPermissionExpiresAtPolicyVisibilityAndSessionBoundaries() {
        let output = PrivacyOutputGate()
        let unfiltered = output.beginFrame(.off, revision: 0)
        var delivered = 0
        unfiltered.commit { delivered += 1 }
        output.setPolicy(PrivacyPolicy(delay: .long, revision: 1))
        unfiltered.commit { delivered += 1 }
        #expect(delivered == 1)

        let original = output.beginFrame(.present, revision: 1)
        #expect(original.isCurrent && !original.coversCamera)
        output.setPolicy(PrivacyPolicy(delay: .immediate, revision: 2))
        let stale = output.beginFrame(.present, revision: 1)
        #expect(stale.coversCamera)
        #expect(!original.isCurrent)
        let visible = output.beginFrame(.present, revision: 2)
        #expect(!stale.isCurrent)
        #expect(visible.isCurrent && !visible.coversCamera)
        let away = output.beginFrame(.away, revision: 2)
        visible.commit { delivered += 1 }
        #expect(delivered == 1)
        #expect(away.isCurrent && away.coversCamera)
        output.invalidate()
        #expect(!away.isCurrent)
    }

    @Test func aNewPrivacySettingRejectsStalePositiveObservationsEvenWhenTheDelayMatches() {
        let replacement = PrivacyPolicy(delay: .long, revision: 2)
        #expect(replacement.resolve(.present, revision: 0) == .checking)
        #expect(replacement.resolve(.off, revision: 2) == .checking)
        #expect(replacement.resolve(.present, revision: 2) == .present)
        #expect(PrivacyPolicy.off.resolve(.off, revision: 0) == .off)
    }

    @Test func thermalAndLowPowerLimitsAlsoApplyDuringAbsence() {
        var load = CaptureLoadGovernor()
        load.record(cost: 0.002, at: 0, output: .init(), thermal: .nominal, lowPower: true, covered: true)
        #expect(load.quality == .reduced)
        load.record(cost: 0.002, at: 1, output: .init(), thermal: .critical, lowPower: false, covered: true)
        #expect(load.quality == .economical)
        for second in 2...12 {
            load.record(cost: 0.002, at: Double(second), output: .init(), thermal: .nominal,
                        lowPower: false, covered: true)
        }
        #expect(load.quality == .economical)
    }

    @Test(arguments: AbsenceDelay.allCases)
    func graceStartsAtLastSightingAndRecoveryNeedsTwoDistinctSightings(_ delay: AbsenceDelay) {
        var gate = PresenceGate()
        #expect(gate.state.coversCamera)
        #expect(gate.observe(false, at: 0, delay: delay) == .away)
        #expect(gate.observe(true, at: 0.25, delay: delay) == .checking)
        #expect(gate.observe(true, at: 0.25, delay: delay) == .checking)
        #expect(gate.observe(true, at: 0.5, delay: delay) == .present)

        let deadline = max(1, delay.rawValue * 4)
        for tick in 1..<deadline {
            #expect(gate.observe(false, at: 0.5 + Double(tick) / 4, delay: delay) == .present)
        }
        let end = 0.5 + Double(deadline) / 4
        #expect(gate.observe(false, at: end, delay: delay) == .away)
        #expect(gate.observe(true, at: end + 0.25, delay: delay) == .checking)
        #expect(gate.observe(false, at: end + 0.5, delay: delay) == .away)
        #expect(gate.observe(true, at: end + 0.75, delay: delay) == .checking)
        #expect(gate.observe(true, at: end + 1, delay: delay) == .present)
    }

    @Test func errorsAndClockDiscontinuitiesImmediatelyCoverTheCamera() {
        var gate = PresenceGate()
        func check(_ present: Bool?, _ time: Double, _ expected: CameraPrivacy) {
            let result = gate.observe(present, at: time, delay: .long)
            #expect(result == expected)
            #expect(result.coversCamera == (expected != .present))
        }
        check(true, 1, .checking)
        check(true, 1.25, .present)
        check(nil, 1.5, .unavailable)
        check(true, 1.75, .checking)
        check(true, 2, .present)
        check(true, .nan, .unavailable)
        check(true, 3, .checking)
        check(true, 3.25, .present)
        check(true, 2, .checking)
        check(true, 2.25, .present)
        check(false, 4, .away)
    }

    @Test func sightingWithinGraceRenewsTheDeadlineWithoutHidingTheCamera() {
        var gate = PresenceGate()
        #expect(gate.observe(true, at: 0, delay: .short) == .checking)
        #expect(gate.observe(true, at: 0.25, delay: .short) == .present)
        #expect(gate.observe(false, at: 0.5, delay: .short) == .present)
        #expect(gate.observe(true, at: 1, delay: .short) == .present)
        #expect(gate.observe(false, at: 1.25, delay: .short) == .present)
        #expect(gate.observe(false, at: 2, delay: .short) == .away)
    }

    @Test func loadWindowsDoNotSpanStallsOrClockResets() {
        var load = CaptureLoadGovernor()
        for time in [0.0, 1, 5, 6, 2, 3] {
            load.record(cost: 0.05, at: time, output: .init(), thermal: .nominal, lowPower: false)
            #expect(load.quality == .full)
        }
        load.record(cost: .nan, at: 3.5, output: .init(), thermal: .nominal, lowPower: false)
        load.record(cost: 0.05, at: 4, output: .init(), thermal: .nominal, lowPower: false)
        #expect(load.quality == .reduced)
    }

    @Test func sustainedPressureLowersQualityInStepsAndRecoveryNeedsHeadroomAtTheNextRate() {
        var load = CaptureLoadGovernor()
        func sample(_ second: Int, cost: Double) -> CaptureQuality {
            load.record(cost: cost, at: Double(second), output: .init(frameRate: 60), thermal: .nominal, lowPower: false)
            return load.quality
        }
        #expect(sample(0, cost: 0.02) == .full)
        #expect(sample(1, cost: 0.02) == .full)
        #expect(sample(2, cost: 0.005) == .full) // One spike is forgotten.
        #expect(sample(3, cost: 0.02) == .full)
        #expect(sample(4, cost: 0.02) == .reduced)
        #expect(sample(5, cost: 0.05) == .reduced)
        #expect(sample(6, cost: 0.05) == .reduced)
        #expect(sample(7, cost: 0.05) == .economical)

        // 30 ms is cheap at 15 fps, but leaves too little headroom at 24 fps.
        for second in 8...14 { #expect(sample(second, cost: 0.03) == .economical) }
        for second in 15...19 { #expect(sample(second, cost: 0.005) == .economical) }
        #expect(sample(20, cost: 0.005) == .reduced)
        for second in 21...26 { #expect(sample(second, cost: 0.005) == .reduced) }
        #expect(sample(27, cost: 0.005) == .full)
    }

    @Test func powerAndThermalLimitsActImmediatelyAndPreventPrematureRecovery() {
        var load = CaptureLoadGovernor()
        func sample(_ second: Int, _ thermal: ProcessInfo.ThermalState, lowPower: Bool) -> CaptureQuality {
            load.record(cost: 0.001, at: Double(second), output: .init(), thermal: thermal, lowPower: lowPower)
            return load.quality
        }
        #expect(sample(0, .fair, lowPower: false) == .full)
        for second in 1...8 { #expect(sample(second, .nominal, lowPower: true) == .reduced) }
        #expect(sample(9, .serious, lowPower: false) == .economical)
        for second in 10...16 { #expect(sample(second, .critical, lowPower: false) == .economical) }
        for second in 17...21 { #expect(sample(second, .nominal, lowPower: true) == .economical) }
        for second in 22...30 { #expect(sample(second, .nominal, lowPower: true) == .reduced) }
        for second in 31...35 { #expect(sample(second, .nominal, lowPower: false) == .reduced) }
        #expect(sample(36, .nominal, lowPower: false) == .full)
    }

    @Test(arguments: OutputConfiguration.frameRates)
    func reductionsNeverRaiseTheSelectedFrameRate(_ rate: Int32) {
        let output = OutputConfiguration(frameRate: rate)
        #expect(CaptureQuality.full.frameRate(for: output) == rate)
        #expect(CaptureQuality.reduced.frameRate(for: output) == min(rate, 24))
        #expect(CaptureQuality.economical.frameRate(for: output) == min(rate, 15))
    }

    @Test(arguments: RecognitionPreset.allCases)
    func runtimeLimitsPreserveModelProfilesAndNeverIncreaseRecognitionWork(_ preset: RecognitionPreset) {
        var custom = SegmentationConfiguration(provider: .custom, customModelURL: URL(filePath: "/tmp/example.mlmodelc"))
        custom.maskSettings = .cleanEdges
        custom.inferenceSettings = .init(computeUnits: .cpuOnly, inputScaling: .aspectFit)
        custom.appleSettings = .init(quality: .fast, analysisWidth: 256)
        let selected = preset.applying(to: custom)
        var uncapped = selected
        uncapped.appleSettings.analysisWidth = 0
        for base in [custom, selected, uncapped] {
            #expect(CaptureQuality.full.applying(to: base) == base)
            let reduced = CaptureQuality.reduced.applying(to: base)
            let economical = CaptureQuality.economical.applying(to: base)
            let original = base.appleSettings
            let width = original.analysisWidth == 0 ? Int.max : original.analysisWidth
            var expected = base
            expected.appleSettings.analysisWidth = min(640, width)
            expected.appleSettings.quality = original.quality == .fast ? .fast : .balanced
            if original.accessoryDetail == .veryFine { expected.appleSettings.accessoryDetail = .fine }
            #expect(reduced == expected)
            expected.appleSettings.analysisWidth = min(384, width)
            expected.appleSettings.quality = .fast
            expected.appleSettings.accessoryDetail = .standard
            #expect(economical == expected)
        }
        #expect(RecognitionPreset.matching(selected) == preset)
    }
}
