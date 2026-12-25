enum RecognitionPreset: CaseIterable, Identifiable {
    case wholeSetup, fineCables, balancedMicrophone, videoCall

    var id: Self { self }

    var title: String {
        switch self {
        case .wholeSetup: "Person & Mikrofonaufbau"
        case .fineCables: "Mikrofon · Feine Kabel"
        case .balancedMicrophone: "Mikrofon · Ausgewogen"
        case .videoCall: "Videocall · Standard"
        }
    }

    var hint: String {
        switch self {
        case .wholeSetup: "Behält dich mit Mikrofon, Arm und Kabel als Ganzes und entfernt den Stuhl meist. Auffällige Gegenstände im Vordergrund können sichtbar bleiben."
        case .fineCables: "Für dünne Kabel, Stecker und schmale Streben am Mikrofonarm. Die Zubehör-Erkennung nutzt bis zu 1024 Pixel Breite."
        case .balancedMicrophone: "Für Mikrofon und Arm bei regelmäßigen Videoanrufen. 768 Pixel bieten einen Mittelweg zwischen Kabeldetails und Rechenzeit."
        case .videoCall: "Für breite Mikrofonarme und knappere Rechenzeit. Die Zubehör-Erkennung nutzt bis zu 512 Pixel Breite."
        }
    }

    private var provider: SegmentationProvider { self == .wholeSetup ? .appleObjects : .apple }
    private var mask: CustomMaskSettings { self == .wholeSetup ? .objectCutout : .original }

    private var recognition: AppleRecognitionSettings {
        let detail: AccessoryDetail = switch self {
        case .fineCables: .veryFine
        case .balancedMicrophone: .fine
        case .videoCall, .wholeSetup: .standard
        }
        return AppleRecognitionSettings(quality: .accurate, analysisWidth: self == .wholeSetup ? 1920 : 768,
                                        accessoryDetail: detail)
    }

    func applying(to configuration: SegmentationConfiguration) -> SegmentationConfiguration {
        var result = configuration
        result.provider = provider
        result.appleSettings = recognition
        if provider == .apple { result.appleAccessories = AppleAccessorySelection() }
        result.maskSettings = mask
        return result
    }

    static func matching(_ configuration: SegmentationConfiguration) -> Self? {
        allCases.first {
            configuration.provider == $0.provider && configuration.appleSettings == $0.recognition
                && configuration.maskSettings == $0.mask
                && ($0.provider != .apple || configuration.appleAccessories.isActive)
        }
    }
}
